#!/bin/bash
# OpenSubtitles Hash (OSHash) v2.0.0 - Bash implementation.
# Note: This is slow due to shell arithmetic limitations but works correctly.

correct_64bit() {
    local pow32=$(( 1 << 32 ))
    # Carry the overflow out of g_lo in O(1) (a loop here is O(value/2^32),
    # which crawls when the file size alone is many TB).
    g_hi=$(( (g_hi + g_lo / pow32) % pow32 ))
    g_lo=$(( g_lo % pow32 ))
}

hash_part() {
    local file="$1"
    local curr=0
    local dsize=$((8192*8))
    local bytes_at_once=2048
    local groups=$(( (bytes_at_once / 8) - 1 ))
    local k=0
    local offset=0
    declare -a num=()

    while [ "$curr" -lt "$dsize" ]; do
        num=( $(od -t u1 -An -N "$bytes_at_once" -w$bytes_at_once -j "$curr" "$file") )
        for k in $(seq 0 $groups); do
            offset=$(( k * 8 ))
            g_lo=$(( g_lo + \
                num[$(( offset + 0 ))] + \
                (num[$(( offset + 1 ))] << 8) + \
                (num[$(( offset + 2 ))] << 16) + \
                (num[$(( offset + 3 ))] << 24) ))
            g_hi=$(( g_hi + \
                num[$(( offset + 4 ))] + \
                (num[$(( offset + 5 ))] << 8) + \
                (num[$(( offset + 6 ))] << 16) + \
                (num[$(( offset + 7 ))] << 24) ))
            correct_64bit
        done
        curr=$(( curr + bytes_at_once ))
    done
}

# Refuse a chunk that is not 64 KB, or is one 8-byte pattern repeated.
check_part() {
    if [ "$(stat -c%s "$1")" -ne 65536 ]; then
        echo "Short read: could not read a full 64 KB chunk" >&2
        return 1
    fi
    if cmp -s -i 0:8 -n 65528 "$1" "$1"; then
        echo "Placeholder file: first or last 64 KB is one repeated pattern" >&2
        return 1
    fi
}

hash_file() {
    g_lo=0
    g_hi=0

    local file="$1"
    local size
    size=$(stat -L -c%s "$file") || return 1
    if [ "$size" -lt 131072 ]; then
        echo "File too small: minimum is 131072 bytes" >&2
        return 1
    fi
    local offset=$(( size - 65536 ))

    local part1=$(mktemp)
    local part2=$(mktemp)

    dd if="$file" bs=65536 count=1 of="$part1" 2>/dev/null
    dd if="$file" bs=1 skip="$offset" count=65536 of="$part2" 2>/dev/null

    if ! check_part "$part1" || ! check_part "$part2"; then
        rm -f "$part1" "$part2"
        return 1
    fi

    hash_part "$part1"
    hash_part "$part2"

    rm -f "$part1" "$part2"

    # Both chunks summed to zero: the file has a size but no contents
    if [ "$g_lo" -eq 0 ] && [ "$g_hi" -eq 0 ]; then
        echo "Placeholder file: has a size but no contents" >&2
        return 1
    fi

    g_lo=$(( g_lo + size ))
    correct_64bit

    printf "%08x%08x\n" $g_hi $g_lo
}

if [ -z "$1" ]; then
    echo "Usage: $0 <file>" >&2
    exit 1
fi

hash_file "$1"
