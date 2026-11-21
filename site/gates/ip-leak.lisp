;;;; ip-leak.lisp - network-identity gate. Port of scripts/ip-leak-scan.bb.
;;;;
;;;; Fails on tailnet IPs, ULA IPv6 and tailnet DNS names in post bodies or
;;;; their sibling .archify/ IR: the build renders IR strings into
;;;; docs/diagrams/, so a tailnet identity in a diagram label reaches the
;;;; edge even when the prose is clean. RFC1918 LAN examples are allowed.
(in-package #:nurazhar.site)

;;; -- Patterns --------------------------------------------------------------

(defparameter *ip-leak-patterns*
  '(("100\\.\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}" . "tailnet/CGNAT IPv4 (use 100.x.y.z)")
    ("(?i)\\bfd7a:[0-9a-f:]+" . "tailnet ULA IPv6 (redact fd7a:...)")
    ("(?i)\\.ts\\.net" . "tailnet DNS name (use tailXXX.ts.net)"))
  "Regex and report label, in report order.")

(defparameter *ip-leak-sanctioned*
  '("100.64.0.0/10" "tailxxx.ts.net")
  "Sanctioned non-leak tokens, removed before matching, lower-cased form:
the public CGNAT range notation (RFC 6598) and the MagicDNS redaction
placeholder. DNS is case-insensitive, so scrubbing folds case.")

;; Path helpers; the gate works on workspace-relative strings throughout so
;; its report lines read exactly like the Babashka script's.

(defun ip-leak-parent (rel)
  (let ((i (position #\/ rel :from-end t)))
    (if i (subseq rel 0 i) "")))

(defun ip-leak-basename (rel)
  (let ((i (position #\/ rel :from-end t)))
    (if i (subseq rel (1+ i)) rel)))

(defun ip-leak-joiner (parent tail)
  (if (blankp parent) tail (format nil "~a/~a" parent tail)))

(defun ip-leak-relative (pathname root)
  (enough-namestring pathname (uiop:ensure-directory-pathname root)))

;;; -- Scrubbing -------------------------------------------------------------

(defun ip-leak-delete-all (needle haystack)
  "HAYSTACK with every literal NEEDLE removed."
  (if (zerop (length needle))
      haystack
      (let ((out (make-string-output-stream))
            (i 0))
        (loop
          (let ((pos (search needle haystack :start2 i)))
            (if pos
                (progn (write-string haystack out :start i :end pos)
                       (setf i (+ pos (length needle))))
                (progn (write-string haystack out :start i)
                       (return)))))
        (get-output-stream-string out))))

(defun ip-leak-scrub (line)
  "Lower-cased LINE with sanctioned tokens removed, so the gate never cries
wolf on its own documentation."
  (let ((scrubbed (string-downcase line)))
    (dolist (needle *ip-leak-sanctioned* scrubbed)
      (setf scrubbed (ip-leak-delete-all needle scrubbed)))))

;;; -- Discovery -------------------------------------------------------------

(defun ip-leak-sibling-archify-dirs (md-rel)
  "The publish unit spans the .md plus its sibling .archify/ IR directory.
Matches both dated (<date>-<stem>.archify/) and undated (<stem>.archify/)."
  (let* ((base (ppcre:regex-replace "\\.md$" (ip-leak-basename md-rel) ""))
         (stem (ppcre:regex-replace "^\\d{4}-\\d{2}-\\d{2}-" base ""))
         (parent (ip-leak-parent md-rel)))
    (loop for candidate in (remove-duplicates
                            (list (ip-leak-joiner parent (format nil "~a.archify" base))
                                  (ip-leak-joiner parent (format nil "~a.archify" stem)))
                            :test #'string=)
          when (uiop:directory-exists-p (repo-file candidate))
            collect candidate)))

(defun ip-leak-files-under (dir-rel)
  "Recursive .md + .json listing under DIR-REL, sorted."
  (let ((dir (repo-file dir-rel)))
    (sort (loop for file in (walk-files dir)
                for rel = (ip-leak-relative file *root*)
                when (or (ppcre:scan "\\.md$" rel) (ppcre:scan "\\.json$" rel))
                  collect rel)
          #'string<)))

(defun ip-leak-targets (target-arg)
  "Relative paths to scan: the whole posts tree by default, else whatever the
argument names (a directory, a posts/ path, or a post slug)."
  (let ((posts-relative (format nil "~a/~a" *src-dir* target-arg))
        (posts-slug (format nil "~a/~a.md" *src-dir* target-arg)))
    (cond
      ((blankp target-arg) (list *src-dir*))
      ((probe-file (repo-file target-arg)) (list target-arg))
      ((probe-file (repo-file posts-relative)) (list posts-relative))
      ((probe-file (repo-file posts-slug))
       (cons posts-slug (ip-leak-sibling-archify-dirs posts-slug)))
      (t nil))))

;;; -- Gate ------------------------------------------------------------------

(defun gate-ip-leak-scan (&optional target-arg)
  "Fail on tailnet identities in posts and their diagram IR. Returns the exit
code. TARGET-ARG narrows the scan to one post slug or directory."
  (let ((targets (ip-leak-targets target-arg)))
    (unless targets
      (format t "❌ Not found: ~a~%" target-arg)
      (return-from gate-ip-leak-scan 1))
    (let ((hits '()))
      (dolist (entry targets)
        (let ((files (if (uiop:directory-exists-p (repo-file entry))
                         (ip-leak-files-under entry)
                         (list entry))))
          (dolist (file files)
            (loop for line in (split-lines (read-text (repo-file file)))
                  for index from 0
                  for scrubbed = (ip-leak-scrub line)
                  do (loop for (regex . label) in *ip-leak-patterns*
                           when (ppcre:scan regex scrubbed)
                             do (push (list file (1+ index) label (trim line))
                                      hits))))))
      (setf hits (nreverse hits))
      (if hits
          (progn
            (format t "ip-leak-scan — ~d leak(s):~%" (length hits))
            (dolist (hit hits)
              (format t "  ~a:~d [~a]~%" (first hit) (second hit) (third hit))
              (format t "    ~a~%" (fourth hit)))
            1)
          (progn
            (format t "ip-leak-scan — clean~%")
            0)))))
