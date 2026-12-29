#if os(Windows)
import WinSDK

enum WindowsDiscoveryInterfaces {
    /// Read the local adapter table. This does not contact any peer or change routes.
    static func ipv4Addresses() -> [DiscoveryInterfaceAddress] {
        var size: ULONG = 15_000
        let flags = ULONG(GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER
                        | GAA_FLAG_SKIP_FRIENDLY_NAME)
        for _ in 0..<3 {
            let capacity = size
            guard capacity <= 256 * 1024 else { return [] }
            let storage = UnsafeMutableRawPointer.allocate(
                byteCount: Int(capacity), alignment: MemoryLayout<IP_ADAPTER_ADDRESSES>.alignment
            )
            defer { storage.deallocate() }
            let first = storage.bindMemory(to: IP_ADAPTER_ADDRESSES.self, capacity: 1)
            let status = GetAdaptersAddresses(ULONG(AF_INET), flags, nil, first, &size)
            if status == ULONG(ERROR_BUFFER_OVERFLOW), size > capacity { continue }
            guard status == ULONG(NO_ERROR) else { return [] }
            return readAddresses(startingAt: first)
        }
        return []
    }

    private static func readAddresses(startingAt first: UnsafeMutablePointer<IP_ADAPTER_ADDRESSES>)
        -> [DiscoveryInterfaceAddress] {
        var addresses: [DiscoveryInterfaceAddress] = []
        var adapter: UnsafeMutablePointer<IP_ADAPTER_ADDRESSES>? = first
        while let entry = adapter?.pointee {
            adapter = entry.Next
            let isLAN = entry.OperStatus == IfOperStatusUp
                && (entry.IfType == ULONG(IF_TYPE_ETHERNET_CSMACD) || entry.IfType == ULONG(IF_TYPE_IEEE80211))
            var unicast = entry.FirstUnicastAddress
            while let address = unicast?.pointee {
                unicast = address.Next
                let socket = address.Address
                guard let pointer = socket.lpSockaddr,
                      socket.iSockaddrLength >= MemoryLayout<sockaddr_in>.size,
                      Int32(pointer.pointee.sa_family) == AF_INET else { continue }
                let host = pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin_addr) { $0.map(String.init).joined(separator: ".") }
                }
                addresses.append(DiscoveryInterfaceAddress(
                    address: host, prefixLength: Int(address.OnLinkPrefixLength), interfaceIndex: entry.IfIndex,
                    isEligible: isLAN && address.DadState == IpDadStatePreferred
                ))
            }
        }
        return addresses
    }
}
#endif
