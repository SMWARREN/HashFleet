import SwiftUI
import HashFleetCore

extension DashboardView {
    func poolIconDemoGallery(width: CGFloat) -> some View {
        let devices = Array(store.visibleDevices.enumerated())
        let columns = min(poolGalleryColumns(width: width), max(1, devices.count))
        let rows = Array(stride(from: 0, to: devices.count, by: columns))

        return VStack(alignment: .leading, spacing: 14) {
            poolGalleryHeader
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(rows, id: \.self) { start in
                    GridRow {
                        ForEach(devices[start..<min(start + columns, devices.count)], id: \.element.id) { index, device in
                            let span = index == devices.count - 1 ? columns - (index % columns) : 1
                            poolGalleryLink(device: device, index: index, wideTile: span > 1 || columns == 1)
                                .gridCellColumns(span)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Label("Pool changes apply to sample miners.", systemImage: "lock.shield")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .padding(.horizontal, 4)
        }
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("demo.pool.gallery")
    }

    private var poolGalleryHeader: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        let presets = SoloPoolPreset.allCases
        let coinCount = Set(presets.map(\.coin)).count

        return VStack(alignment: .leading, spacing: 4) {
            layout {
                Label("Mock data", systemImage: "sparkles")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Pool icon demo · mock data")
                    .accessibilityIdentifier("dashboard.bitsy")
                exitDemoButton
            }
            Text("Pool icon gallery")
                .fleetFont(.largeTitle, weight: .bold)
                .tracking(-0.85)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("demo.pool.heading")
            Text("\(presets.count) pool presets across \(coinCount) coins. Open a sample miner to try a different pool.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 18)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay {
            shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.28))
                .allowsHitTesting(false)
        }
    }

    private func poolGalleryColumns(width: CGFloat) -> Int {
        if dynamicTypeSize.isAccessibilitySize { return 1 }
        switch width {
        case 760...: return 4
        case 540...: return 3
        case 310...: return 2
        default: return 1
        }
    }

    private func poolGalleryLink(device: MinerDevice, index: Int, wideTile: Bool) -> some View {
        let context = MinerMiningContext.resolve(info: store.snapshots[device.id]?.info)
        return NavigationLink(value: FleetMinerRoute(deviceID: device.id)) {
            PoolIconDemoTile(context: context, minerName: device.name, wide: wideTile)
                .fleetMinerTransitionSource(id: device.id, in: minerTransitionNamespace, enabled: !reduceMotion)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(device.name), \(context.headline), mock miner")
        .accessibilityHint("Open and change this miner’s simulated pool")
        .accessibilityIdentifier("demo.pool.miner.\(index)")
        .fleetStaggeredEntrance(index: index, reduceMotion: reduceMotion)
    }
}
