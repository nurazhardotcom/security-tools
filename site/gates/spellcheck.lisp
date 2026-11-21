;;;; spellcheck.lisp — hunspell spelling gate for posts.
;;;;
;;;; Vendored en_US dictionary under scripts/hunspell keeps results
;;;; deterministic and offline. Repo nouns live in scripts/spellcheck-allow.txt.
;;;; Exit 0 clean, 1 unknown words, 2 hunspell unavailable.
(in-package #:nurazhar.site)

(defparameter *spellcheck-allow-file* "scripts/spellcheck-allow.txt")
(defparameter *spellcheck-dict-dir* "scripts/hunspell")

(defun %spellcheck-allow-set ()
  (let ((set (make-hash-table :test #'equal))
        (path (repo-file *spellcheck-allow-file*)))
    (when (probe-file path)
      (dolist (line (uiop:split-string (uiop:read-file-string path)
                                       :separator '(#\Newline))
               set)
        (let ((word (trim line)))
          (unless (or (zerop (length word)) (char= #\# (char word 0)))
            (setf (gethash (string-downcase word) set) t)))))))

(defun %strip-frontmatter (text)
  "Drop the leading --- block; return TEXT unchanged when there is none."
  (let* ((lines (uiop:split-string text :separator '(#\Newline)))
         (at (position "---" (rest lines) :test #'string=)))
    (if at
        (format nil "~{~A~^~%~}" (nthcdr (+ at 2) lines))
        text)))

(defun %spellcheck-strip-noise (text)
  "Remove everything that is not prose: frontmatter, code, tags, link targets."
  (let ((s (%strip-frontmatter text)))
    (setf s (cl-ppcre:regex-replace-all "[’‘]" s "'"))
    (setf s (cl-ppcre:regex-replace-all "[“”]" s "\""))
    (setf s (cl-ppcre:regex-replace-all "(?s)```.*?```" s " "))
    (setf s (cl-ppcre:regex-replace-all "`[^`\\n]*`" s " "))
    (setf s (cl-ppcre:regex-replace-all "<[^>\\n]*>" s " "))
    (setf s (cl-ppcre:regex-replace-all "!?\\[([^\\]\\n]*)\\]\\([^)\\n]*\\)" s "\\1"))
    (setf s (cl-ppcre:regex-replace-all "https?://\\S+" s " "))
    s))

(defun %spellcheck-tokens (text)
  "Candidate words: 3+ letters, no digits, no acronyms, no contractions."
  (let ((tokens '()))
    (dolist (raw (cl-ppcre:split "[^A-Za-z'’‘]+" (%spellcheck-strip-noise text))
             (nreverse tokens))
      (let ((token (string-trim "'’‘" raw)))
        (when (and (>= (length token) 3)
                   (not (find-if #'digit-char-p token))
                   (not (cl-ppcre:scan "^[A-Z]{2,}[A-Z']*$" token))
                   (not (cl-ppcre:scan "(?i)^[a-z]+'(t|re|ve|ll|d|s|m)$" token)))
          (push token tokens))))))

(defun %hunspell-unknown (tokens)
  "Set of TOKENS hunspell does not know, or :error when hunspell will not run."
  (if (null tokens)
      '()
      (multiple-value-bind (out err code)
          (uiop:run-program (list "hunspell" "-l" "-d"
                                    (namestring (repo-file "scripts/hunspell/en_US")))
                            :input (make-string-input-stream
                                    (format nil "~{~A~%~}" (remove-duplicates tokens :test #'string=)))
                            :output :string
                            :error-output :string
                            :ignore-error-status t)
        (if (zerop code)
            (remove "" (uiop:split-string out :separator '(#\Newline)) :test #'string=)
            (progn
              (format t "❌ hunspell failed: ~A~%" (trim err))
              :error)))))

(defun %line-of (text word)
  "1-based line number of the first line in TEXT holding WORD, or 1."
  (let ((pattern (format nil "(?i)\\b~A\\b" (cl-ppcre:quote-meta-chars word))))
    (loop for line in (uiop:split-string text :separator '(#\Newline))
          for n from 1
          when (cl-ppcre:scan pattern line) return n
          finally (return 1))))

(defun %spellcheck-files (dir)
  (setf dir (uiop:ensure-directory-pathname dir))
  (remove-if (lambda (path)
               (let ((name (file-namestring path)))
                 (or (char= #\. (char name 0))
                     (member name '("INDEX.md" "TOPICS.md") :test #'string=))))
             (uiop:directory-files dir "*.md")))

(defun gate-spellcheck (&optional target)
  "Spellcheck one post, a path, or the whole posts/ corpus."
  (let* ((target (and target (trim target)))
         (files (cond
                  ((null target) (%spellcheck-files (repo-file "posts")))
                  ((probe-file (repo-file target)) (list (repo-file target)))
                  ((probe-file (repo-file (cat "posts/" target ".md")))
                   (list (repo-file (cat "posts/" target ".md"))))
                  (t (format t "❌ Not found: ~A~%" target) (return-from gate-spellcheck 1))))
         (allow (%spellcheck-allow-set))
         (hits '()))
    (dolist (file files)
      (let* ((text (uiop:read-file-string file))
             (unknown (%hunspell-unknown (%spellcheck-tokens text))))
        (when (eq unknown :error)
          (return-from gate-spellcheck 2))
        (dolist (word unknown)
          (unless (gethash (string-downcase word) allow)
            (push (list file word (%line-of text word)) hits)))))
    (if hits
        (progn
          (format t "spellcheck — ~D unknown word(s):~%" (length hits))
          (dolist (hit (sort hits (lambda (a b)
                                    (let ((fa (namestring (first a)))
                                          (fb (namestring (first b))))
                                      (if (string= fa fb)
                                          (< (third a) (third b))
                                          (string< fa fb))))))
            (format t "  ~A~%    line ~D: ~A~%" (first hit) (third hit) (second hit)))
          (format t "Fix prose or append lowercase tokens to ~A~%" *spellcheck-allow-file*)
          1)
        (progn (format t "spellcheck — clean~%") 0))))
