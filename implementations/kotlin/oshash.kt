// OpenSubtitles Hash (OSHash) v2.0.0 - Kotlin implementation.
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel

const val HASH_CHUNK_SIZE = 64 * 1024

fun computeHash(file: File): String {
    val size = file.length()
    if (size < 2 * HASH_CHUNK_SIZE) {
        throw IOException("File too small: minimum is 131072 bytes")
    }

    FileInputStream(file).channel.use { fileChannel ->
        val head = computeChunkHash(
            fileChannel.map(FileChannel.MapMode.READ_ONLY, 0, HASH_CHUNK_SIZE.toLong()))
        val tail = computeChunkHash(
            fileChannel.map(FileChannel.MapMode.READ_ONLY, size - HASH_CHUNK_SIZE, HASH_CHUNK_SIZE.toLong()))
        // Both chunks summed to zero: the file has a size but no contents
        if (head + tail == 0L) {
            throw IOException("Placeholder file: has a size but no contents")
        }
        return String.format("%016x", size + head + tail)
    }
}

fun computeChunkHash(buffer: ByteBuffer): Long {
    val longBuffer = buffer.order(ByteOrder.LITTLE_ENDIAN).asLongBuffer()
    var hash = 0L
    val first = longBuffer.get(0)
    var constant = true
    while (longBuffer.hasRemaining()) {
        val word = longBuffer.get()
        if (word != first) constant = false
        hash += word
    }
    if (constant) {
        throw IOException("Placeholder file: first or last 64 KB is one repeated pattern")
    }
    return hash
}

fun main(args: Array<String>) {
    if (args.isEmpty()) {
        System.err.println("Usage: kotlin OshashKt <file>")
        System.exit(1)
    }
    println(computeHash(File(args[0])))
}
