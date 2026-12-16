// OpenSubtitles Hash (OSHash) v2.0.0 - Swift implementation.
// Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)
import Foundation

let chunkSize = 65536

func fail(_ message: String) -> Never {
    fputs(message + "\n", stderr)
    exit(1)
}

// Sum a 64KB chunk as little-endian UInt64 words (wrapping)
func sumChunk(_ data: Data) -> UInt64 {
    if data.count != chunkSize {
        fail("Short read: could not read a full 64 KB chunk")
    }
    return data.withUnsafeBytes { raw -> UInt64 in
        let words = raw.bindMemory(to: UInt64.self)
        // One 8-byte pattern repeated: all zeros, all FF, or another fill
        if words.allSatisfy({ $0 == words[0] }) {
            fail("Placeholder file: first or last 64 KB is one repeated pattern")
        }
        return words.reduce(0) { $0 &+ UInt64(littleEndian: $1) }
    }
}

func computeHash(_ path: String) -> String {
    let url = URL(fileURLWithPath: path)
    let fileHandle = try! FileHandle(forReadingFrom: url)
    defer { fileHandle.closeFile() }

    fileHandle.seekToEndOfFile()
    let fileSize = fileHandle.offsetInFile
    fileHandle.seek(toFileOffset: 0)

    if fileSize < UInt64(chunkSize * 2) {
        fail("File too small: minimum is 131072 bytes")
    }

    var hash: UInt64 = fileSize
    hash &+= sumChunk(fileHandle.readData(ofLength: chunkSize))
    fileHandle.seek(toFileOffset: fileSize - UInt64(chunkSize))
    hash &+= sumChunk(fileHandle.readData(ofLength: chunkSize))

    // Both chunks summed to zero: the file has a size but no contents
    if hash == fileSize {
        fail("Placeholder file: has a size but no contents")
    }

    return String(format: "%016lx", hash)
}

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: oshash <file>\n", stderr)
    exit(1)
}
print(computeHash(CommandLine.arguments[1]))
