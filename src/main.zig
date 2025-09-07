const std = @import("std");

fn maxAnagramCount(allocator: std.mem.Allocator, path: []const u8) !u16 {
    const contents = try std.fs.cwd().readFileAlloc(allocator, path, std.math.maxInt(usize));
    defer allocator.free(contents);

    var table = std.AutoHashMapUnmanaged(u64, u16).empty;
    defer table.deinit(allocator);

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

fn maxAnagramWrapper(allocator: std.mem.Allocator, path: []const u8, result: *anyerror!u16) void {
    result.* = maxAnagramCount(allocator, path);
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

    // a runs on thread, b runs normally
    var a_result: anyerror!u16 = error.NotComputed;
    var b_result: anyerror!u16 = error.NotComputed;

    var a_thread = try std.Thread.spawn(.{}, maxAnagramWrapper, .{ allocator, a_path, &a_result });
    maxAnagramWrapper(allocator, b_path, &b_result);
    a_thread.join();

    const a_max = try a_result;
    const b_max = try b_result;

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
