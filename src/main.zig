const std = @import("std");

fn maxAnagramCount(
    allocator: std.mem.Allocator,
    table: *std.AutoHashMapUnmanaged(u64, u16),
    contents: []const u8,
) !u16 {
    var max: u16 = 0;

    var start: usize = 0;
    for (0..contents.len) |end| {
        if (contents[end] != '\n') {
            @branchHint(.likely);
            continue;
        }

        @prefetch(table.metadata, .{});

        const word = contents[start..end];
        start = end + 1;

        var hash1: u64 = 0;
        var hash2: u64 = 0;

        for (word) |c| {
            hash1 +%= @as(u64, c) *% 1232291;
            hash2 ^= @as(u64, c) *% 1232299;
        }

        const hash: u64 = (hash1 << 32) | hash2;

        const entry = try table.getOrPut(allocator, hash);
        if (!entry.found_existing) entry.value_ptr.* = 1 else entry.value_ptr.* += 1;
        if (entry.value_ptr.* > max) {
            @branchHint(.unlikely);
            max = entry.value_ptr.*;
        }
    }

    return max;
}

inline fn readContents(allocator: std.mem.Allocator, stderr: *std.Io.Writer, path: []const u8) ![]u8 {
    return std.fs.cwd().readFileAlloc(allocator, path, std.math.maxInt(usize)) catch |err| {
        try stderr.print("error: error accesssing file ({}) - {s}\n", .{ err, path });
        return error.Exit;
    };
}

fn app(allocator: std.mem.Allocator, stdout: *std.Io.Writer, stderr: *std.Io.Writer) !void {
    const args_alloc = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args_alloc);

    if (args_alloc.len < 3) {
        try stderr.print("error: not enough arguments provided\n", .{});
        try stderr.print("usage: analgram <file1> <file2>\n", .{});
        return error.Exit;
    }

    const a_path = args_alloc[1];
    const b_path = args_alloc[2];

    const a_contents = try readContents(allocator, stderr, a_path);
    defer allocator.free(a_contents);

    const b_contents = try readContents(allocator, stderr, b_path);
    defer allocator.free(b_contents);

    var table = std.AutoHashMapUnmanaged(u64, u16).empty;
    defer table.deinit(allocator);

    const a_max = try maxAnagramCount(allocator, &table, a_contents);
    table.clearRetainingCapacity();
    const b_max = try maxAnagramCount(allocator, &table, b_contents);

    if (a_max == b_max) {
        try stdout.print("result: both are equally anagramming anagrams ({d})\n", .{a_max});
    } else {
        const max_file = args_alloc[if (a_max > b_max) 1 else 2];
        const max_name: u8 = if (std.mem.eql(u8, max_file, a_path)) 'a' else 'b';
        try stdout.print("result: `{s}` has more anagramming anagrams ({c}, {d} > {d})\n", .{
            std.fs.path.basename(max_file),
            max_name,
            @max(a_max, b_max),
            @min(a_max, b_max),
        });
    }
}

pub fn main() !u8 {
    var gpa = std.heap.GeneralPurposeAllocator(.{}).init;
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();

    var stderr_buf: [1024]u8 = undefined;
    var stderr_writer = std.fs.File.stderr().writer(&stderr_buf);
    const stderr = &stderr_writer.interface;

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer = std.fs.File.stdout().writer(&stdout_buf);
    const stdout = &stdout_writer.interface;

    const result: anyerror!void = app(allocator, stdout, stderr);

    try stderr.flush();
    try stdout.flush();

    result catch |err| switch (err) {
        error.Exit => return 1,
        else => return err,
    };
    return 0;
}
