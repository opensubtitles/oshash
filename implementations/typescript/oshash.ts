#!/usr/bin/env node
/**
 * OpenSubtitles Hash (OSHash) v2.0.0 - TypeScript implementation.
 * Requires Node.js with BigInt support (v10.3+).
 */
import * as fs from 'fs';

const CHUNK_SIZE = 65536;

/** Sum the 64KB chunk at offset as little-endian uint64 words. */
function sumChunk(fd: number, offset: number): bigint {
    const buf = Buffer.alloc(CHUNK_SIZE);
    let got = 0;
    while (got < CHUNK_SIZE) {
        const n = fs.readSync(fd, buf, got, CHUNK_SIZE - got, offset + got);
        if (n === 0) throw new Error('Short read: could not read a full 64 KB chunk');
        got += n;
    }

    // One 8-byte pattern repeated: all zeros, all FF, or another fill
    if (buf.subarray(8).equals(buf.subarray(0, CHUNK_SIZE - 8))) {
        throw new Error('Placeholder file: first or last 64 KB is one repeated pattern');
    }

    let sum = 0n;
    for (let i = 0; i < CHUNK_SIZE; i += 8) {
        sum += buf.readBigUInt64LE(i);
    }
    return sum;
}

function computeHash(filepath: string): string {
    const fd = fs.openSync(filepath, 'r');
    const { size: filesize } = fs.fstatSync(fd);

    if (filesize < CHUNK_SIZE * 2) {
        fs.closeSync(fd);
        throw new Error('File too small: minimum is 131072 bytes');
    }

    // Use BigInt for 64-bit arithmetic
    const sum = sumChunk(fd, 0) + sumChunk(fd, filesize - CHUNK_SIZE);
    const hash = (BigInt(filesize) + sum) & 0xFFFFFFFFFFFFFFFFn;

    fs.closeSync(fd);

    // Both chunks summed to zero: the file has a size but no contents
    if (hash === BigInt(filesize)) {
        throw new Error('Placeholder file: has a size but no contents');
    }

    return hash.toString(16).padStart(16, '0');
}

const filepath = process.argv[2];
if (!filepath) {
    console.error(`Usage: ${process.argv[1]} <file>`);
    process.exit(1);
}

console.log(computeHash(filepath));
