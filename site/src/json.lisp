;;;; json.lisp — a small JSON reader, replacing yason.
;;;; Objects become hash-tables with string keys (test EQUAL), arrays become
;;;; lists, numbers become integers or doubles, and true/false/null become
;;;; T and NIL. That is exactly what the site gates consume.
(defpackage #:nurazhar.json
  (:use #:cl)
  (:nicknames #:yason)
  (:export #:parse #:parse-string))
(in-package #:nurazhar.json)

(defparameter *text* "")
(defparameter *pos* 0)

(defun peek (&optional (off 0))
  (let ((i (+ *pos* off)))
    (when (< i (length *text*)) (char *text* i))))

(defun bump (&optional (n 1)) (incf *pos* n))

(defun skip-ws ()
  (loop while (and (peek) (member (peek) '(#\Space #\Tab #\Newline #\Return)))
        do (bump)))

(defun expect (ch)
  (unless (and (peek) (char= (peek) ch))
    (error "json: expected ~S at ~D" ch *pos*))
  (bump))

(defun parse-string ()
  (expect #\")
  (let ((out (make-string-output-stream)))
    (loop
      (let ((c (peek)))
        (when (null c) (error "json: unterminated string"))
        (bump)
        (cond
          ((char= c #\") (return))
          ((char= c #\\)
           (let ((e (peek)))
             (bump)
             (case e
               (#\n (write-char #\Newline out))
               (#\t (write-char #\Tab out))
               (#\r (write-char #\Return out))
               (#\b (write-char (code-char 8) out))
               (#\f (write-char (code-char 12) out))
               (#\u (let ((code 0))
                      (dotimes (i 4) (setf code (+ (* code 16) (hex (peek)) )) (bump))
                      (write-char (code-char code) out)))
               (t (write-char e out)))))
          (t (write-char c out)))))
    (get-output-stream-string out)))

(defun hex (c)
  (or (digit-char-p c 16) (error "json: bad \\u escape")))

(defun parse-number ()
  (let ((start *pos*) (floatp nil))
    (loop while (and (peek) (member (peek) '(#\- #\+ #\. #\e #\E)) )
          do (when (member (peek) '(#\. #\e #\E)) (setf floatp t)) (bump))
    (loop while (and (peek) (digit-char-p (peek))) do (bump))
    (let ((s (subseq *text* start *pos*)))
      (if floatp (let ((*read-default-float-format* 'double-float)) (read-from-string s))
          (parse-integer s)))))

(defun parse-value ()
  (skip-ws)
  (let ((c (peek)))
    (cond
      ((null c) (error "json: unexpected end"))
      ((char= c #\{) (parse-object))
      ((char= c #\[) (parse-array))
      ((char= c #\") (parse-string))
      ((or (char= c #\-) (digit-char-p c)) (parse-number))
      ((char= c #\t) (dotimes (i 4) (unless (char= (peek) (char "true" i)) (error "json: bad literal")) (bump)) t)
      ((char= c #\f) (dotimes (i 5) (unless (char= (peek) (char "false" i)) (error "json: bad literal")) (bump)) nil)
      ((char= c #\n) (dotimes (i 4) (unless (char= (peek) (char "null" i)) (error "json: bad literal")) (bump)) nil)
      (t (error "json: unexpected ~S at ~D" c *pos*)))))

(defun parse-object ()
  (expect #\{)
  (let ((table (make-hash-table :test #'equal)))
    (skip-ws)
    (when (and (peek) (char= (peek) #\})) (bump) (return-from parse-object table))
    (loop
      (skip-ws)
      (let ((key (parse-string)))
        (skip-ws) (expect #\:)
        (setf (gethash key table) (parse-value))
        (skip-ws)
        (cond ((and (peek) (char= (peek) #\,)) (bump))
              ((and (peek) (char= (peek) #\})) (bump) (return))
              (t (error "json: expected , or } at ~D" *pos*)))))
    table))

(defun parse-array ()
  (expect #\[)
  (let ((items '()))
    (skip-ws)
    (when (and (peek) (char= (peek) #\])) (bump) (return-from parse-array nil))
    (loop
      (push (parse-value) items)
      (skip-ws)
      (cond ((and (peek) (char= (peek) #\,)) (bump))
            ((and (peek) (char= (peek) #\])) (bump) (return))
            (t (error "json: expected , or ] at ~D" *pos*))))
    (nreverse items)))

(defun parse (text)
  (let ((*text* text) (*pos* 0))
    (let ((value (parse-value)))
      (skip-ws)
      (when (< *pos* (length *text*))
        (error "json: trailing input at ~D" *pos*))
      value)))

(defun parse-string* (text) (parse text))
