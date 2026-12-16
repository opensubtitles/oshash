;;; OpenSubtitles Hash (OSHash) v2.0.0 - Common Lisp implementation (SBCL).

(defun get-lvalue (stream)
  (let ((n 0) (m 1))
    (loop for x from 0 to 7 do
      (let ((c (read-byte stream)))
        (setf n (+ n (* c m)))
        (setf m (* m 256))))
    n))

(defun sum-chunk (stream)
  "Sum the next 64KB of STREAM as little-endian uint64 words. READ-BYTE signals
an error on a short read."
  (loop for x from 0 to 8191
        for word = (get-lvalue stream)
        for first = word then first
        sum word into total
        count (= word first) into same
        finally (when (= same 8192)
                  (error "Placeholder file: first or last 64 KB is one repeated pattern"))
                (return total)))

(defun compute-hash (path)
  (with-open-file (in (sb-ext:native-pathname path) ; no wildcards: [ ] * \
                   :element-type '(unsigned-byte 8))
    (let* ((len (file-length in))
           (hash len))
      (when (< len (* 2 65536))
        (error "File too small: minimum is 131072 bytes"))

      ;; Hash first 64KB
      (incf hash (sum-chunk in))

      ;; Hash last 64KB
      (file-position in (- len 65536))
      (incf hash (sum-chunk in))

      (setf hash (logand hash #xFFFFFFFFFFFFFFFF))

      ;; Both chunks summed to zero: the file has a size but no contents
      (when (= hash len)
        (error "Placeholder file: has a size but no contents"))

      (format nil "~16,'0x" hash))))

(let ((args (cdr sb-ext:*posix-argv*)))
  (if (null args)
      (progn
        (format *error-output* "Usage: sbcl --script oshash.lisp <file>~%")
        (sb-ext:exit :code 1))
      (format t "~a~%" (string-downcase (compute-hash (car args))))))
