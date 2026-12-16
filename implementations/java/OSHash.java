import java.io.*;
import java.nio.*;
import java.nio.channels.FileChannel;
import java.nio.channels.FileChannel.MapMode;

/**
 * OpenSubtitles Hash (OSHash) v2.0.0 - Java implementation.
 */
public class OSHash {

    private static final int HASH_CHUNK_SIZE = 64 * 1024;

    public static String computeHash(File file) throws IOException {
        long size = file.length();
        if (size < 2 * HASH_CHUNK_SIZE) {
            throw new IOException("File too small: minimum is 131072 bytes");
        }

        try (FileInputStream fis = new FileInputStream(file)) {
            FileChannel fileChannel = fis.getChannel();

            long head = computeHashForChunk(
                fileChannel.map(MapMode.READ_ONLY, 0, HASH_CHUNK_SIZE));
            long tail = computeHashForChunk(
                fileChannel.map(MapMode.READ_ONLY, size - HASH_CHUNK_SIZE, HASH_CHUNK_SIZE));

            // Both chunks summed to zero: the file has a size but no contents
            if (head + tail == 0) {
                throw new IOException("Placeholder file: has a size but no contents");
            }
            return String.format("%016x", size + head + tail);
        }
    }

    private static long computeHashForChunk(ByteBuffer buffer) throws IOException {
        LongBuffer longBuffer = buffer.order(ByteOrder.LITTLE_ENDIAN).asLongBuffer();
        long hash = 0;
        long first = longBuffer.get(0);
        boolean constant = true;
        while (longBuffer.hasRemaining()) {
            long word = longBuffer.get();
            constant &= word == first;
            hash += word;
        }
        if (constant) {
            throw new IOException("Placeholder file: first or last 64 KB is one repeated pattern");
        }
        return hash;
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 1) {
            System.err.println("Usage: java OSHash <file>");
            System.exit(1);
        }
        System.out.println(computeHash(new File(args[0])));
    }
}
