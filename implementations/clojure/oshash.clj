;; OpenSubtitles Hash (OSHash) v2.0.0 - Clojure implementation.
;; Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)

(import '[java.io RandomAccessFile IOException]
        '[java.nio ByteBuffer ByteOrder]
        '[java.util Arrays])

(def chunk-size 65536)

(defn sum-chunk
  "Sums the 64KB chunk at offset as little-endian uint64 words (wrapping).
  .readFully throws if the chunk can't be read in full."
  [raf offset]
  (let [buf (byte-array chunk-size)]
    (.seek raf offset)
    (.readFully raf buf)
    (when (Arrays/equals (Arrays/copyOfRange buf 0 (- chunk-size 8))
                         (Arrays/copyOfRange buf 8 chunk-size))
      (throw (IOException. "Placeholder file: first or last 64 KB is one repeated pattern")))
    (let [words (-> (ByteBuffer/wrap buf) (.order ByteOrder/LITTLE_ENDIAN) .asLongBuffer)]
      (loop [i 0 h 0]
        (if (< i (/ chunk-size 8))
          (recur (inc i) (unchecked-add h (.get words)))
          h)))))

(defn compute-hash [filepath]
  (with-open [raf (RandomAccessFile. filepath "r")]
    (let [fsize (.length raf)]
      (when (< fsize (* 2 chunk-size))
        (throw (IOException. "File too small: minimum is 131072 bytes")))
      (let [sum (unchecked-add (sum-chunk raf 0)
                               (sum-chunk raf (- fsize chunk-size)))]
        ;; Both chunks summed to zero: the file has a size but no contents
        (when (zero? sum)
          (throw (IOException. "Placeholder file: has a size but no contents")))
        (format "%016x" (unchecked-add fsize sum))))))

(when-let [filepath (first *command-line-args*)]
  (println (compute-hash filepath)))
