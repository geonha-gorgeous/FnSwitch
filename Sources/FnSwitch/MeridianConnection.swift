import Darwin
import Foundation

/// Meridian's native, local AgentServer protocol. The text bridge for language models truncates
/// large lists at 100 KB. The server applies the user's access level and space restrictions here too.
struct MeridianConnection: Sendable {
    enum Command {
        case spaces, tabs, sidebar
        case activate(String)
        var name: String {
            switch self {
            case .spaces: "list_spaces"
            case .tabs: "list_tabs"
            case .sidebar: "search_tabs"
            case .activate: "activate_tab"
            }
        }
        var input: [String: String] {
            switch self {
            case .spaces, .tabs: [:]
            case .sidebar: ["query": ":"]
            case .activate(let id): ["tab_id": id]
            }
        }
    }

    private struct Endpoint: Decodable {
        let pid: pid_t
        let socket: String
        let token: String
    }

    private struct Response<Value: Decodable>: Decodable {
        let id: Int
        let result: Value?
        let error: String?
    }

    static let profile = URL.applicationSupportDirectory.appending(path: "Meridian Browser")
    private let endpoint: Endpoint
    let run: String
    var pid: pid_t { endpoint.pid }

    init(profile: URL = Self.profile) throws {
        let file = profile.appending(path: "Meridian Agent.json")
        let descriptor = Darwin.open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw Issue.browserOffline }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var fileInfo = stat()
        guard fstat(descriptor, &fileInfo) == 0, fileInfo.st_uid == getuid(),
            fileInfo.st_mode & S_IFMT == S_IFREG, fileInfo.st_mode & 0o077 == 0,
            let data = try? handle.read(upToCount: 4096),
            let endpoint = try? JSONDecoder().decode(Endpoint.self, from: data),
            !endpoint.token.isEmpty, endpoint.pid > 0,
            endpoint.socket.hasPrefix("/"), !endpoint.socket.utf8.contains(0),
            lstat(endpoint.socket, &fileInfo) == 0, fileInfo.st_mode & S_IFMT == S_IFSOCK,
            fileInfo.st_uid == getuid()
        else { throw Issue.browserOffline }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout.size(ofValue: info))
        guard proc_pidinfo(endpoint.pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == getuid()
        else { throw Issue.browserOffline }
        self.endpoint = endpoint
        run = "\(endpoint.pid)-\(info.pbi_start_tvsec)-\(info.pbi_start_tvusec)"
    }

    /// One request per connection, never send credentials anywhere except the owning browser process.
    private func connect() throws -> Int32 {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let path = Array(endpoint.socket.utf8) + [0]
        guard path.count <= MemoryLayout.size(ofValue: addr.sun_path) else { throw Issue.browserOffline }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Issue.browserOffline }
        var ready = false
        defer { if !ready { Darwin.close(fd) } }
        var timeout = timeval(tv_sec: 3, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) >= 0,
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, size) == 0,
            setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, size) == 0
        else { throw Issue.browserOffline }
        let length = socklen_t(MemoryLayout.size(ofValue: addr))
        let status = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, length) }
        }
        var peer = pid_t()
        var peerSize = socklen_t(MemoryLayout.size(ofValue: peer))
        guard status == 0, getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &peer, &peerSize) == 0, peer == pid
        else { throw Issue.browserOffline }
        ready = true
        return fd
    }

    func request<Value: Decodable>(_ command: Command, as type: Value.Type) throws -> Value {
        let fd = try connect()
        defer { Darwin.close(fd) }
        let request: [String: Any] = [
            "id": 1, "client": "FnSwitch", "token": endpoint.token, "tool": command.name, "input": command.input,
        ]
        var line = try JSONSerialization.data(withJSONObject: request)
        line.append(10)
        try line.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { throw Issue.browserData }
            var offset = 0
            while offset < bytes.count {
                let sent = send(fd, start.advanced(by: offset), bytes.count - offset, MSG_NOSIGNAL)
                if sent < 0, errno == EINTR { continue }
                guard sent > 0 else { throw Issue.browserOffline }
                offset += sent
            }
        }
        var input = Data()
        var buffer = [UInt8](repeating: 0, count: 32768)
        let deadline = ContinuousClock.now + .seconds(command.name == "activate_tab" ? 65 : 6)
        while input.count < 16 * 1024 * 1024 {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw Issue.browserTimeout }
            let count = recv(fd, &buffer, buffer.count, 0)
            if count < 0, errno == EINTR || errno == EAGAIN { continue }
            guard count > 0 else { throw Issue.browserOffline }
            input.append(contentsOf: buffer.prefix(count))
            if input.last == 10 { break }
        }
        guard let reply = try? JSONDecoder().decode(Response<Value>.self, from: input), reply.id == 1 else {
            throw Issue.browserData
        }
        if let error = reply.error {
            if error.contains("no such tab") || error.contains("tab is gone") || error.contains("no tab") {
                throw Issue.missingTab
            }
            if error.contains("no window") { throw Issue.browserOffline }
            throw Issue.browserAccess
        }
        guard let value = reply.result else { throw Issue.browserData }
        return value
    }
}
