// proxy.zig - Proxy server for QEMU integration

const std = @import("std");
const net = std.net;
const os = std.os;

// Proxy server structure
pub const ProxyServer = struct {
    address: net.Address,
    socket: ?std.posix.socket_t,
    running: bool,
    
    // Initialize the proxy server
    pub fn init(port: u16) ProxyServer {
        const addr = net.Address.initIp4([4]u8{ 127, 0, 0, 1 }, port);
        return ProxyServer{
            .address = addr,
            .socket = null,
            .running = false,
        };
    }
    
    // Start the proxy server
    pub fn start(self: *ProxyServer) !void {
        // Create socket
        self.socket = try std.posix.socket(std.posix.AF.INET, std.posix.SOCK.STREAM, 0);
        
        // Set socket options
        try std.posix.setsockopt(self.socket.?, std.posix.SOL.SOCKET, std.posix.SO.REUSEADDR, &std.mem.toBytes(@as(c_int, 1)));
        
        // Bind to address
        try std.posix.bind(self.socket.?, &self.address.any, self.address.getOsSockLen());
        
        // Listen for connections
        try std.posix.listen(self.socket.?, 10);
        
        self.running = true;
        // std.debug.print("ProxyServer: Listening on port {}\n", .{self.address.getPort()});
        
        // Accept connections
        while (self.running) {
            var client_address: net.Address = undefined;
            var client_address_len: std.posix.socklen_t = @sizeOf(net.Address);
            
            const client_socket = std.posix.accept(self.socket.?, &client_address.any, &client_address_len, 0) catch |err| {
                if (self.running) {
                    return err;
                } else {
                    // Server was stopped, this is expected
                    break;
                }
            };
            
            // Handle client in a separate thread
            const thread = try std.Thread.spawn(.{}, handleClient, .{client_socket});
            thread.detach();
        }
    }
    
    // Stop the proxy server
    pub fn stop(self: *ProxyServer) void {
        self.running = false;
        if (self.socket) |socket| {
            std.posix.close(socket);
            self.socket = null;
        }
        // std.debug.print("ProxyServer: Stopped\n", .{});
    }
};

// Handle a client connection
fn handleClient(client_socket: std.posix.socket_t) void {
    defer std.posix.close(client_socket);
    
    // std.debug.print("ProxyServer: New client connected\n", .{});
    
    // Buffer for receiving data
    var buffer: [1024]u8 = undefined;
    
    // Receive data from client
    while (true) {
        const bytes_received = std.posix.recv(client_socket, &buffer, 0) catch {
            // std.debug.print("ProxyServer: Error receiving data: {}\n", .{err});
            break;
        };
        
        if (bytes_received == 0) {
            // Client disconnected
            // std.debug.print("ProxyServer: Client disconnected\n", .{});
            break;
        }
        
        // Echo the data back to client
        const data = buffer[0..bytes_received];
        _ = std.posix.send(client_socket, data, 0) catch {
            // std.debug.print("ProxyServer: Error sending data: {}\n", .{err});
            break;
        };
        
        // Print the received data
        // std.debug.print("ProxyServer: Received: {s}\n", .{data});
    }
}

// Main function for the proxy server
pub fn main() !void {
    // Parse command line arguments
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();
    
    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);
    
    // Parse port number
    const port: u16 = if (args.len > 1) (std.fmt.parseInt(u16, args[1], 10) catch 8080) else 8080;
    
    // std.debug.print("Starting proxy server on port {}\n", .{port});
    
    // Create and start proxy server
    var server = ProxyServer.init(port);
    defer server.stop();
    
    try server.start();
}