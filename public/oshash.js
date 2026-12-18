// OpenSubtitles Hash (OSHash) v2.0.0 — for browsers (File and Blob) and Node.js.
// Same algorithm and safety guards as the 55 implementations in this repository:
// hash = file_size + sum_uint64_le(first 64 KB) + sum_uint64_le(last 64 KB) mod 2^64
(function (root) {
    'use strict';

    const CHUNK = 65536;
    const MASK = (1n << 64n) - 1n;

    class OSHashError extends Error {}

    // Sum of the chunk as little-endian uint64 values, kept as two exact 32-bit
    // halves: 8192 values of up to 2^32 stay well below 2^53, so plain numbers
    // are exact and much faster than one BigInt per value.
    function chunkSum(bytes) {
        const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        let lo = 0;
        let hi = 0;
        for (let i = 0; i < CHUNK; i += 8) {
            lo += view.getUint32(i, true);
            hi += view.getUint32(i + 4, true);
        }
        return BigInt(lo) + (BigInt(hi) << 32n);
    }

    // True if the chunk is one 8-byte pattern repeated: chunk[8:] == chunk[:-8].
    function isRepeated(bytes) {
        for (let i = 8; i < CHUNK; i++) {
            if (bytes[i] !== bytes[i - 8]) return false;
        }
        return true;
    }

    async function readChunk(blob, start) {
        const bytes = new Uint8Array(await blob.slice(start, start + CHUNK).arrayBuffer());
        if (bytes.length !== CHUNK) {
            throw new OSHashError('Short read: could not read a full 64 KB chunk');
        }
        return bytes;
    }

    // Resolves to the 16-character hex hash of a Blob (a File is one), or rejects
    // with an OSHashError for a file that must not be hashed.
    async function hashBlob(blob) {
        const size = blob.size;
        if (size < 2 * CHUNK) {
            throw new OSHashError('File too small: minimum is 131072 bytes');
        }
        const [head, tail] = await Promise.all([readChunk(blob, 0), readChunk(blob, size - CHUNK)]);
        if (isRepeated(head) || isRepeated(tail)) {
            throw new OSHashError('Placeholder file: first or last 64 KB is one repeated pattern');
        }
        const hash = (BigInt(size) + chunkSum(head) + chunkSum(tail)) & MASK;
        if (hash === BigInt(size)) {
            throw new OSHashError('Placeholder file: has a size but no contents');
        }
        return hash.toString(16).padStart(16, '0');
    }

    const api = { hashBlob, OSHashError, VERSION: '2.0.0' };
    if (typeof module === 'object' && module.exports) module.exports = api;
    else root.OSHash = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);
