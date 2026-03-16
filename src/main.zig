const std = @import("std");
const net = std.net;
const posix = std.posix;

const default_socket_path = "/tmp/shattered-stars.sock";

fn getSocketPath() [*:0]const u8 {
    return std.posix.getenv("SHATTERED_STARS_SOCKET") orelse default_socket_path;
}

fn getSocketPathSlice() []const u8 {
    const ptr = getSocketPath();
    return std.mem.sliceTo(ptr, 0);
}

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var args = try std.process.argsWithAllocator(allocator);
    defer args.deinit();

    _ = args.next(); // skip program name

    const command = args.next() orelse {
        printUsage();
        std.process.exit(1);
    };

    if (std.mem.eql(u8, command, "serve")) {
        try runServer();
    } else if (std.mem.eql(u8, command, "echo")) {
        var parts = std.ArrayList([]const u8){};
        defer parts.deinit(allocator);
        while (args.next()) |arg| {
            try parts.append(allocator, arg);
        }
        if (parts.items.len == 0) {
            std.fs.File.stderr().writeAll("usage: shattered-stars echo <message>\n") catch {};
            std.process.exit(1);
        }
        const msg = try std.mem.join(allocator, " ", parts.items);
        defer allocator.free(msg);

        const full = try std.mem.concat(allocator, u8, &.{ "echo ", msg });
        defer allocator.free(full);

        const resp = try sendCommand(allocator, full);
        defer allocator.free(resp);

        const stdout = std.fs.File.stdout();
        try stdout.writeAll(resp);
        try stdout.writeAll("\n");
    } else if (std.mem.eql(u8, command, "kill")) {
        const resp = try sendCommand(allocator, "kill");
        defer allocator.free(resp);

        const stdout = std.fs.File.stdout();
        try stdout.writeAll(resp);
        try stdout.writeAll("\n");
    } else {
        printUsage();
        std.process.exit(1);
    }
}

fn printUsage() void {
    std.fs.File.stderr().writeAll(
        \\usage: shattered-stars <command>
        \\  serve        start the server
        \\  echo <msg>   send an echo request
        \\  kill         stop the server
        \\
    ) catch {};
}

// --- Server ---

/// Self-pipe used to wake up the accept loop on shutdown.
var shutdown_pipe: [2]posix.fd_t = .{ -1, -1 };

fn runServer() !void {
    const socket_path = getSocketPathSlice();

    // Remove stale socket.
    std.fs.cwd().deleteFile(socket_path) catch {};

    const addr = try net.Address.initUnix(socket_path);
    const server_fd = try posix.socket(addr.any.family, posix.SOCK.STREAM | posix.SOCK.CLOEXEC, 0);
    defer posix.close(server_fd);
    try posix.bind(server_fd, &addr.any, addr.getOsSockLen());
    try posix.listen(server_fd, 128);

    // Create a self-pipe for shutdown signaling.
    shutdown_pipe = try posix.pipe2(.{ .CLOEXEC = true });
    defer {
        posix.close(shutdown_pipe[0]);
        posix.close(shutdown_pipe[1]);
    }

    defer std.fs.cwd().deleteFile(socket_path) catch {};

    const stdout = std.fs.File.stdout();
    try stdout.writeAll("server listening on ");
    try stdout.writeAll(socket_path);
    try stdout.writeAll("\n");

    while (true) {
        // Poll on both the server socket and the shutdown pipe.
        var fds = [_]posix.pollfd{
            .{ .fd = server_fd, .events = posix.POLL.IN, .revents = 0 },
            .{ .fd = shutdown_pipe[0], .events = posix.POLL.IN, .revents = 0 },
        };
        _ = try posix.poll(&fds, -1);

        // Shutdown pipe became readable — time to exit.
        if (fds[1].revents & posix.POLL.IN != 0) return;

        if (fds[0].revents & posix.POLL.IN != 0) {
            const conn_fd = posix.accept(server_fd, null, null, posix.SOCK.CLOEXEC) catch |err| {
                std.debug.print("accept error: {}\n", .{err});
                continue;
            };
            const stream = net.Stream{ .handle = conn_fd };
            handleConn(stream);
        }
    }
}

fn handleConn(stream: net.Stream) void {
    defer stream.close();

    var buf: [4096]u8 = undefined;
    const n = stream.read(&buf) catch return;
    if (n == 0) return;

    // Strip trailing newline/CR.
    var line = buf[0..n];
    while (line.len > 0 and (line[line.len - 1] == '\n' or line[line.len - 1] == '\r')) {
        line = line[0 .. line.len - 1];
    }

    if (std.mem.startsWith(u8, line, "echo ")) {
        const msg = line["echo ".len..];
        stream.writeAll(msg) catch return;
        stream.writeAll("\n") catch return;
    } else if (std.mem.eql(u8, line, "kill")) {
        stream.writeAll("shutting down\n") catch return;
        // Signal the accept loop to exit via the self-pipe.
        _ = posix.write(shutdown_pipe[1], "x") catch return;
    } else {
        stream.writeAll("unknown command\n") catch return;
    }
}

// --- Client ---

fn sendCommand(allocator: std.mem.Allocator, cmd: []const u8) ![]u8 {
    const socket_path = getSocketPathSlice();
    const addr = try net.Address.initUnix(socket_path);

    const fd = try posix.socket(addr.any.family, posix.SOCK.STREAM | posix.SOCK.CLOEXEC, 0);
    const stream = net.Stream{ .handle = fd };
    defer stream.close();

    try posix.connect(fd, &addr.any, addr.getOsSockLen());

    try stream.writeAll(cmd);
    try stream.writeAll("\n");

    var buf: [4096]u8 = undefined;
    const n = try stream.read(&buf);
    if (n == 0) return error.NoResponse;

    // Strip trailing newline/CR.
    var end = n;
    while (end > 0 and (buf[end - 1] == '\n' or buf[end - 1] == '\r')) {
        end -= 1;
    }

    const result = try allocator.alloc(u8, end);
    @memcpy(result, buf[0..end]);
    return result;
}
