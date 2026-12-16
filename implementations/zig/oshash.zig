// OpenSubtitles Hash (OSHash) v2.0.0 - Zig implementation.
// Algorithm: file_size + sum_le_u64(first_64KB) + sum_le_u64(last_64KB)
const std = @import("std");

const CHUNK_SIZE: usize = 65536;

// Sum the 64KB chunk at offset as little-endian u64 words (wrapping).
fn sumChunk(file: std.fs.File, offset: u64) !u64 {
    var buf: [CHUNK_SIZE]u8 align(8) = undefined;
    try file.seekTo(offset);
    if (try file.readAll(&buf) != CHUNK_SIZE) return error.ShortRead;

    // One 8-byte pattern repeated: all zeros, all FF, or another fill
    if (std.mem.eql(u8, buf[8..], buf[0 .. CHUNK_SIZE - 8])) {
        return error.PlaceholderFileChunkIsOneRepeatedPattern;
    }

    var sum: u64 = 0;
    for (std.mem.bytesAsSlice(u64, buf[0..])) |val| {
        sum +%= std.mem.littleToNative(u64, val);
    }
    return sum;
}

fn computeHash(path: []const u8) !u64 {
    var file = try std.fs.cwd().openFile(path, .{});
    defer file.close();

    const stat = try file.stat();
    const fsize: u64 = stat.size;

    if (fsize < CHUNK_SIZE * 2) return error.FileTooSmall;

    const hash = fsize +% try sumChunk(file, 0) +% try sumChunk(file, fsize - CHUNK_SIZE);

    // Both chunks summed to zero: the file has a size but no contents
    if (hash == fsize) return error.PlaceholderFileHasNoContents;

    return hash;
}

pub fn main() !void {
    const allocator = std.heap.page_allocator;
    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    if (args.len < 2) {
        std.debug.print("Usage: oshash <file>\n", .{});
        std.process.exit(1);
    }

    const hash = try computeHash(args[1]);
    const stdout = std.io.getStdOut().writer();
    try stdout.print("{x:0>16}\n", .{hash});
}
