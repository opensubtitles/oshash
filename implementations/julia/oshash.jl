#!/usr/bin/env julia
# OpenSubtitles Hash (OSHash) v2.0.0 - Julia implementation.
# Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)

const CHUNK_SIZE = 65536

# Sum a 64KB chunk, refusing one that is a single 8-byte pattern repeated
function sum_chunk(words::Vector{UInt64})::UInt64
    all(==(words[1]), words) &&
        error("Placeholder file: first or last 64 KB is one repeated pattern")
    return sum(ltoh, words)  # little-to-host byte order; UInt64 wraps
end

function compute_hash(filepath::String)::String
    fsize = filesize(filepath)
    fsize < 2 * CHUNK_SIZE && error("File too small: minimum is 131072 bytes")
    hash = UInt64(fsize)

    open(filepath, "r") do f
        # read! throws on a short read
        buf = Vector{UInt64}(undef, CHUNK_SIZE ÷ 8)
        read!(f, buf)
        hash += sum_chunk(buf)

        seek(f, fsize - CHUNK_SIZE)
        read!(f, buf)
        hash += sum_chunk(buf)
    end

    # Both chunks summed to zero: the file has a size but no contents
    hash == UInt64(fsize) && error("Placeholder file: has a size but no contents")

    return string(hash, base=16, pad=16)
end

if length(ARGS) < 1
    println(stderr, "Usage: julia oshash.jl <file>")
    exit(1)
end
println(compute_hash(ARGS[1]))
