\ OpenSubtitles Hash (OSHash) v2.0.0 - Forth implementation (gforth).
\ hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
\ Forth cells are 64-bit here and addition wraps naturally; REPOSITION-FILE
\ seeks to the last 64 KB without streaming the file.

65536 constant CHUNK
create BUF CHUNK allot
variable OSACC
variable FID
variable FSIZE
create HEXBUF 16 allot

\ assemble 8 little-endian bytes at addr into a 64-bit unsigned cell
: u64@le ( addr -- u )
  0 8 0 do
    over i + c@   ( addr acc byte )
    i 3 lshift lshift  ( addr acc byte<<8i )
    +
  loop nip ;

\ add the little-endian uint64 sum of the first n bytes of BUF to OSACC
: sum-region ( n -- )
  8 / 0 ?do
    BUF i 8 * + u64@le OSACC +!
  loop ;

: nibble>char ( n -- c )
  dup 10 < if [char] 0 + else 10 - [char] a + then ;

: .hash ( u -- )   \ 16 lowercase hex digits, MSB first
  16 0 do
    dup  15 i - 4 *  rshift  15 and  nibble>char
    HEXBUF i + c!
  loop drop
  HEXBUF 16 type cr ;

\ print an error to stderr and exit with status 1
: fail ( c-addr u -- )  stderr write-line drop  1 (bye) ;

\ refuse an incomplete chunk, or one that is a single 8-byte pattern repeated
: check-chunk ( n -- n )
  dup CHUNK <> if s" Short read: could not read a full 64 KB chunk" fail then
  BUF CHUNK 8 -  BUF 8 +  CHUNK 8 -  compare 0= if
    s" Placeholder file: first or last 64 KB is one repeated pattern" fail
  then ;

: oshash ( c-addr u -- u )
  r/o open-file throw FID !
  OSACC off
  FID @ file-size throw drop  CHUNK 2* u< if
    s" File too small: minimum is 131072 bytes" fail
  then
  \ first 64 KB
  0. FID @ reposition-file throw
  BUF CHUNK FID @ read-file throw  check-chunk sum-region
  \ file size (low cell is enough for any real file)
  FID @ file-size throw drop  ( size )  dup FSIZE !  dup OSACC +!
  \ last 64 KB
  CHUNK -  ( lastoff )
  s>d FID @ reposition-file throw
  BUF CHUNK FID @ read-file throw  check-chunk sum-region
  FID @ close-file throw
  \ Both chunks summed to zero: the file has a size but no contents
  OSACC @ FSIZE @ = if
    s" Placeholder file: has a size but no contents" fail
  then
  OSACC @ ;

: main
  next-arg dup 0= if
    2drop ." Usage: oshash <file>" cr 1 (bye)
  then
  oshash .hash
  bye ;

main
