// OpenSubtitles Hash (OSHash) v2.0.0 - Odin implementation.
// hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
// u64 arithmetic wraps modulo 2^64; os.read_at reads at an absolute offset so
// the last 64 KB of a multi-GB file is read without streaming it.
package main

import "core:os"
import "core:fmt"

CHUNK :: 65536

sum_le :: proc(b: []u8) -> u64 {
	s: u64 = 0
	i := 0
	for i + 8 <= len(b) {
		w: u64 = 0
		for j := 0; j < 8; j += 1 {
			w |= u64(b[i + j]) << uint(8 * j)
		}
		s += w
		i += 8
	}
	return s
}

fail :: proc(message: string) {
	fmt.eprintln(message)
	os.exit(1)
}

// Refuse an incomplete chunk, or one that is a single 8-byte pattern repeated.
check_chunk :: proc(b: []u8, n: int) {
	if n != CHUNK {
		fail("Short read: could not read a full 64 KB chunk")
	}
	for i := 8; i < CHUNK; i += 1 {
		if b[i] != b[i - 8] {
			return
		}
	}
	fail("Placeholder file: first or last 64 KB is one repeated pattern")
}

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("Usage: oshash <file>")
		os.exit(1)
	}
	fd, oerr := os.open(os.args[1])
	if oerr != os.ERROR_NONE {
		os.exit(1)
	}
	defer os.close(fd)

	size, _ := os.file_size(fd)
	if size < CHUNK * 2 {
		fail("File too small: minimum is 131072 bytes")
	}

	first := make([]u8, CHUNK)
	n1, _ := os.read_at(fd, first, 0)

	check_chunk(first, n1)

	last := make([]u8, CHUNK)
	n2, _ := os.read_at(fd, last, size - CHUNK)
	check_chunk(last, n2)

	hash := u64(size) + sum_le(first) + sum_le(last)

	// Both chunks summed to zero: the file has a size but no contents
	if hash == u64(size) {
		fail("Placeholder file: has a size but no contents")
	}

	fmt.printf("%016x\n", hash)
}
