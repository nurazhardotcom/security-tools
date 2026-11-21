;;;; src/core.lisp
(in-package :security.core)

;;; A ROW is an immutable-by-convention, insertion-ordered string map.  Unlike
;;; unordered hash tables, its entries are exactly the CSV column order.
(defstruct (row (:constructor %make-row (entries)))
  (entries nil :type list :read-only t))

(defun make-row (&optional entries)
  "Construct an ordered row from (KEY . VALUE) pairs."
  (%make-row (copy-alist entries)))

(defun row-get (row key &optional default)
  "Return KEY's value in ROW, or DEFAULT when it is absent."
  (let ((entry (and row (assoc key (row-entries row)))))
    (if entry (cdr entry) default)))

(defun %row-put (row key value)
  (let ((entries nil) (found nil))
    (dolist (entry (and row (row-entries row)))
      (cond ((eql (car entry) key)
             (unless found
               (push (cons key value) entries)
               (setf found t)))
            (t (push entry entries))))
    (unless found (push (cons key value) entries))
    (%make-row (nreverse entries))))

(defun row-assoc (row &rest key-values)
  "Return ROW with each KEY VALUE associated, preserving existing key order.
New keys are appended from left to right.  The input row is never mutated."
  (assert (evenp (length key-values)) ()
          "ROW-ASSOC requires an even number of key/value arguments")
  (let ((result (or row (make-row))))
    (loop for (key value) on key-values by #'cddr
          do (setf result (%row-put result key value)))
    result))

(defun row= (left right)
  "Compare two rows by their ordered key/value entries."
  (and (row-p left) (row-p right)
       (equal (row-entries left) (row-entries right))))

(defun text (value)
  "String conversion for CSV values, with NIL representing an empty field."
  (cond ((null value) "")
        ((stringp value) value)
        (t (princ-to-string value))))

(defun lower-case (value)
  (string-downcase (text value)))

