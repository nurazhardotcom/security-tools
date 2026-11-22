;;;; aggregate.lisp — the preflight and test-matrix entry points.
;;;;
;;;; check: the gates that must pass before a commit. A post slug narrows it
;;;; to that post's validation and PDPA scan.
;;;; test:  structural assertions over the built tree plus the corpus gates.
(in-package #:nurazhar.site)

(defun %step (label thunk)
  "Run THUNK as one check. Returns 0 or 1 and announces the result."
  (format t "~%▶ ~A~%" label)
  (finish-output)
  (handler-case
      (let ((code (funcall thunk)))
        (if (= code 0)
            (progn (format t "   ✓ ~A~%" label) 0)
            (progn (format t "❌ failed: ~A~%" label) 1)))
    (error (e)
      (format t "❌ failed: ~A — ~A~%" label e)
      1)))

(defun gate-check (&optional target &rest args)
  "Preflight. No target: infrastructure plus the whole corpus.
   A slug or path: validate and PDPA-scan just that post."
  (declare (ignore args))
  (let ((target (and target (trim target)))
        (failures 0))
    (if (and target (not (string= target "")) (not (string= target "--all-posts")))
        (progn
          (incf failures (%step (cat "validate-post " target)
                                (lambda () (gate-validate-post target))))
          (incf failures (%step (cat "pdpa-scan " target)
                                (lambda () (gate-pdpa-scan target)))))
        (dolist (step (list (cons "doctor" (lambda () (gate-doctor nil t)))
                            (cons "validate-links" #'gate-validate-links)
                            (cons "no-public-dates" #'gate-no-public-dates)
                            (cons "neutral-scan" (lambda () (gate-neutral-scan)))
                            (cons "ip-leak-scan" (lambda () (gate-ip-leak-scan)))
                            (cons "guard-content" (lambda () (gate-guard-content)))
                            (cons "pdpa-scan" (lambda () (gate-pdpa-scan)))
                            (cons "spellcheck" (lambda () (gate-spellcheck)))))
          (incf failures (%step (car step) (cdr step)))))
    (format t "~%~A~%" (if (zerop failures) "✅ check passed" (format nil "❌ check failed (~D step(s))" failures)))
    (if (zerop failures) 0 1)))

(defun %listings-in-sync-p ()
  "Archive and llms-full.txt must list the identical post set."
  (handler-case (progn (assert-listings-in-sync!) t)
    (error (e) (format t "~A~%" e) nil)))

(defun %artifacts-only-range-p (rev-range)
  "True when every file REV-RANGE touches is a build artifact, i.e. lives
   under docs/. Such a commit only restamps what the build writes."
  (let ((names (sh-out "git" "diff" "--name-only" rev-range)))
    (and (not (string= (trim names) ""))
         (loop for line in (uiop:split-string names :separator '(#\Newline))
             for name = (trim line)
             always (or (string= name "")
                        (uiop:string-prefix-p "docs/" name))))))

(defun %stamp-matches-head-p ()
  "The stamp is written before it can be committed, so a restamp commit always
   records its parent. Accept the stamp when it names HEAD, or when every
   commit since the stamp only rewrote build artifacts under docs/."
  (let* ((path (repo-file "docs/version.json"))
         (head (trim (sh-out "git" "rev-parse" "--short" "HEAD"))))
    (cond
      ((not (probe-file path))
       (format t "docs/version.json is missing~%") nil)
      (t
       (let* ((data (json-parse (uiop:read-file-string path)))
              (commit (or (gethash "commit" data) "")))
         (cond
           ((string= commit head)
            (format t "stamp commit ~A matches HEAD~%" head) t)
           ((and (plusp (length commit))
                 (handler-case (%artifacts-only-range-p (cat commit ".." head))
               (error () nil)))
            (format t "stamp commit ~A, HEAD ~A is its restamp commit (docs/ only)~%" commit head) t)
           (t
            (format t "stamp commit ~A does not match HEAD ~A~%" commit head) nil)))))))

(defun gate-test ()
  "Structural assertions over the built tree plus the corpus gates."
  (let ((failures 0)
        (tests (list
                (cons "no-public-dates" #'gate-no-public-dates)
                (cons "archive/llms-full post sets agree"
                      (lambda () (if (%listings-in-sync-p) 0 1)))
                (cons "extensionless internal links" #'gate-validate-links)
                (cons "guard-content" (lambda () (gate-guard-content)))
                (cons "spellcheck" (lambda () (gate-spellcheck)))
                (cons "version stamp matches HEAD"
                      (lambda () (if (%stamp-matches-head-p) 0 1))))))
    (dolist (test tests)
      (incf failures (%step (car test) (cdr test))))
    (format t "~%~A~%" (if (zerop failures)
                           (format nil "✅ test passed (~D)" (length tests))
                           (format nil "❌ test failed (~D of ~D)" failures (length tests))))
    (if (zerop failures) 0 1)))

(defun gate-live-p ()
  "Local HEAD, origin/main and the live stamp must agree. An HTTP 200 alone
   never counts as deployed; the stamp commit is the evidence."
  (let* ((head (trim (sh-out "git" "rev-parse" "--short" "HEAD")))
         (origin (handler-case (trim (sh-out "git" "rev-parse" "--short" "origin/main"))
                   (error () "")))
         (live-json (handler-case
                        (sh-out "curl" "-fsS" "--max-time" "20"
                                "https://nurazhar.com/version.json")
                      (error (e) (format t "live fetch failed: ~A~%" e) nil)))
         (live (and live-json (gethash "commit" (json-parse live-json)))))
    (format t "~&local  ~A~%origin ~A~%live   ~A~%" head origin (or live "unreachable"))
    (cond ((null live) (format t "❌ live stamp unreachable~%") 1)
          ((string= head live) (format t "✅ live matches HEAD~%") 0)
          (t (format t "❌ live stamp does not match HEAD~%") 1))))
