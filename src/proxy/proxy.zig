// proxy.zig - Minimal TCP echo proxy for QEMU integration
// Rewritten for Zig 0.16's std.Io / std.process.Init model.

const std = @import("std");
const net = std.Io.net;

pub fn main(init: std.process.Init) !void {
    // Parse command line arguments using the cross-platform iterator.
    var args_iter = init.minimal.args.iterate();
    defer args_iter.deinit();

    // Skip executable name.
    _ = args_iter.next();

    // Parse port number.
    const port: u16 = if (args_iter.next()) |arg|
        std.fmt.parseInt(u16, arg, 10) catch 8080
    else
        8080;

    const address = net.IpAddress.parseIp4("127.0.0.1", port) catch |err| {
        std.log.err("Failed to parse bind address: {}", .{err});
        return err;
    };

    var server = try net.IpAddress.listen(
        &address,
        init.io,
        .{
            .reuse_address = true,
            .mode = .stream,
            .protocol = .tcp,
        },
    );
    defer server.deinit(init.io);

    std.log.info("ZigKern proxy listening on 127.0.0.1:{}", .{port});

    var buffer: [4096]u8 = undefined;

    while (true) {
        var stream = server.accept(init.io) catch |err| {
            std.log.err("Accept failed: {}", .{err});
            continue;
        };
        defer stream.close(init.io);

        // Echo data back to the client until disconnect.
        var stream_reader = stream.reader(init.io, &buffer);
        var stream_writer = stream.writer(init.io, &buffer);

        while (true) {
            const n = stream_reader.interface.readSliceShort(
            &buffer,
            ) catch |err| {
                std.log.err("Read failed: {}", .{err});
                break;
            };
            if (n == 0) break;

            stream_writer.interface.writeAll(buffer[0..n]) catch |err| {
                std.log.err("Write failed: {}", .{err});
                break;
            };
        }
    }
}
