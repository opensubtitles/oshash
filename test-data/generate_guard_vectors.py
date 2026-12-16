#!/usr/bin/env python3
"""Generate the vectors that test the v2.0.0 safety guards.

Writes into test-data/guards/ (sparse where possible, so they use little disk):

  must be refused
    small.bin            131,071 bytes: one byte short of two 64 KB chunks
    placeholder.bin      1 MB sparse file: a size but no contents
    placeholder-5gb.bin  5 GB sparse file: the same, with a size past 2^32
    head-ff.bin          first 64 KB is all FF, the rest is data
    head-zero.bin        first 64 KB is all zeros, the rest is data
    tail-zero.bin        last 64 KB is all zeros (preallocated download)
    tail-pattern.bin     last 64 KB repeats one 8-byte pattern

  must be hashed
    almost.bin           all zeros except one byte in each chunk, so the guards
                         are not over-eager: 0100000000100001
    large.bin            breakdance.avi stretched to 5,000,000,000 bytes with its
                         first and last 64 KB kept: 8e245d97a3141356
"""
import os

CHUNK = 65536
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "guards")
AVI = os.path.join(HERE, "..", "public", "downloads", "breakdance.avi")


def write(name, size, pieces):
    """Create a sparse file of `size` bytes with (offset, bytes) pieces."""
    with open(os.path.join(OUT, name), "wb") as f:
        f.truncate(size)
        for offset, data in pieces:
            f.seek(offset)
            f.write(data)


def main():
    os.makedirs(OUT, exist_ok=True)
    mb = 1 << 20
    data = bytes((i * i * 31 + i * 7 + (i >> 8)) & 0xFF for i in range(2 * CHUNK))
    chunk = data[:CHUNK]

    write("small.bin", 2 * CHUNK - 1, [(0, data[:-1])])
    write("placeholder.bin", mb, [])
    write("placeholder-5gb.bin", 5 << 30, [])
    write("head-ff.bin", mb, [(0, b"\xff" * CHUNK), (mb - CHUNK, chunk)])
    write("head-zero.bin", mb, [(mb - CHUNK, chunk)])
    write("tail-zero.bin", mb, [(0, chunk)])
    write("tail-pattern.bin", mb,
          [(0, chunk), (mb - CHUNK, bytes.fromhex("deadbeefcafef00d") * (CHUNK // 8))])
    write("almost.bin", mb, [(CHUNK - 1, b"\x01"), (mb - CHUNK, b"\x01")])

    with open(AVI, "rb") as f:
        head = f.read(CHUNK)
        f.seek(-CHUNK, os.SEEK_END)
        tail = f.read()
    write("large.bin", 5_000_000_000, [(0, head), (5_000_000_000 - CHUNK, tail)])


if __name__ == "__main__":
    main()
