#!/usr/bin/perl
# OpenSubtitles Hash (OSHash) v2.0.0 - Perl implementation.
use strict;
use warnings;

sub compute_hash {
    my $filename = shift or die "Need filename";
    open my $handle, "<:raw", $filename or die "Cannot open $filename: $!";
    my $fsize = -s $filename;

    die "File too small: minimum is 131072 bytes\n" if $fsize < 2 * 65536;

    my $size = [$fsize & 0xFFFF, ($fsize >> 16) & 0xFFFF,
                ($fsize >> 32) & 0xFFFF, ($fsize >> 48) & 0xFFFF];
    my $hash = $size;

    $hash = add_chunk($hash, $handle, 0);
    $hash = add_chunk($hash, $handle, $fsize - 65536);

    close $handle or die $!;

    # Both chunks summed to zero: the file has a size but no contents
    die "Placeholder file: has a size but no contents\n" if "@$hash" eq "@$size";

    return uint64_format_hex($hash);
}

sub add_chunk {
    my ($hash, $handle, $offset) = @_;
    seek($handle, $offset, 0) or die $!;
    my $got = read($handle, my $chunk, 65536);
    die "Short read: could not read a full 64 KB chunk\n" unless defined $got && $got == 65536;

    # One 8-byte pattern repeated: all zeros, all FF, or another fill
    die "Placeholder file: first or last 64 KB is one repeated pattern\n"
        if substr($chunk, 8) eq substr($chunk, 0, -8);

    $hash = add_uint64($hash, [unpack("vvvv", substr($chunk, $_ * 8, 8))]) for (0..8191);
    return $hash;
}

sub add_uint64 {
    my $o = [0, 0, 0, 0];
    my $carry = 0;
    for my $i (0..3) {
        my $sum = $_[0]->[$i] + $_[1]->[$i] + $carry;
        if ($sum > 0xffff) {
            $o->[$i] += $sum & 0xffff;
            $carry = 1;
        } else {
            $o->[$i] += $sum;
            $carry = 0;
        }
    }
    return $o;
}

sub uint64_format_hex {
    return sprintf("%04x%04x%04x%04x", $_[0]->[3], $_[0]->[2], $_[0]->[1], $_[0]->[0]);
}

die "Usage: $0 <file>\n" unless @ARGV;
print compute_hash($ARGV[0]), "\n";
