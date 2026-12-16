# OpenSubtitles Hash (OSHash) v2.0.0 - Nim implementation.
import os, strformat, strutils

const ChunkSize = 65536

# Sum the 64KB chunk at offset as little-endian uint64 words.
proc sumChunk(f: File, offset: int64): uint64 =
  var buf: array[ChunkSize, uint8]
  f.setFilePos(offset)
  if f.readBytes(buf, 0, ChunkSize) != ChunkSize:
    raise newException(IOError, "Short read: could not read a full 64 KB chunk")

  var constant = true
  for i in 8 ..< ChunkSize:
    if buf[i] != buf[i - 8]:
      constant = false
      break
  if constant:
    raise newException(ValueError, "Placeholder file: first or last 64 KB is one repeated pattern")

  for i in countup(0, ChunkSize - 8, 8):
    var val: uint64 = 0
    for j in 0..7:
      val = val or (uint64(buf[i + j]) shl (j * 8))
    result = result + val

proc computeHash(filepath: string): string =
  let fsize = getFileSize(filepath)
  if fsize < ChunkSize * 2:
    raise newException(ValueError, "File too small: minimum is 131072 bytes")

  var hash: uint64 = uint64(fsize)
  var f = open(filepath, fmRead)
  defer: f.close()

  hash = hash + sumChunk(f, 0) + sumChunk(f, fsize - ChunkSize)

  # Both chunks summed to zero: the file has a size but no contents
  if hash == uint64(fsize):
    raise newException(ValueError, "Placeholder file: has a size but no contents")

  return toLowerAscii(fmt"{hash:016x}")

when isMainModule:
  let params = commandLineParams()
  if params.len < 1:
    stderr.writeLine("Usage: oshash <file>")
    quit(1)
  echo computeHash(params[0])
