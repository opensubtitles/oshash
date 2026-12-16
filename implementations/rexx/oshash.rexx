#!/usr/bin/rexx
/* OpenSubtitles Hash (OSHash) v2.0.0 - Rexx implementation (Regina).
   hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
   Rexx arithmetic is arbitrary-precision decimal, so with enough `numeric
   digits` the uint64 values add directly and we take the result // 2**64. */

numeric digits 40
parse arg path

mask = 2 ** 64

/* charin/query-size truncate large offsets to 32 bits, so the size and the
   two 64 KB chunks come from stat/head/tail (the shell-out the Bash/AWK ports use). */
/* quoted for the shell, so that no file name can be run as a command */
quoted = "'" || changestr("'", path, "'\''") || "'"

tmp = ''
address system 'mktemp -d' with output stem dir.
if dir.0 \= 1 then
  call fail 'Cannot create a temporary directory'
tmp = dir.1                     /* private to this run; removed by cleanup */

address system 'stat -L -c%s --' quoted with output stem out.
size = ''
if out.0 = 1 then size = strip(out.1)
if \datatype(size, 'W') then
  call fail 'Cannot read the file size'
if size < 131072 then
  call fail 'File too small: minimum is 131072 bytes'

first = read_chunk('head')
last = read_chunk('tail')
call cleanup

call check_chunk first
call check_chunk last

hash = size
hash = sum_region(first, hash)
hash = sum_region(last, hash)
hash = hash // mask

/* Both chunks summed to zero: the file has a size but no contents */
if hash = size then
  call fail 'Placeholder file: has a size but no contents'

say translate(d2x(hash, 16), 'abcdef', 'ABCDEF')
exit 0

fail:
  parse arg message
  call cleanup
  call lineout '<stderr>', message
  exit 1

cleanup:
  if tmp \= '' then address system 'rm -rf "' || tmp || '"'
  tmp = ''
  return

/* the first (head) or last (tail) 64 KB of the file */
read_chunk:
  parse arg tool
  address system tool || ' -c 65536 --' quoted '> "' || tmp || '/' || tool || '"'
  data = charin(tmp || '/' || tool, 1, 65536)
  call stream tmp || '/' || tool, 'c', 'close'
  return data

/* refuse an incomplete chunk, or one that is one 8-byte pattern repeated */
check_chunk:
  parse arg chunk
  if length(chunk) \= 65536 then
    call fail 'Short read: could not read a full 64 KB chunk'
  if substr(chunk, 9) == left(chunk, 65528) then
    call fail 'Placeholder file: first or last 64 KB is one repeated pattern'
  return

sum_region: procedure expose mask
  parse arg buf, acc
  n = length(buf)
  i = 1
  do while (i + 7) <= n
    w = 0
    do b = 0 to 7
      w = w + c2d(substr(buf, i + b, 1)) * (256 ** b)
    end
    acc = (acc + w) // mask
    i = i + 8
  end
  return acc
