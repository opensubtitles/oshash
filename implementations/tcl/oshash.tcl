#!/usr/bin/env tclsh
# OpenSubtitles Hash (OSHash) v2.0.0 - Tcl implementation.
# hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB),
# wrapping at 64 bits. Tcl integers are arbitrary precision, so each step is
# masked back to 64 bits with $mask.

set mask 0xFFFFFFFFFFFFFFFF

proc oshash {path} {
    global mask
    set size [file size $path]
    if {$size < 131072} {
        error "File too small: minimum is 131072 bytes"
    }

    set fd [open $path rb]
    set first [read $fd 65536]
    seek $fd [expr {$size - 65536}]
    set last [read $fd 65536]
    close $fd

    set hash [expr {$size & $mask}]
    foreach chunk [list $first $last] {
        if {[string length $chunk] != 65536} {
            error "Short read: could not read a full 64 KB chunk"
        }
        # One 8-byte pattern repeated: all zeros, all FF, or another fill
        if {[string range $chunk 8 end] eq [string range $chunk 0 end-8]} {
            error "Placeholder file: first or last 64 KB is one repeated pattern"
        }
        # w = 64-bit little-endian; masking makes signed/unsigned equivalent.
        binary scan $chunk w* words
        foreach w $words {
            set hash [expr {($hash + $w) & $mask}]
        }
    }

    # Both chunks summed to zero: the file has a size but no contents
    if {$hash == $size} {
        error "Placeholder file: has a size but no contents"
    }

    # Format as 16 lowercase hex digits via two 32-bit halves (portable across
    # Tcl versions for values above the signed 64-bit range).
    set hi [expr {($hash >> 32) & 0xFFFFFFFF}]
    set lo [expr {$hash & 0xFFFFFFFF}]
    return [format %08x%08x $hi $lo]
}

if {$argc < 1} {
    puts stderr "Usage: oshash.tcl <file>"
    exit 1
}
puts [oshash [lindex $argv 0]]
