#!/usr/bin/env groovy
// OpenSubtitles Hash (OSHash) v2.0.0 - Groovy implementation.
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import java.nio.channels.FileChannel.MapMode

HASH_CHUNK_SIZE = 64 * 1024

def computeHashForChunk(buffer) {
    def longBuffer = buffer.order(ByteOrder.LITTLE_ENDIAN).asLongBuffer()
    long hash = 0
    long first = longBuffer.get(0)
    boolean constant = true
    while (longBuffer.hasRemaining()) {
        long word = longBuffer.get()
        if (word != first) constant = false
        hash += word
    }
    if (constant) {
        throw new IOException('Placeholder file: first or last 64 KB is one repeated pattern')
    }
    return hash
}

def computeHash(file) {
    def size = file.length()
    if (size < 2 * HASH_CHUNK_SIZE) {
        throw new IOException('File too small: minimum is 131072 bytes')
    }
    def fileChannel = new FileInputStream(file).getChannel()

    try {
        def head = computeHashForChunk(
            fileChannel.map(MapMode.READ_ONLY, 0, HASH_CHUNK_SIZE))
        def tail = computeHashForChunk(
            fileChannel.map(MapMode.READ_ONLY, size - HASH_CHUNK_SIZE, HASH_CHUNK_SIZE))
        // Both chunks summed to zero: the file has a size but no contents
        if (head + tail == 0) {
            throw new IOException('Placeholder file: has a size but no contents')
        }
        return String.format("%016x", size + head + tail)
    } finally {
        fileChannel.close()
    }
}

if (args.length < 1) {
    System.err.println("Usage: groovy oshash.groovy <file>")
    System.exit(1)
}

println(computeHash(new File(args[0])))
