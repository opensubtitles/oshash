// OpenSubtitles Hash (OSHash) v2.0.0 - Scala implementation.
import java.io.{FileInputStream, File, IOException}
import java.nio.{LongBuffer, ByteOrder, ByteBuffer}
import java.nio.channels.FileChannel.MapMode

object OSHash {
    private val hashChunkSize = 64L * 1024L

    def computeHash(file: File): String = {
        val fileSize = file.length
        if (fileSize < 2 * hashChunkSize) {
            throw new IOException("File too small: minimum is 131072 bytes")
        }
        val fileChannel = new FileInputStream(file).getChannel

        try {
            val head = computeHashForChunk(
                fileChannel.map(MapMode.READ_ONLY, 0, hashChunkSize))
            val tail = computeHashForChunk(
                fileChannel.map(MapMode.READ_ONLY, fileSize - hashChunkSize, hashChunkSize))
            // Both chunks summed to zero: the file has a size but no contents
            if (head + tail == 0L) {
                throw new IOException("Placeholder file: has a size but no contents")
            }
            "%016x".format(fileSize + head + tail)
        } finally {
            fileChannel.close()
        }
    }

    private def computeHashForChunk(buffer: ByteBuffer): Long = {
        val longBuffer = buffer.order(ByteOrder.LITTLE_ENDIAN).asLongBuffer()
        var hash = 0L
        val first = longBuffer.get(0)
        var constant = true
        while (longBuffer.hasRemaining) {
            val word = longBuffer.get
            if (word != first) constant = false
            hash += word
        }
        if (constant) {
            throw new IOException("Placeholder file: first or last 64 KB is one repeated pattern")
        }
        hash
    }

    def main(args: Array[String]): Unit = {
        if (args.length < 1) {
            System.err.println("Usage: scala OSHash <file>")
            sys.exit(1)
        }
        println(computeHash(new File(args(0))))
    }
}
