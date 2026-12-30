import Foundation

/// A Windows IPv4 unicast address with the adapter facts needed by the planner.
/// This value is intentionally independent of WinSDK so plans can be fixture-tested offline.
public struct DiscoveryInterfaceAddress: Equatable, Sendable {
    public let address: String
    public let prefixLength: Int
    public let interfaceIndex: UInt32
    public let isEligible: Bool

    public init(address: String, prefixLength: Int, interfaceIndex: UInt32, isEligible: Bool) {
        self.address = address
        self.prefixLength = prefixLength
        self.interfaceIndex = interfaceIndex
        self.isEligible = isEligible
    }
}

/// The bounded IPv4 hosts that an explicitly invoked discovery service may consider.
/// This library only plans addresses. It performs no connections or probes.
public struct DiscoveryPrefixPlan: Equatable, Sendable {
    public let localAddress: String
    public let hosts: [String]
    public let interfaceIndex: UInt32

    public init(localAddress: String, hosts: [String], interfaceIndex: UInt32) {
        self.localAddress = localAddress
        self.hosts = hosts
        self.interfaceIndex = interfaceIndex
    }
}

/// Selects one unambiguous active LAN adapter and plans its bounded IPv4 prefix.
public enum WindowsDiscovery {
    /// Produces a plan only when eligible addresses resolve to one adapter and one prefix.
    /// Multiple eligible adapters or distinct prefixes are treated as ambiguous.
    public static func plan(for addresses: [DiscoveryInterfaceAddress]) -> DiscoveryPrefixPlan? {
        let ownAddresses = Set(addresses.compactMap { parseIPv4($0.address).map(renderIPv4) })
        var selected: DiscoveryPrefixPlan?

        for address in addresses where address.isEligible {
            guard let candidate = plan(
                address: address.address,
                prefixLength: address.prefixLength,
                interfaceIndex: address.interfaceIndex,
                excluding: ownAddresses
            ) else { continue }

            guard let current = selected else {
                selected = candidate
                continue
            }
            guard current.interfaceIndex == candidate.interfaceIndex,
                  current.hosts == candidate.hosts else {
                return nil
            }
        }
        return selected
    }

    private static func plan(
        address: String,
        prefixLength: Int,
        interfaceIndex: UInt32,
        excluding ownAddresses: Set<String>
    ) -> DiscoveryPrefixPlan? {
        guard (1...30).contains(prefixLength),
              let octets = parseIPv4(address),
              isPrivateOrLinkLocal(octets) else { return nil }

        // Keep automatic discovery to one /24 even when the adapter has a broader mask.
        // For narrower prefixes, honor the adapter's network and broadcast boundaries.
        let effectivePrefix = max(24, prefixLength)
        let width = 1 << (32 - effectivePrefix)
        let lastOctet = Int(octets[3])
        let subnetStart = (lastOctet / width) * width
        let subnetEnd = subnetStart + width - 1
        guard lastOctet != subnetStart, lastOctet != subnetEnd else { return nil }

        let prefix = "\(octets[0]).\(octets[1]).\(octets[2])"
        let hosts = ((subnetStart + 1)..<subnetEnd).compactMap { host -> String? in
            let candidate = "\(prefix).\(host)"
            return candidate == renderIPv4(octets) || ownAddresses.contains(candidate) ? nil : candidate
        }
        guard !hosts.isEmpty else { return nil }
        return DiscoveryPrefixPlan(localAddress: renderIPv4(octets), hosts: hosts, interfaceIndex: interfaceIndex)
    }

    private static func parseIPv4(_ address: String) -> [UInt8]? {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var values: [UInt8] = []
        values.reserveCapacity(4)
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy(\.isNumber),
                  let value = UInt8(part),
                  String(value) == part else { return nil }
            values.append(value)
        }
        return values
    }

    private static func renderIPv4(_ octets: [UInt8]) -> String {
        octets.map(String.init).joined(separator: ".")
    }

    private static func isPrivateOrLinkLocal(_ octets: [UInt8]) -> Bool {
        guard octets.count == 4 else { return false }
        return octets[0] == 10
            || (octets[0] == 172 && (16...31).contains(Int(octets[1])))
            || (octets[0] == 192 && octets[1] == 168)
            || (octets[0] == 169 && octets[1] == 254)
    }
}

#if os(Windows)
import WinSDK

extension WindowsDiscovery {
    /// Reads the local Windows adapter table only. No peer traffic is generated.
    public static func currentPlan() -> DiscoveryPrefixPlan? {
        plan(for: WindowsAdapterTable.ipv4Addresses())
    }
}

private enum WindowsAdapterTable {
    static func ipv4Addresses() -> [DiscoveryInterfaceAddress] {
        var size: ULONG = 15_000
        let flags = ULONG(
            GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST
                | GAA_FLAG_SKIP_DNS_SERVER | GAA_FLAG_SKIP_FRIENDLY_NAME
        )

        for _ in 0..<3 {
            let capacity = size
            guard capacity <= 256 * 1024 else { return [] }
            let storage = UnsafeMutableRawPointer.allocate(
                byteCount: Int(capacity),
                alignment: MemoryLayout<IP_ADAPTER_ADDRESSES>.alignment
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

    private static func readAddresses(
        startingAt first: UnsafeMutablePointer<IP_ADAPTER_ADDRESSES>
    ) -> [DiscoveryInterfaceAddress] {
        var addresses: [DiscoveryInterfaceAddress] = []
        var adapter: UnsafeMutablePointer<IP_ADAPTER_ADDRESSES>? = first
        while let entry = adapter?.pointee {
            adapter = entry.Next
            let isLAN = entry.OperStatus == IfOperStatusUp
                && (entry.IfType == ULONG(IF_TYPE_ETHERNET_CSMACD)
                    || entry.IfType == ULONG(IF_TYPE_IEEE80211))
            var unicast = entry.FirstUnicastAddress
            while let item = unicast?.pointee {
                unicast = item.Next
                let socket = item.Address
                guard let pointer = socket.lpSockaddr,
                      socket.iSockaddrLength >= MemoryLayout<sockaddr_in>.size,
                      Int32(pointer.pointee.sa_family) == AF_INET else { continue }
                let host = pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin_addr) { $0.map(String.init).joined(separator: ".") }
                }
                addresses.append(DiscoveryInterfaceAddress(
                    address: host,
                    prefixLength: Int(item.OnLinkPrefixLength),
                    interfaceIndex: entry.IfIndex,
                    isEligible: isLAN && item.DadState == IpDadStatePreferred
                ))
            }
        }
        return addresses
    }
}
#endif
