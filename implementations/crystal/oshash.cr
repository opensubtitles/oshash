# OpenSubtitles Hash (OSHash) v2.0.0 - Crystal implementation.
# Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)

CHUNK_SIZE = 65536

# Sum a 64KB chunk as little-endian UInt64 words, refusing one that is a single
# 8-byte pattern repeated (all zeros, all FF, or another fill)
def sum_chunk(buf : Bytes) : UInt64
  raise "Placeholder file: first or last 64 KB is one repeated pattern" if buf[8, CHUNK_SIZE - 8] == buf[0, CHUNK_SIZE - 8]

  sum = 0_u64
  (CHUNK_SIZE // 8).times do |i|
    sum &+= IO::ByteFormat::LittleEndian.decode(UInt64, buf[i * 8, 8])
  end
  sum
end

def compute_hash(filepath : String) : String
  filesize = File.size(filepath).to_u64
  raise "File too small: minimum is 131072 bytes" if filesize < CHUNK_SIZE * 2
  hash = filesize

  File.open(filepath, "rb") do |f|
    buf = Bytes.new(CHUNK_SIZE)

    # Hash first 64KB (read_fully raises on a short read)
    f.read_fully(buf)
    hash &+= sum_chunk(buf)

    # Hash last 64KB
    f.seek(filesize.to_i64 - CHUNK_SIZE)
    f.read_fully(buf)
    hash &+= sum_chunk(buf)
  end

  # Both chunks summed to zero: the file has a size but no contents
  raise "Placeholder file: has a size but no contents" if hash == filesize

  "%016x" % hash
end

abort "Usage: oshash <file>" if ARGV.empty?
puts compute_hash(ARGV[0])
