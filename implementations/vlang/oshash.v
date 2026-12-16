// OpenSubtitles Hash (OSHash) v2.0.0 - V implementation.
// Algorithm: file_size + sum_uint64_le(first_64KB) + sum_uint64_le(last_64KB)
import os

const chunk_size = 65536

// Sum the 64KB chunk at offset as little-endian u64 words
fn sum_chunk(mut f os.File, offset i64) !u64 {
	mut buf := []u8{len: chunk_size}
	f.seek(offset, .start)!
	if f.read(mut buf)! != chunk_size {
		return error('Short read: could not read a full 64 KB chunk')
	}
	// One 8-byte pattern repeated: all zeros, all FF, or another fill
	if buf[8..] == buf[..chunk_size - 8] {
		return error('Placeholder file: first or last 64 KB is one repeated pattern')
	}
	mut sum := u64(0)
	for i := 0; i < chunk_size; i += 8 {
		mut val := u64(0)
		for j in 0 .. 8 {
			val |= u64(buf[i + j]) << (8 * j)
		}
		sum += val
	}
	return sum
}

fn compute_hash(filepath string) !string {
	mut f := os.open(filepath)!
	fsize := os.file_size(filepath)
	if fsize < chunk_size * 2 {
		return error('File too small: minimum is 131072 bytes')
	}
	mut hash := u64(fsize)
	hash += sum_chunk(mut f, 0)!
	hash += sum_chunk(mut f, i64(fsize) - chunk_size)!

	f.close()

	// Both chunks summed to zero: the file has a size but no contents
	if hash == u64(fsize) {
		return error('Placeholder file: has a size but no contents')
	}

	return '${hash:016x}'
}

fn main() {
	if os.args.len < 2 {
		eprintln('Usage: oshash <file>')
		exit(1)
	}
	result := compute_hash(os.args[1]) or {
		eprintln('Error: ${err}')
		exit(1)
	}
	println(result)
}
