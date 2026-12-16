#lang racket/base
;; OpenSubtitles Hash (OSHash) v2.0.0 - Racket implementation.
;; hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
;; Racket integers are arbitrary precision, so the total is masked to 64 bits.
(require racket/format)

(define (sum-le bs)
  (define len (bytes-length bs))
  (let loop ([i 0] [acc 0])
    (if (> (+ i 8) len)
        acc
        (let ([w (for/fold ([w 0]) ([j (in-range 8)])
                   (+ w (arithmetic-shift (bytes-ref bs (+ i j)) (* 8 j))))])
          (loop (+ i 8) (+ acc w))))))

(define (fail message)
  (eprintf "~a\n" message)
  (exit 1))

;; Refuse an incomplete chunk, or one that is a single 8-byte pattern repeated.
(define (check-chunk bs)
  (unless (and (bytes? bs) (= (bytes-length bs) 65536))
    (fail "Short read: could not read a full 64 KB chunk"))
  (when (equal? (subbytes bs 8) (subbytes bs 0 65528))
    (fail "Placeholder file: first or last 64 KB is one repeated pattern")))

(define args (current-command-line-arguments))
(when (zero? (vector-length args))
  (eprintf "Usage: oshash <file>\n")
  (exit 1))

(define path (vector-ref args 0))
(define size (file-size path))
(when (< size 131072)
  (fail "File too small: minimum is 131072 bytes"))
(define in (open-input-file path))
(define first-chunk (read-bytes 65536 in))
(file-position in (- size 65536))
(define last-chunk (read-bytes 65536 in))
(close-input-port in)
(check-chunk first-chunk)
(check-chunk last-chunk)

(define mask (- (expt 2 64) 1))
(define hash (bitwise-and (+ size (sum-le first-chunk) (sum-le last-chunk)) mask))
;; Both chunks summed to zero: the file has a size but no contents
(when (= hash size)
  (fail "Placeholder file: has a size but no contents"))
(printf "~a\n" (~r hash #:base 16 #:min-width 16 #:pad-string "0"))
