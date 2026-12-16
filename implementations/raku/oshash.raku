#!/usr/bin/env raku
# OpenSubtitles Hash (OSHash) v2.0.0 - Raku implementation.
# Algorithm: file_size + sum_uint64_le(first_64KB) + sum_uint64_le(last_64KB)

constant CHUNK_SIZE = 65536;
constant MASK = 0xFFFFFFFFFFFFFFFF;

# Sum a 64KB chunk as little-endian uint64 values
sub sum-chunk(Blob $chunk --> Int) {
    die 'Short read: could not read a full 64 KB chunk' if $chunk.elems != CHUNK_SIZE;

    my Int $first = $chunk.read-uint64(0, LittleEndian);
    my Bool $constant = True;
    my Int $sum = 0;
    for 0, 8 ...^ CHUNK_SIZE -> $i {
        my Int $word = $chunk.read-uint64($i, LittleEndian);
        $constant = False if $word != $first;
        $sum += $word;
    }
    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    die 'Placeholder file: first or last 64 KB is one repeated pattern' if $constant;
    $sum;
}

sub compute-hash(Str $filepath --> Str) {
    my $fh = $filepath.IO.open(:bin);
    my $fsize = $filepath.IO.s;

    die 'File too small: minimum is 131072 bytes' if $fsize < CHUNK_SIZE * 2;

    my Int $hash = $fsize + sum-chunk($fh.read(CHUNK_SIZE));
    $fh.seek($fsize - CHUNK_SIZE, SeekFromBeginning);
    $hash = ($hash + sum-chunk($fh.read(CHUNK_SIZE))) +& MASK;

    $fh.close;

    # Both chunks summed to zero: the file has a size but no contents
    die 'Placeholder file: has a size but no contents' if $hash == $fsize;

    sprintf('%016x', $hash);
}

sub MAIN(Str $file) {
    say compute-hash($file);
}
