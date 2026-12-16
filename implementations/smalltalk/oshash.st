"OpenSubtitles Hash (OSHash) v2.0.0 - Smalltalk implementation (GNU Smalltalk).
 hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
 Smalltalk integers are arbitrary precision, so the running total is masked
 back to 64 bits with `mask`."

| path f size first last mask sum hash hex pad fail check |
path := Smalltalk arguments first.
mask := (1 bitShift: 64) - 1.

fail := [:message |
    FileStream stderr nextPutAll: message; nl; flush.
    ObjectMemory quit: 1 ].

"refuse an incomplete chunk, or one that is a single 8-byte pattern repeated"
check := [:bytes |
    bytes size = 65536 ifFalse: [
        fail value: 'Short read: could not read a full 64 KB chunk' ].
    (bytes copyFrom: 9 to: 65536) = (bytes copyFrom: 1 to: 65528) ifTrue: [
        fail value: 'Placeholder file: first or last 64 KB is one repeated pattern' ] ].

f := FileStream open: path mode: FileStream read.
size := f size.
size < 131072 ifTrue: [
    fail value: 'File too small: minimum is 131072 bytes' ].
first := f next: 65536.
f position: size - 65536.
last := f next: 65536.
f close.
check value: first.
check value: last.

"sum the bytes as little-endian unsigned 64-bit words; each character's
 value is its byte (0-255)"
sum := [:bytes | | s |
    s := 0.
    0 to: (bytes size // 8) - 1 do: [:i | | w |
        w := 0.
        0 to: 7 do: [:b | w := w + (((bytes at: (i * 8) + b + 1) value) bitShift: (8 * b)) ].
        s := (s + w) bitAnd: mask ].
    s ].

hash := (size + (sum value: first) + (sum value: last)) bitAnd: mask.

"Both chunks summed to zero: the file has a size but no contents"
hash = size ifTrue: [
    fail value: 'Placeholder file: has a size but no contents' ].

hex := (hash printString: 16) asLowercase.
pad := 16 - hex size.
pad > 0 ifTrue: [ hex := (String new: pad withAll: $0), hex ].
Transcript showCr: hex.
