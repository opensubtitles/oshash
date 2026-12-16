// OpenSubtitles Hash (OSHash) v2.0.0 - Vala implementation.

void fail(string message) {
    stderr.printf("%s\n", message);
    Process.exit(1);
}

// Sum the next 64KB as little-endian uint64 words. read_uint64 throws on a
// short read.
uint64 sum_chunk(DataInputStream dis) throws Error {
    dis.set_byte_order(DataStreamByteOrder.LITTLE_ENDIAN);
    uint64 sum = 0, first = 0;
    bool constant = true;
    for (int i = 0; i < 65536 / (int)sizeof(uint64); i++) {
        uint64 word = dis.read_uint64();
        if (i == 0) first = word;
        if (word != first) constant = false;
        sum += word;
    }
    if (constant) {
        fail("Placeholder file: first or last 64 KB is one repeated pattern");
    }
    return sum;
}

public uint64 compute_hash(File file) {
    try {
        uint64 h;

        var file_info = file.query_info("*", FileQueryInfoFlags.NONE);
        h = (uint64)file_info.get_size();

        if (file_info.get_size() < 131072) {
            fail("File too small: minimum is 131072 bytes");
        }

        h += sum_chunk(new DataInputStream(file.read()));

        var tail = file.read();
        tail.seek(file_info.get_size() - 65536, SeekType.SET);
        h += sum_chunk(new DataInputStream(tail));

        // Both chunks summed to zero: the file has a size but no contents
        if (h == (uint64)file_info.get_size()) {
            fail("Placeholder file: has a size but no contents");
        }

        return h;
    } catch (Error e) {
        error("%s", e.message);
    }
}

int main(string[] args) {
    if (args.length < 2) {
        stderr.printf("Usage: %s <file>\n", args[0]);
        return 1;
    }

    var file = File.new_for_path(args[1]);
    if (!file.query_exists()) {
        stderr.printf("File '%s' doesn't exist.\n", file.get_path());
        return 1;
    }
    stdout.printf("%016" + uint64.FORMAT_MODIFIER + "x\n", compute_hash(file));
    return 0;
}
