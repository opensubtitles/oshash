#!/usr/bin/env node
// Tests public/oshash.js (the hasher the website runs) on the vectors that
// test_all.sh uses. Run test-data/generate_guard_vectors.py first.
'use strict';
const fs = require('fs');
const path = require('path');
const { hashBlob, OSHashError } = require('../public/oshash.js');

const root = path.join(__dirname, '..');

// The part of the Blob interface that hashBlob uses, read from a file. Node's own
// fs.openAsBlob cannot stand in: it truncates sizes past 4 GB to 32 bits.
function fileBlob(file, start = 0, end = fs.statSync(file).size) {
    return {
        size: end - start,
        slice: (a, b) => fileBlob(file, start + a, Math.min(start + b, end)),
        async arrayBuffer() {
            const buffer = Buffer.alloc(end - start);
            const fd = fs.openSync(file, 'r');
            try { fs.readSync(fd, buffer, 0, buffer.length, start); } finally { fs.closeSync(fd); }
            return buffer.buffer.slice(buffer.byteOffset, buffer.byteOffset + buffer.length);
        },
    };
}
const guards = path.join(root, 'test-data', 'guards');
const must = [
    ['public/downloads/breakdance.avi', '8e245d9679d31e12'],
    ['test-data/zerohash.bin', '00005f1fe0a14000'],
    ['test-data/testfile.bin', 'e7e2e71e035b137f'],
    ['test-data/guards/almost.bin', '0100000000100001'],
];
const refuse = [
    ['small.bin', /too small/i],
    ['placeholder.bin', /placeholder/i],
    ['placeholder-5gb.bin', /placeholder/i],
    ['head-ff.bin', /placeholder/i],
    ['head-zero.bin', /placeholder/i],
    ['tail-zero.bin', /placeholder/i],
    ['tail-pattern.bin', /placeholder/i],
];

async function main() {
    let failed = 0;
    const report = (ok, line) => {
        console.log(`${ok ? 'ok  ' : 'FAIL'} ${line}`);
        if (!ok) failed++;
    };
    for (const [file, expected] of must) {
        const blob = fileBlob(path.join(root, file));
        let got;
        try { got = await hashBlob(blob); } catch (e) { got = e.message; }
        report(got === expected, `${file}: ${got}`);
    }
    for (const [file, pattern] of refuse) {
        const blob = fileBlob(path.join(guards, file));
        let got;
        try { got = `hashed: ${await hashBlob(blob)}`; } catch (e) {
            got = e instanceof OSHashError && pattern.test(e.message) ? 'refused' : `wrong error: ${e.message}`;
        }
        report(got === 'refused', `${file}: ${got}`);
    }
    // A size past 2^32: large.bin as a sparse temporary file.
    const avi = fs.readFileSync(path.join(root, 'public/downloads/breakdance.avi'));
    const dir = fs.mkdtempSync(path.join(require('os').tmpdir(), 'oshash-'));
    const large = path.join(dir, 'large.bin');
    try {
        const fd = fs.openSync(large, 'w');
        fs.writeSync(fd, avi, 0, 65536, 0);
        fs.writeSync(fd, avi, avi.length - 65536, 65536, 5e9 - 65536);
        fs.closeSync(fd);
        const got = await hashBlob(fileBlob(large));
        report(got === '8e245d97a3141356', `large.bin (5,000,000,000 bytes): ${got}`);
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }

    if (failed) {
        console.error(`${failed} failed`);
        process.exit(1);
    }
}

main();
