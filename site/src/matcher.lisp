;;;; matcher.lisp — a backtracking regular-expression engine for SBCL.
;;;;
;;;; Replaces cl-ppcre so the site build needs SBCL, ASDF and UIOP only.
;;;; Syntax: literals, '.', classes with ranges and negation, the escapes
;;;; \d \D \w \W \s \S \n \t \r and \<punct>, anchors ^ $ \A \z,
;;;; assertions \b \B, capturing and (?:...) groups, alternation |,
;;;; quantifiers * + ? {n} {n,m} with lazy '?' suffixes, and the head flags
;;;; (?i) (?m) (?s). The package is nicknamed PPcre and CL-PPCRE so the site
;;;; sources keep calling ppcre:scan and friends unchanged.
(defpackage #:nurazhar.matcher
  (:use #:cl)
  (:nicknames #:ppcre #:cl-ppcre)
  (:export #:scan #:scan-to-strings #:all-matches #:all-matches-as-strings
           #:regex-replace #:regex-replace-all #:split #:quote-meta-chars
           #:do-scans #:do-matches #:do-matches-as-strings
           #:do-register-groups #:create-scanner))
(in-package #:nurazhar.matcher)

;;; ── Matching context ───────────────────────────────────────────────────

(defvar *str* "")
(defvar *end* 0)
(defvar *fold* nil)
(defvar *dotall* nil)
(defvar *multiline* nil)

;;; ── Character predicates ──────────────────────────────────────────────

(declaim (inline %digit-p %word-p %space-p))

(defun %digit-p (c) (and c (digit-char-p c) t))
(defun %word-p (c) (and c (or (alphanumericp c) (char= c #\_)) t))
(defun %space-p (c) (and c (member c '(#\Space #\Tab #\Newline #\Return #\Page)) t))

(defun %char-eq (a b) (if *fold* (char-equal a b) (char= a b)))

;;; ── Parser state ──────────────────────────────────────────────────────

(defvar *pat* "")
(defvar *idx* 0)
(defvar *nregs* 0)

(defun peek (&optional (off 0))
  (let ((i (+ *idx* off)))
    (when (< i (length *pat*)) (char *pat* i))))

(defun bump (&optional (n 1)) (incf *idx* n))

(defun read-int ()
  (let ((n 0))
    (loop while (and (peek) (digit-char-p (peek)))
          do (setf n (+ (* n 10) (digit-char-p (peek)))) (bump))
    n))

;;; ── Character classes ─────────────────────────────────────────────────

(defun class-atom ()
  "Read one class element: (:CHAR c), (:RANGE a b) or (:PRED fn)."
  (let ((c (peek)))
    (when (null c) (error "matcher: unterminated character class"))
    (if (char= c #\\)
        (progn
          (bump)
          (let ((e (prog1 (peek) (bump))))
            (case e
              (#\d (list :pred #'%digit-p))
              (#\D (list :pred (lambda (ch) (not (%digit-p ch)))))
              (#\w (list :pred #'%word-p))
              (#\W (list :pred (lambda (ch) (not (%word-p ch)))))
              (#\s (list :pred #'%space-p))
              (#\S (list :pred (lambda (ch) (not (%space-p ch)))))
              (#\n (list :char #\Newline))
              (#\t (list :char #\Tab))
              (#\r (list :char #\Return))
              (t (list :char e)))))
        (progn (bump) (list :char c)))))

(defun class-item-hit (item ch)
  (ecase (car item)
    (:char (if *fold* (char-equal ch (cadr item)) (char= ch (cadr item))))
    (:range (if *fold*
                (and (char>= (char-downcase ch) (char-downcase (cadr item)))
                     (char<= (char-downcase ch) (char-downcase (caddr item))))
                (and (char>= ch (cadr item)) (char<= ch (caddr item)))))
    (:pred (funcall (cadr item) ch))))

(defun parse-class ()
  "Parse [ ... ] and return a predicate over characters."
  (bump)                                        ; [
  (let ((negated (when (and (peek) (char= (peek) #\^)) (bump) t))
        (items '()))
    (loop
      (let ((c (peek)))
        (when (null c) (error "matcher: unterminated character class"))
        (when (char= c #\])
          (bump)
          (return)))
      (let ((first (class-atom)))
      (if (and (eq (car first) :char)
               (peek) (char= (peek) #\-)
               (peek 1) (not (char= (peek 1) #\])))
          (progn
            (bump)
            (let ((second (class-atom)))
              (unless (eq (car second) :char) (error "matcher: bad range"))
              (push (list :range (cadr first) (cadr second)) items)))
          (push first items))))
    (let ((all (nreverse items)) (neg negated))
      (lambda (ch)
        (let ((hit (and ch (loop for it in all thereis (class-item-hit it ch)))))
          (if neg (not hit) (and hit t)))))))

;;; ── Escapes ───────────────────────────────────────────────────────────

(defun parse-escape ()
  (bump)                                        ; backslash
  (let ((e (prog1 (peek) (bump))))
    (case e
      (#\d (list :class #'%digit-p))
      (#\D (list :class (lambda (ch) (not (%digit-p ch)))))
      (#\w (list :class #'%word-p))
      (#\W (list :class (lambda (ch) (not (%word-p ch)))))
      (#\s (list :class #'%space-p))
      (#\S (list :class (lambda (ch) (not (%space-p ch)))))
      (#\b (list :wordb))
      (#\B (list :nwordb))
      (#\A (list :bos))
      (#\z (list :eos))
      (#\Z (list :eos))
      (#\n (list :lit #\Newline))
      (#\t (list :lit #\Tab))
      (#\r (list :lit #\Return))
      (t (list :lit e)))))

;;; ── Grammar ───────────────────────────────────────────────────────────

(defun parse-primary ()
  (let ((c (peek)))
    (cond
      ((null c) (list :empty))
      ((char= c #\()
       (bump)
       (if (and (peek) (char= (peek) #\?) (peek 1) (char= (peek 1) #\:))
           (progn
             (bump 2)
             (let ((inner (parse-alt)))
               (unless (and (peek) (char= (peek) #\))) (error "matcher: missing )"))
               (bump)
               inner))
           (let ((idx (prog1 *nregs* (incf *nregs*))))
             (let ((inner (parse-alt)))
               (unless (and (peek) (char= (peek) #\))) (error "matcher: missing )"))
               (bump)
               (list :group idx inner)))))
      ((char= c #\.) (bump) (list :any))
      ((char= c #\[) (list :class (parse-class)))
      ((char= c #\^) (bump) (list :bol))
      ((char= c #\$) (bump) (list :eol))
      ((char= c #\\) (parse-escape))
      (t (bump) (list :lit c)))))

(defun make-rep (node min max)
  (let ((lazy (when (and (peek) (char= (peek) #\?)) (bump) t)))
    (list :rep node min max lazy)))

(defun parse-quantifier (node)
  (let ((c (peek)))
    (cond
      ((null c) node)
      ((char= c #\*) (bump) (make-rep node 0 nil))
      ((char= c #\+) (bump) (make-rep node 1 nil))
      ((char= c #\?) (bump) (make-rep node 0 1))
      ((and (char= c #\{) (peek 1) (digit-char-p (peek 1)))
       (let ((start *idx*))
         (handler-case
             (progn
               (bump)
               (let ((min (read-int)))
                 (cond
                   ((and (peek) (char= (peek) #\,))
                    (bump)
                    (let ((max (when (and (peek) (digit-char-p (peek))) (read-int))))
                      (unless (and (peek) (char= (peek) #\})) (error "brace"))
                      (bump)
                      (make-rep node min max)))
                   (t
                    (unless (and (peek) (char= (peek) #\})) (error "brace"))
                    (bump)
                    (make-rep node min min)))))
           (error () (setf *idx* start) node))))
      (t node))))

(defun parse-atom () (parse-quantifier (parse-primary)))

(defun parse-seq ()
  (let ((items '()))
    (loop while (and (peek) (not (member (peek) '(#\| #\)))))
          do (push (parse-atom) items))
    (cond ((null items) (list :empty))
          ((null (rest items)) (first items))
          (t (cons :seq (nreverse items))))))

(defun parse-alt ()
  (let ((branches (list (parse-seq))))
    (loop while (and (peek) (char= (peek) #\|))
          do (bump) (push (parse-seq) branches))
    (if (null (rest branches)) (first branches) (cons :alt (nreverse branches)))))

;;; ── Compilation ───────────────────────────────────────────────────────

(defstruct (regex (:constructor %make-regex))
  nodes nregs fold dotall multiline)

(defun strip-flags (pattern)
  "Consume leading (?ims) groups. Returns pattern, fold, multiline, dotall."
  (let ((i 0) (fold nil) (multi nil) (dot nil) (len (length pattern)))
    (loop
      (if (and (< (+ i 3) len)
               (char= (char pattern i) #\()
               (char= (char pattern (1+ i)) #\?))
          (let ((j (+ i 2)) (good t))
            (loop while (and (< j len) (member (char pattern j) '(#\i #\m #\s)))
                  do (case (char pattern j)
                       (#\i (setf fold t))
                       (#\m (setf multi t))
                       (#\s (setf dot t)))
                     (incf j))
            (if (and good (< j len) (char= (char pattern j) #\)))
                (setf i (1+ j))
                (return)))
          (return)))
    (values (subseq pattern i) fold multi dot)))

(defun compile-pattern (pattern)
  (multiple-value-bind (body fold multi dot) (strip-flags pattern)
    (let ((*pat* body) (*idx* 0) (*nregs* 0))
      (let ((nodes (parse-alt)))
        (unless (>= *idx* (length *pat*))
          (error "matcher: trailing input at ~D in ~S" *idx* pattern))
        (%make-regex :nodes nodes :nregs *nregs*
                      :fold fold :multiline multi :dotall dot)))))

;;; ── Matcher ───────────────────────────────────────────────────────────

(declaim (inline at-char))
(defun at-char (pos) (when (< pos *end*) (char *str* pos)))

(defun word-boundary-p (pos)
  (let ((before (when (> pos 0) (char *str* (1- pos))))
        (after (when (< pos (length *str*)) (char *str* pos))))
    (not (eq (and (%word-p before) t) (and (%word-p after) t)))))

(defun set-capture (caps idx start end)
  (let ((new (copy-seq caps)))
    (setf (aref new idx) (cons start end))
    new))

(defun m-seq (nodes pos caps cont)
  (if (null nodes)
      (funcall cont pos caps)
      (m-node (first nodes) pos caps
              (lambda (p c) (m-seq (rest nodes) p c cont)))))

(defun m-rep (node min max lazy pos caps cont count)
  (labels ((more ()
             (when (or (null max) (< count max))
               (m-node node pos caps
              (lambda (p c)
                (if (= p pos)
                    (when (>= (1+ count) min) (funcall cont p c))
                    (m-rep node min max lazy p c cont (1+ count)))))))
           (done () (when (>= count min) (funcall cont pos caps))))
    (if lazy (or (done) (more)) (or (more) (done)))))

(defun m-node (node pos caps cont)
  (case (car node)
    (:lit
     (let ((c (at-char pos)))
       (when (and c (%char-eq c (cadr node))) (funcall cont (1+ pos) caps))))
    (:any
     (let ((c (at-char pos)))
       (when (and c (or *dotall* (not (char= c #\Newline))))
         (funcall cont (1+ pos) caps))))
    (:class
     (let ((c (at-char pos)))
       (when (and c (funcall (cadr node) c)) (funcall cont (1+ pos) caps))))
    (:seq (m-seq (cdr node) pos caps cont))
    (:alt (loop for branch in (cdr node) thereis (m-node branch pos caps cont)))
    (:group
     (let ((idx (cadr node)) (inner (caddr node)))
       (m-node inner pos caps
               (lambda (p c) (funcall cont p (set-capture c idx pos p))))))
    (:nogroup (m-node (cadr node) pos caps cont))
    (:rep (m-rep (cadr node) (caddr node) (cadddr node) (nth 4 node) pos caps cont 0))
    (:bol
     (when (or (= pos 0)
                (and *multiline* (> pos 0) (char= (char *str* (1- pos)) #\Newline)))
       (funcall cont pos caps)))
    (:eol
     (when (or (= pos *end*)
               (and (< pos *end*) (char= (char *str* pos) #\Newline))
               (and (= pos (1- *end*)) (char= (char *str* (1- *end*)) #\Newline)))
       (funcall cont pos caps)))
    (:bos (when (= pos 0) (funcall cont pos caps)))
    (:eos (when (= pos *end*) (funcall cont pos caps)))
    (:wordb (when (word-boundary-p pos) (funcall cont pos caps)))
    (:nwordb (when (not (word-boundary-p pos)) (funcall cont pos caps)))
    (:empty (funcall cont pos caps))
    (t (error "matcher: unknown node ~S" (car node)))))

(defun run-at (regex string start end)
  (let ((*str* string) (*end* end)
        (*fold* (regex-fold regex))
        (*dotall* (regex-dotall regex))
        (*multiline* (regex-multiline regex))
        (caps (make-array (regex-nregs regex) :initial-element nil)))
    (m-node (regex-nodes regex) start caps
            (lambda (p c) (list start p c)))))

(defun next-match (regex string from len)
  (loop for pos from from to len
        for m = (run-at regex string pos len)
        when m return m))

;;; ── Public API ────────────────────────────────────────────────────────

(defun scan (pattern string &key (start 0) end)
  (let* ((regex (compile-pattern pattern))
         (len (or end (length string)))
         (m (next-match regex string start len)))
    (when m
      (let* ((caps (third m)) (n (length caps))
             (rs (make-array n :initial-element nil))
             (re (make-array n :initial-element nil)))
        (loop for i below n
              for cell = (aref caps i)
              when cell do (setf (aref rs i) (car cell) (aref re i) (cdr cell)))
        (values (first m) (second m) rs re)))))

(defun scan-to-strings (pattern string &key (start 0) end)
  (let* ((regex (compile-pattern pattern))
         (len (or end (length string)))
         (m (next-match regex string start len)))
    (when m
      (values (subseq string (first m) (second m))
              (map 'vector (lambda (cell)
                             (if cell (subseq string (car cell) (cdr cell)) nil))
                   (third m))))))

(defun all-matches (pattern string)
  (let ((regex (compile-pattern pattern)) (len (length string)) (acc '()) (pos 0))
    (loop
      (let ((m (next-match regex string pos len)))
        (when (null m) (return))
        (let ((s (first m)) (e (second m)))
          (push s acc) (push e acc)
          (setf pos (if (= e s) (1+ e) e)))
        (when (> pos len) (return))))
    (nreverse acc)))

(defun all-matches-as-strings (pattern string)
  (loop for (s e) on (all-matches pattern string) by #'cddr
        collect (subseq string s e)))

(defun split (pattern string &key limit)
  (let ((regex (compile-pattern pattern)) (len (length string)) (acc '())
        (pos 0) (count 0))
    (loop
      (when (and limit (>= count (1- limit))) (return))
      (when (>= pos len) (return))
      (let ((m (next-match regex string pos len)))
        (unless m (return))
        (let ((s (first m)) (e (second m)))
          (push (subseq string pos s) acc)
          (incf count)
          (setf pos (if (= e s) (1+ e) e)))))
    (push (subseq string (min pos len) len) acc)
    (let ((pieces (nreverse acc)))
      (loop while (and pieces (string= "" (car (last pieces))))
            do (setf pieces (butlast pieces)))
      (when (null pieces) (return-from split nil))
      pieces)))

(defun %replacement (template string caps)
  (if (functionp template)
      (funcall template string)
      (with-output-to-string (out)
        (loop with i = 0 with n = (length template)
              while (< i n)
              for c = (char template i)
              do (cond
                   ((and (char= c #\\)
                         (< (1+ i) n)
                         (digit-char-p (char template (1+ i))))
                    (let* ((k (1- (digit-char-p (char template (1+ i))))))
                      (unless (< k (length caps))
                        (error "matcher: replacement refers to register ~D" (1+ k)))
                      (let ((cell (aref caps k)))
                        (when cell
                          (write-string (subseq string (car cell) (cdr cell)) out)))
                      (incf i 2)))
                   (t (write-char c out) (incf i)))))))

(defun regex-replace (pattern string replacement)
  (let* ((regex (compile-pattern pattern)) (len (length string))
         (m (next-match regex string 0 len)))
    (if (null m)
        string
        (concatenate 'string
                     (subseq string 0 (first m))
                     (%replacement replacement string (third m))
                     (subseq string (second m))))))

(defun regex-replace-all (pattern string replacement)
  (let ((regex (compile-pattern pattern)) (len (length string))
      (out (make-string-output-stream)) (pos 0))
    (loop
      (let ((m (next-match regex string pos len)))
        (when (null m) (return))
        (let ((s (first m)) (e (second m)))
          (write-string (subseq string pos s) out)
          (write-string (%replacement replacement string (third m)) out)
          (cond ((> e s) (setf pos e))
                ((< s len) (write-char (char string s) out) (setf pos (1+ s)))
                (t (setf pos (1+ s)))))
        (when (> pos len) (return))))
    (write-string (subseq string (min pos len)) out)
    (get-output-stream-string out)))

(defun quote-meta-chars (string)
  (with-output-to-string (out)
    (loop for c across string
          do (if (member c '(#\\ #\| #\( #\) #\[ #\] #\{ #\} #\* #\+ #\?
                             #\. #\^ #\$))
                 (progn (write-char #\\ out) (write-char c out))
                 (write-char c out)))))

;;; ── Iteration macros ─────────────────────────────────────────────────

(defmacro do-scans ((match-start match-end reg-starts reg-ends pattern string)
  &body body)
  (let* ((rx (gensym)) (s (gensym)) (n (gensym)) (p (gensym)) (m (gensym))
         (caps (gensym)) (i (gensym)) (cell (gensym)) (len (gensym))
         (decls (loop for f in body
                     while (and (consp f) (eq (car f) 'declare))
                     collect f))
         (main (nthcdr (length decls) body)))
    `(let* ((,rx (compile-pattern ,pattern))
            (,s ,string)
            (,n (length ,s))
            (,p 0))
   (loop
     (let* ((,m (next-match ,rx ,s ,p ,n))
            (,caps (and ,m (third ,m)))
            (,len (and ,caps (length ,caps))))
       (unless ,m (return))
       (let ((,match-start (first ,m))
             (,match-end (second ,m))
             (,reg-starts (make-array ,len :initial-element nil))
             (,reg-ends (make-array ,len :initial-element nil)))
         ,@decls
         (loop for ,i below ,len
               do (let ((,cell (aref ,caps ,i)))
                    (when ,cell
                      (setf (aref ,reg-starts ,i) (car ,cell)
                            (aref ,reg-ends ,i) (cdr ,cell)))))
         ,@main
         (setf ,p (if (= ,match-end ,match-start) (1+ ,match-end) ,match-end))))))))

(defmacro do-matches-as-strings ((var pattern string) &body body)
  (let ((m (gensym)))
    `(dolist (,m (all-matches-as-strings ,pattern ,string))
       (let ((,var ,m)) ,@body))))

(defmacro do-register-groups ((&rest vars) (pattern string) &body body)
  (let ((rx (gensym)) (s (gensym)) (n (gensym)) (p (gensym)) (m (gensym))
        (caps (gensym)))
    `(let* ((,rx (compile-pattern ,pattern))
            (,s ,string)
            (,n (length ,s))
            (,p 0))
       (loop
         (let ((,m (next-match ,rx ,s ,p ,n)))
           (unless ,m (return))
           (let ((,caps (third ,m)))
             (let (,@(loop for v in vars
                           for k from 0
                           collect `(,v (let ((cell (aref ,caps ,k)))
                                          (when cell
                                            (subseq ,s (car cell) (cdr cell)))))))
               ,@body))
           (setf ,p (if (= (second ,m) (first ,m)) (1+ (second ,m)) (second ,m)))
           (when (> ,p ,n) (return)))))))
