import Foundation
import Darwin

// One request per connection. Only the current macOS account can enter the socket directory.
final class ForgeBridge {
    private let listener: DispatchSourceRead
    private let path: String

    static var defaultDirectory: URL { FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Visual Forge/MCP") }

    init(directory: URL = ForgeBridge.defaultDirectory,
         handle: @escaping @MainActor @Sendable (Data) throws -> Data) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let attrs = try fm.attributesOfItem(atPath: directory.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              attrs[.ownerAccountID] as? UInt32 == getuid(),
              attrs[.posixPermissions] as? Int == 0o700 else {
            throw ForgeError.invalidOption("The MCP folder must be private to your account.")
        }
        let address = directory.appendingPathComponent("app.sock").path
        path = address
        var endpoint = sockaddr_un()
        endpoint.sun_family = sa_family_t(AF_UNIX)
        endpoint.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = address.utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: endpoint.sun_path) else {
            throw ForgeError.invalidOption("Local socket path too long.")
        }
        withUnsafeMutableBytes(of: &endpoint.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.ENFILE) }
        if (try? fm.attributesOfItem(atPath: address)[.type] as? FileAttributeType) == .typeSocket {
            unlink(address)
        }
        let bound = withUnsafePointer(to: &endpoint) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, listen(fd, 8) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
            close(fd)
            throw ForgeError.invalidOption("Could not start the local connection.")
        }
        listener = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "forge.mcp"))
        listener.setCancelHandler { close(fd) }
        listener.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            var uid: uid_t = 0, gid: gid_t = 0
            guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else { close(client); return }
            _ = fcntl(client, F_SETFL, 0)
            var timeout = timeval(tv_sec: 5, tv_usec: 0)
            var one: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
            setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 8192)
            while true {
                let n = read(client, &buffer, buffer.count)
                guard n >= 0, data.count + n <= 1_048_576 else { close(client); return }
                if n == 0 { break }
                data.append(contentsOf: buffer.prefix(n))
            }
            Task { @MainActor [data] in
                let reply: Data
                do { reply = try handle(data) }
                catch { reply = (try? JSONEncoder().encode(["error": error.localizedDescription])) ?? Data() }
                DispatchQueue.global().async {
                    let stream = FileHandle(fileDescriptor: client, closeOnDealloc: true)
                    try? stream.write(contentsOf: reply)
                    try? stream.close()
                }
            }
        }
        listener.resume()
    }

    deinit {
        listener.cancel()
        unlink(path)
    }
}