(defun blank-p (value)
  (or (null value)
      (every (lambda (character)
               (member character '(#\Space #\Tab #\Newline #\Return #\Page)))
             (text value))))

(defun clamp (low high value)
  (min high (max low value)))

(defun round2 (value)
  "Round to two decimal places, using java.lang.Math.round's tie direction."
  (let ((scaled (* (coerce value 'double-float) 100d0)))
    (/ (floor (+ scaled 0.5d0)) 100d0)))

(defun %decimal-string-p (string)
  "Accept complete Java-style decimal floating point syntax, without NaN."
  (let ((i 0) (length (length string)) (whole 0) (fraction 0))
    (when (and (< i length) (find (char string i) "+-")) (incf i))
    (loop while (and (< i length) (digit-char-p (char string i)))
          do (incf i) (incf whole))
    (when (and (< i length) (char= (char string i) #\.))
      (incf i)
      (loop while (and (< i length) (digit-char-p (char string i)))
            do (incf i) (incf fraction)))
    (and (plusp (+ whole fraction))
         (progn
           (when (and (< i length) (find (char string i) "eE"))
             (incf i)
             (when (and (< i length) (find (char string i) "+-")) (incf i))
             (let ((start i))
               (loop while (and (< i length) (digit-char-p (char string i)))
                     do (incf i))
               (when (= i start) (return-from %decimal-string-p nil))))
           (= i length)))))

(defun to-double (value)
  "Parse a complete decimal string to a double, or return NIL when invalid."
  (cond
    ((realp value) (coerce value 'double-float))
    ((not (stringp value)) nil)
    (t (let* ((trimmed (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                                    value))
              (*read-default-float-format* 'double-float)
              (*read-eval* nil)
              (*read-base* 10))
         (when (%decimal-string-p trimmed)
           (let* ((dot (position #\. trimmed))
                  (normalized
                    (cond ((and dot (= dot 0)) (concatenate 'string "0" trimmed))
                          ((and dot (= dot 1) (find (char trimmed 0) "+-"))
                           (concatenate 'string (subseq trimmed 0 1) "0"
                                        (subseq trimmed 1)))
                          (t trimmed))))
             (handler-case
                 (let ((number (read-from-string normalized)))
                   (and (realp number) (coerce number 'double-float)))
               (error () nil))))))))

(defun fixed (value &optional (digits 2))
  "Format a finite number with fixed, locale-independent decimal digits.
SBCL prints a decimal point for zero decimal digits; external CSV does not."
  (let ((result (format nil (format nil "~~,~dF" digits)
                        (coerce value 'double-float))))
    (if (and (zerop digits) (plusp (length result))
             (char= (char result (1- (length result))) #\.))
        (subseq result 0 (1- (length result)))
        result)))

(defun string-join (separator values)
  (with-output-to-string (out)
    (loop for value in values
          for first = t then nil
          unless first do (write-string separator out)
          do (write-string (text value) out))))

(defun tokens (value)
  "Return lowercase ASCII alphanumeric tokens in their original order."
  (let ((result nil) (token (make-string-output-stream)))
    (flet ((flush-token ()
             (let ((word (get-output-stream-string token)))
               (when (plusp (length word)) (push word result)))))
      (unless (blank-p value)
        (loop for character across (string-downcase (text value))
              if (or (char<= #\a character #\z)
                     (char<= #\0 character #\9))
                do (write-char character token)
              else do (flush-token)))
      (flush-token))
    (nreverse result)))

;; RFC 4180, with the same deliberately lenient handling as the original.
(defun read-csv-rows (csv-text)
  "Return CSV as a list of string-field rows; embedded newlines are preserved."
  (when (null csv-text) (return-from read-csv-rows nil))
  (let ((length (length csv-text)) (index 0) (state :field)
        (field (make-string-output-stream)) (row nil) (rows nil) (touched nil))
    (labels ((finish-row ()
               (let ((full-row (nconc row (list (get-output-stream-string field)))))
                 (unless (and (equal full-row '("")) (not touched))
                   (push full-row rows)))
               (setf row nil touched nil))
             (finish-field ()
               (setf row (nconc row (list (get-output-stream-string field)))))
             (add (character) (write-char character field)))
      (loop while (< index length)
            for character = (char csv-text index)
            for separator = (or (char= character #\Newline)
                                (char= character #\Return))
            for crlf = (and (char= character #\Return)
                            (< (1+ index) length)
                            (char= (char csv-text (1+ index)) #\Newline))
            do
            (ecase state
              (:field
               (cond ((char= character #\")
                      (setf state :quoted touched t))
                     ((char= character #\,) (finish-field))
                     (separator (finish-row))
                     (t (add character) (setf touched t))))
              (:quoted
               (if (char= character #\")
                   (setf state :after-quote)
                   (add character)))
              (:after-quote
               (cond ((char= character #\") (add character) (setf state :quoted))
                     ((char= character #\,) (finish-field) (setf state :field))
                     (separator (finish-row) (setf state :field))
                     (t (add character) (setf state :field)))))
            (incf index (if (and crlf (not (eq state :quoted))) 2 1)))
      (let ((last-field (get-output-stream-string field)))
        (when (or touched (not (blank-p last-field)) row)
          (push (nconc row (list last-field)) rows)))
      (nreverse rows))))

(defun field->csv (value)
  (let ((string (text value)))
    (if (some (lambda (character) (find character (list #\, #\" #\Newline #\Return))) string)
        (with-output-to-string (out)
          (write-char #\" out)
          (loop for character across string
                when (char= character #\") do (write-char #\" out)
                do (write-char character out))
          (write-char #\" out))
        string)))

(defun rows->csv (rows)
  (string-join (string #\Newline)
               (mapcar (lambda (row)
                         (string-join "," (mapcar #'field->csv row))) rows)))

(defun csv->maps (csv-text)
  "Read CSV as ordered ROW objects; blank input returns NIL."
  (let ((rows (read-csv-rows csv-text)))
    (when rows
      (let ((headers (mapcar (lambda (header)
                               (intern (string-upcase
                                        (string-trim '(#\Space #\Tab #\Newline #\Return #\Page) header)) :keyword))
                             (first rows))))
        (mapcar (lambda (fields)
                  (let ((result (make-row)))
                    (loop for key in headers
                          for value in fields
                          do (setf result (row-assoc result key value)))
                    result))
                (rest rows))))))

(defun maps->csv (rows)
  "Serialize ordered ROW objects, appending any newly encountered column keys."
  (if (null rows)
      ""
      (let ((headers nil))
        (dolist (row rows)
          (dolist (entry (row-entries row))
            (unless (member (car entry) headers)
              (setf headers (nconc headers (list (car entry)))))))
        (rows->csv
         (cons (mapcar (lambda (key) (string-downcase (symbol-name key))) headers)
               (mapcar (lambda (row)
                         (mapcar (lambda (key) (row-get row key)) headers)) rows))))))

(defun read-csv-file (path)
  (csv->maps (uiop:read-file-string path :external-format :utf-8)))

(defun write-text-file (path content)
  (uiop:with-output-file (out path :if-exists :supersede
                          :if-does-not-exist :create :external-format :utf-8)
    (write-string content out)))

(defun frequency-alist (values)
  (let ((counts (make-hash-table :test #'equal)))
    (dolist (value values)
      (incf (gethash value counts 0)))
    (let ((result nil))
      (maphash (lambda (key value) (push (cons key value) result)) counts)
      (sort result #'string< :key (lambda (entry) (text (car entry)))))))

(defun distinct-count (values)
  (length (remove-duplicates values :test #'equal)))

(defun row-compare (left right keys)
  "Return T, NIL, or :EQUAL by lexicographic string comparison of KEYS."
  (dolist (key keys :equal)
    (let ((a (text (row-get left key))) (b (text (row-get right key))))
      (cond ((string< a b) (return t))
            ((string> a b) (return nil))))))
