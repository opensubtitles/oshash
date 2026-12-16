#!/usr/bin/env python3
"""
OpenSubtitles Hash (OSHash) v2.0.0 - Python implementation.
Algorithm: file_size + uint64_le_sum(first_64KB) + uint64_le_sum(last_64KB)
All arithmetic wraps at 64 bits.
"""
import struct
import sys
import os

CHUNK_SIZE = 65536  # 64 KB
LONG_LONG_FORMAT = '<q'  # little-endian signed int64


def sum_chunk(f, offset: int) -> int:
    """Sum the 64 KB chunk at offset as little-endian 64-bit words."""
    f.seek(offset)
    chunk = f.read(CHUNK_SIZE)
    if len(chunk) != CHUNK_SIZE:
        raise ValueError("Short read: could not read a full 64 KB chunk")
    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    if chunk[8:] == chunk[:-8]:
        raise ValueError("Placeholder file: first or last 64 KB is one repeated pattern")
    return sum(val for (val,) in struct.iter_unpack(LONG_LONG_FORMAT, chunk))


def compute_hash(filepath: str) -> str:
    filesize = os.path.getsize(filepath)
    if filesize < CHUNK_SIZE * 2:
        raise ValueError("File too small: minimum is 131072 bytes")

    with open(filepath, "rb") as f:
        hash_val = filesize + sum_chunk(f, 0) + sum_chunk(f, filesize - CHUNK_SIZE)
    hash_val &= 0xFFFFFFFFFFFFFFFF

    # Both chunks summed to zero: the file has a size but no contents
    if hash_val == filesize:
        raise ValueError("Placeholder file: has a size but no contents")

    return "%016x" % hash_val


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <file>")
        sys.exit(1)
    filepath = sys.argv[1]
    result = compute_hash(filepath)
    print(result)
