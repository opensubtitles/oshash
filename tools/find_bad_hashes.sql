-- OSHash v2.0.0 server-side guard (MySQL / MariaDB).
--
-- Finds stored hashes that cannot belong to a usable file, from the hash and
-- the file size alone. Read-only: it reports rows, it does not change any.
--
-- Adapt `files`, `hash` (16 hex digits) and `size` (bytes) to your schema, and
-- apply the same tests to new submissions before storing them.
--
-- A chunk filled with one repeated byte b sums to b * 0x2020202020202000
-- (mod 2^64). So when BOTH chunks are such fills, hash - size equals
-- n * 0x2020202020202000 with n = 0..510, and n = 0 is a file with no contents.
-- The low byte of (hash - size) >> 13 gives n modulo 256, which leaves two
-- candidates to compare.
--
-- Not detectable here: a file where only ONE chunk is a fill. The client has to
-- refuse those, because it is the only one that sees the data.

SELECT id, hash, size,
       CASE
           WHEN size < 131072 THEN 'file too small'
           WHEN d = 0         THEN 'no contents (hash = size)'
           ELSE                    'both chunks are one repeated byte'
       END AS reason
FROM (
    SELECT id, hash, size, d, d >> 13 AS q, (d >> 13) & 255 AS n
    FROM (
        SELECT id, hash, size,
               -- (h - size) mod 2^64, written so it never goes below zero
               IF(h >= size, h - size, 18446744073709551615 - size + h + 1) AS d
        FROM (
            SELECT id, hash, CAST(size AS UNSIGNED) AS size,
                   CAST(CONV(hash, 16, 10) AS UNSIGNED) AS h
            FROM files
        ) AS parsed
    ) AS difference
) AS split
WHERE size < 131072
   OR ((d & 8191) = 0
       -- 0x1010101010101 is 0x0101010101010101 mod 2^51; 0x7FFFFFFFFFFFF is 2^51 - 1
       AND (q = ((n * 0x1010101010101) & 0x7FFFFFFFFFFFF)
            OR (n < 255 AND q = (((n + 256) * 0x1010101010101) & 0x7FFFFFFFFFFFF))));
