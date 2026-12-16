#!/usr/bin/env php
<?php
/**
 * OpenSubtitles Hash (OSHash) v2.0.0 - PHP implementation.
 * Uses 16-bit chunk arithmetic to avoid 64-bit overflow issues.
 */

function computeHash(string $file): string {
    $handle = fopen($file, "rb");
    if (!$handle) throw new Exception("Cannot open file: $file");

    $fsize = filesize($file);
    if ($fsize < 65536 * 2) throw new Exception("File too small: minimum is 131072 bytes");

    $size = [
        3 => ($fsize >> 48) & 0xFFFF,
        2 => ($fsize >> 32) & 0xFFFF,
        1 => ($fsize >> 16) & 0xFFFF,
        0 => $fsize & 0xFFFF
    ];
    $hash = $size;

    $hash = addChunk($hash, $handle, 0);
    $hash = addChunk($hash, $handle, $fsize - 65536);

    fclose($handle);

    // Both chunks summed to zero: the file has a size but no contents
    if ($hash == $size) throw new Exception("Placeholder file: has a size but no contents");

    return UINT64FormatHex($hash);
}

function addChunk(array $hash, $handle, int $offset): array {
    fseek($handle, $offset, SEEK_SET);
    $chunk = stream_get_contents($handle, 65536);
    if ($chunk === false || strlen($chunk) !== 65536) {
        throw new Exception("Short read: could not read a full 64 KB chunk");
    }
    // One 8-byte pattern repeated: all zeros, all FF, or another fill
    if (substr($chunk, 8) === substr($chunk, 0, -8)) {
        throw new Exception("Placeholder file: first or last 64 KB is one repeated pattern");
    }
    for ($i = 0; $i < 65536; $i += 8) {
        $u = unpack("va/vb/vc/vd", $chunk, $i);
        $hash = addUINT64($hash, [0 => $u["a"], 1 => $u["b"], 2 => $u["c"], 3 => $u["d"]]);
    }
    return $hash;
}

function addUINT64(array $a, array $b): array {
    $o = [0 => 0, 1 => 0, 2 => 0, 3 => 0];
    $carry = 0;
    for ($i = 0; $i < 4; $i++) {
        $sum = $a[$i] + $b[$i] + $carry;
        if ($sum > 0xFFFF) {
            $o[$i] = $sum & 0xFFFF;
            $carry = 1;
        } else {
            $o[$i] = $sum;
            $carry = 0;
        }
    }
    return $o;
}

function UINT64FormatHex(array $n): string {
    return sprintf("%04x%04x%04x%04x", $n[3], $n[2], $n[1], $n[0]);
}

if ($argc < 2) {
    fwrite(STDERR, "Usage: php oshash.php <file>\n");
    exit(1);
}

echo computeHash($argv[1]) . "\n";
