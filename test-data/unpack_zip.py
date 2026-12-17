#!/usr/bin/env python3
"""Unpack the single file in a ZIP, leaving long runs of zeros as holes.

Usage: unpack_zip.py ARCHIVE OUTPUT

The test files are gigabytes of zeros, so this takes almost no disk space.
"""
import sys
import zipfile

BLOCK = 1 << 20

with zipfile.ZipFile(sys.argv[1]) as archive:
    (member,) = archive.infolist()
    with archive.open(member) as src, open(sys.argv[2], "wb") as dst:
        while block := src.read(BLOCK):
            if block.count(0) == len(block):
                dst.seek(len(block), 1)
            else:
                dst.write(block)
        dst.truncate(member.file_size)
