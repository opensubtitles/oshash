// OpenSubtitles Hash (OSHash) v2.0.0 - Pony implementation.
// hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
// Pony's U64 arithmetic wraps modulo 2^64; File.seek_start reaches the last
// 64 KB without streaming the file.
use "files"

actor Main
  new create(env: Env) =>
    env.exitcode(run(env))

  fun run(env: Env): I32 =>
    try
      let path = env.args(1)?
      let fp = FilePath(FileAuth(env.root), path)
      let info = FileInfo(fp)?
      let size = info.size
      if size < 131072 then
        env.err.print("File too small: minimum is 131072 bytes")
        return 1
      end
      let file = File.open(fp)
      let first: Array[U8] val = file.read(65536)
      file.seek_start(size - 65536)
      let last: Array[U8] val = file.read(65536)
      file.dispose()
      if (first.size() != 65536) or (last.size() != 65536) then
        env.err.print("Short read: could not read a full 64 KB chunk")
        return 1
      end
      if is_constant(first) or is_constant(last) then
        env.err.print("Placeholder file: first or last 64 KB is one repeated pattern")
        return 1
      end
      let hash: U64 = size.u64() + sum_le(first) + sum_le(last)
      // Both chunks summed to zero: the file has a size but no contents
      if hash == size.u64() then
        env.err.print("Placeholder file: has a size but no contents")
        return 1
      end
      env.out.print(hex16(hash))
      0
    else
      env.err.print("Usage: oshash <file>")
      1
    end

  // True if the chunk is a single 8-byte pattern repeated
  fun is_constant(b: Array[U8] val): Bool =>
    var i: USize = 8
    while i < b.size() do
      try if b(i)? != b(i - 8)? then return false end end
      i = i + 1
    end
    true

  fun hex16(v: U64): String =>
    let digits = "0123456789abcdef"
    let out = recover String(16) end
    var shift: U64 = 64
    while shift > 0 do
      shift = shift - 4
      try out.push(digits(((v >> shift) and 0xF).usize())?) end
    end
    consume out

  fun sum_le(b: Array[U8] val): U64 =>
    var s: U64 = 0
    var i: USize = 0
    while (i + 8) <= b.size() do
      var w: U64 = 0
      var j: USize = 0
      while j < 8 do
        try w = w + (b(i + j)?.u64() << (8 * j).u64()) end
        j = j + 1
      end
      s = s + w
      i = i + 8
    end
    s
