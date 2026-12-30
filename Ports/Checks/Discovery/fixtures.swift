for (address, count) in [("10.23.4.23", 253), ("10.23.4.255", 254), ("10.23.5.0", 254)] {
    guard let plan = FleetDiscoveryScanPlan.plan(forIPv4Address: address) else {
        fatalError("Missing Apple plan for \(address)")
    }
    let prefix = address.split(separator: ".").dropLast().joined(separator: ".")
    let expected = (1...254).map { "\(prefix).\($0)" }.filter { $0 != address }
    precondition(plan.localAddress == address && plan.hosts.count == count && plan.hosts == expected)
    print(address, plan.hosts.count, "peers, self excluded")
}
for address in ["", "10.0.1", "10.0.0.256", "1.1.1.1", "172.32.0.1", "127.0.0.1", "::1"] {
    precondition(FleetDiscoveryScanPlan.plan(forIPv4Address: address) == nil)
}
