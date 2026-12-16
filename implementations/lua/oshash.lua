#!/usr/bin/env lua
-- OpenSubtitles Hash (OSHash) v2.0.0 - Lua implementation.
-- Works on both big and little endian architectures.

local CHUNK_SIZE = 65536

local function fail(message)
    io.stderr:write(message .. "\n")
    os.exit(1)
end

local function compute_hash(fileName)
    local fil = io.open(fileName, "rb")
    if not fil then
        fail("Error opening file: " .. fileName)
    end

    local lo, hi = 0, 0

    local size = fil:seek("end")
    if size < CHUNK_SIZE * 2 then
        fail("File too small: minimum is 131072 bytes")
    end

    -- Add the 64KB chunk at offset (8192 x 8 bytes)
    local function add_chunk(offset)
        fil:seek("set", offset)
        local chunk = fil:read(CHUNK_SIZE)
        if not chunk or #chunk ~= CHUNK_SIZE then
            fail("Short read: could not read a full 64 KB chunk")
        end
        -- One 8-byte pattern repeated: all zeros, all FF, or another fill
        if chunk:sub(9) == chunk:sub(1, -9) then
            fail("Placeholder file: first or last 64 KB is one repeated pattern")
        end
        for i = 1, CHUNK_SIZE, 8 do
            local a, b, c, d, e, f, g, h = chunk:byte(i, i + 7)
            lo = lo + a + b * 256 + c * 65536 + d * 16777216
            hi = hi + e + f * 256 + g * 65536 + h * 16777216
            if lo >= 4294967296 then
                lo = lo - 4294967296
                hi = hi + 1
            end
            hi = hi % 4294967296
        end
    end

    add_chunk(0)
    add_chunk(size - CHUNK_SIZE)

    -- Both chunks summed to zero: the file has a size but no contents
    if lo == 0 and hi == 0 then
        fail("Placeholder file: has a size but no contents")
    end

    -- Add file size. Split into 32-bit halves and carry in O(1): a subtraction
    -- loop here would run size/2^32 times (billions for a multi-EB file), and
    -- lo + size could also overflow Lua's 64-bit integer.
    hi = hi + (size // 4294967296)
    lo = lo + (size % 4294967296)
    hi = (hi + (lo // 4294967296)) % 4294967296
    lo = lo % 4294967296

    fil:close()
    return string.format("%08x%08x", hi, lo), size
end

if not arg[1] then
    io.stderr:write("Usage: lua oshash.lua <file>\n")
    os.exit(1)
end

local hash = compute_hash(arg[1])
print(hash)
