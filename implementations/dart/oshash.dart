// OpenSubtitles Hash (OSHash) v2.0.0 - Dart implementation.
import 'dart:io';
import 'dart:typed_data';

const chunkSize = 65536;

/// Sums the 64KB chunk at [offset] as little-endian int64 words (wrapping).
int sumChunk(RandomAccessFile raf, int offset) {
  raf.setPositionSync(offset);
  final bytes = Uint8List.fromList(raf.readSync(chunkSize));
  if (bytes.length != chunkSize) {
    throw Exception('Short read: could not read a full 64 KB chunk');
  }

  final data = ByteData.sublistView(bytes);
  // Read as signed int64 LE (Dart int is signed 64-bit)
  final first = data.getInt64(0, Endian.little);
  var constant = true;
  var sum = 0;
  for (var i = 0; i < chunkSize; i += 8) {
    final word = data.getInt64(i, Endian.little);
    if (word != first) constant = false;
    sum += word;
  }
  if (constant) {
    throw Exception('Placeholder file: first or last 64 KB is one repeated pattern');
  }
  return sum;
}

String computeHash(String filepath) {
  final file = File(filepath);
  final raf = file.openSync(mode: FileMode.read);
  final filesize = file.lengthSync();

  if (filesize < chunkSize * 2) {
    raf.closeSync();
    throw Exception('File too small: minimum is 131072 bytes');
  }

  // Dart int arithmetic wraps at 64 bits
  final hash =
      filesize + sumChunk(raf, 0) + sumChunk(raf, filesize - chunkSize);

  raf.closeSync();

  // Both chunks summed to zero: the file has a size but no contents
  if (hash == filesize) {
    throw Exception('Placeholder file: has a size but no contents');
  }

  // Convert to unsigned hex representation
  // Dart int wraps at 64 bits, so just mask and format
  int unsigned = hash;
  if (unsigned < 0) {
    // Convert negative signed to unsigned equivalent via BigInt
    BigInt big = BigInt.from(hash).toUnsigned(64);
    return big.toRadixString(16).padLeft(16, '0');
  }
  return unsigned.toRadixString(16).padLeft(16, '0');
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart oshash.dart <file>');
    exit(1);
  }
  print(computeHash(args[0]));
}
