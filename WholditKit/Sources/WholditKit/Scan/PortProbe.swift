import Darwin

public enum PortAvailability: Sendable, Hashable { case free, taken, unsure }

public protocol PortProbing: Sendable { func state(of port: UInt16) -> PortAvailability }

/// Tries to reserve the port for a moment, and lets go. Nothing is sent and nothing listens.
/// This is the only proof that a port is free: lsof and netstat can both come back empty for a busy one.
public struct PortProbe: PortProbing {
    public init() {}

    public func state(of port: UInt16) -> PortAvailability {
        // A strict attempt on every address clashes with any holder, even one on a single address.
        let strict = [bindError(port, v6: false, anyAddress: true, reuse: false), bindError(port, v6: true, anyAddress: true, reuse: false)]
        if !strict.contains(EADDRINUSE) { return strict[0] == 0 ? .free : .unsure }
        // Old connections that are still closing also clash. With "reuse", only a live holder of the same address does.
        for v6 in [false, true] {
            for anyAddress in [true, false] where bindError(port, v6: v6, anyAddress: anyAddress, reuse: true) == EADDRINUSE { return .taken }
        }
        return .unsure
    }

    /// 0 when it worked, otherwise `errno`.
    private func bindError(_ port: UInt16, v6: Bool, anyAddress: Bool, reuse: Bool) -> Int32 {
        let s = socket(v6 ? AF_INET6 : AF_INET, SOCK_STREAM, 0)
        guard s >= 0 else { return errno }
        defer { close(s) }
        var on: Int32 = 1
        let size = socklen_t(MemoryLayout<Int32>.size)
        if reuse { setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, size) }
        if v6 {
            setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, &on, size)
            var a = sockaddr_in6()
            a.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size); a.sin6_family = sa_family_t(AF_INET6); a.sin6_port = port.bigEndian
            a.sin6_addr = anyAddress ? in6addr_any : in6addr_loopback
            return Self.bind(s, &a)
        }
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); a.sin_family = sa_family_t(AF_INET); a.sin_port = port.bigEndian
        a.sin_addr.s_addr = (anyAddress ? INADDR_ANY : INADDR_LOOPBACK).bigEndian
        return Self.bind(s, &a)
    }

    private static func bind<Address>(_ s: Int32, _ address: inout Address) -> Int32 {
        let size = socklen_t(MemoryLayout<Address>.size)
        return withUnsafePointer(to: &address) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(s, $0, size) == 0 ? 0 : errno }
        }
    }
}
