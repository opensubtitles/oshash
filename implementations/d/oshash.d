// OpenSubtitles Hash (OSHash) v2.0.0 - D implementation.
// Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)
import std.stdio;
import std.format;
import std.conv;

enum CHUNK_SIZE = 65536;

// Sum the 64KB chunk at offset as little-endian ulong words.
ulong sumChunk(ref File f, ulong offset) {
    ubyte[CHUNK_SIZE] buf;
    f.seek(cast(long) offset, SEEK_SET);
    if (f.rawRead(buf[]).length != CHUNK_SIZE)
        throw new Exception("Short read: could not read a full 64 KB chunk");
    if (buf[8 .. $] == buf[0 .. $ - 8])
        throw new Exception("Placeholder file: first or last 64 KB is one repeated pattern");

    ulong sum = 0;
    foreach (val; cast(ulong[])(buf[]))
        sum += val;
    return sum;
}

string computeHash(string filepath) {
    auto f = File(filepath, "rb");
    f.seek(0, SEEK_END);
    ulong fsize = f.tell();
    if (fsize < CHUNK_SIZE * 2)
        throw new Exception("File too small: minimum is 131072 bytes");

    ulong hash = fsize + sumChunk(f, 0) + sumChunk(f, fsize - CHUNK_SIZE);

    // Both chunks summed to zero: the file has a size but no contents
    if (hash == fsize)
        throw new Exception("Placeholder file: has a size but no contents");

    return format("%016x", hash);
}

void main(string[] args) {
    if (args.length < 2) {
        stderr.writeln("Usage: oshash <file>");
        return;
    }
    writeln(computeHash(args[1]));
}
