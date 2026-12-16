#!/usr/bin/env ruby
# OpenSubtitles Hash (OSHash) v2.0.0 - Ruby implementation.

CHUNK_SIZE = 64 * 1024

# Sum the 64KB chunk at offset as little-endian uint64 words
def sum_chunk(f, offset)
  f.seek(offset, IO::SEEK_SET)
  chunk = f.read(CHUNK_SIZE)
  raise "Short read: could not read a full 64 KB chunk" if chunk.nil? || chunk.bytesize != CHUNK_SIZE
  # One 8-byte pattern repeated: all zeros, all FF, or another fill
  raise "Placeholder file: first or last 64 KB is one repeated pattern" if chunk.byteslice(8..-1) == chunk.byteslice(0...-8)

  chunk.unpack("Q<*").sum
end

def compute_hash(filename)
  filesize = File.size(filename)
  raise "File too small: minimum is 131072 bytes" if filesize < CHUNK_SIZE * 2

  hash = File.open(filename, 'rb') do |f|
    (filesize + sum_chunk(f, 0) + sum_chunk(f, filesize - CHUNK_SIZE)) & 0xffffffffffffffff
  end

  # Both chunks summed to zero: the file has a size but no contents
  raise "Placeholder file: has a size but no contents" if hash == filesize

  sprintf("%016x", hash)
end

abort "Usage: #{$0} <file>" if ARGV.empty?
puts compute_hash(ARGV[0])
