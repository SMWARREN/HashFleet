import SwiftUI
import HashFleetCore

/// Hero and secondary cards of the miner detail screen.
extension MinerDetailView {
    var numberFirstDemoNotice: some View {
        Label("Demo · read only", systemImage: "sparkles")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(FleetTheme.accent)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("detail.previewDemoNotice")
    }

    var poolIconDemoControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Mock miner · no hardware changes", systemImage: "sparkles")
                .fleetFont(.caption, weight: .semibold)
            Menu {
                ForEach(Array(SoloPoolPreset.allCases.enumerated()), id: \.element.id) { slot, preset in
                    Button(preset.title) { store.previewPool(slot: slot, for: device.id) }
                        .accessibilityIdentifier("demo.pool.select.\(slot)")
                }
            } label: {
                Label("Change mock pool", systemImage: "arrow.triangle.2.circlepath")
                    .fleetFont(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("demo.pool.change")
            Text("The coin icon and pool name update instantly. All configured pools are shown below.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .foregroundStyle(FleetTheme.accent)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
    }

    func firmwareUpdateSection(_ notice: FirmwareUpdateNotice) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            firmwareUpdateHeader(notice)
            if let latest = notice.latestVersion {
                Text("Installed \(notice.currentVersion) · Newest \(latest)")
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.ink)
                    .lineLimit(2)
            }
            Text("Official ESP-Miner releases from the bitaxeorg GitHub repository")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            ForEach(notice.releases.prefix(5)) { release in
                firmwareReleaseRow(release)
            }
            Text("Checked \(notice.checkedAt.formatted(date: .abbreviated, time: .shortened)) · "
                + "updates are checked every 24 hours · dismissed releases return when newer firmware is available")
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.accent.opacity(0.10))
        .accessibilityIdentifier("detail.firmwareUpdates")
    }

    func firmwareUpdateHeader(_ notice: FirmwareUpdateNotice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Label("Firmware updates", systemImage: "arrow.down.circle.fill")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
            Spacer(minLength: 8)
            if let latestVersion = notice.latestVersion {
                Button("Dismiss firmware update", systemImage: "xmark") {
                    store.firmwareUpdates.dismiss(deviceID: device.id, releaseVersion: latestVersion)
                }
                .labelStyle(.iconOnly)
                .fleetFont(.caption, weight: .bold)
                .frame(width: 44, height: 44)
                .accessibilityLabel("Dismiss firmware update")
                .accessibilityHint("This notice will return when a newer release is available.")
                .accessibilityIdentifier("detail.firmwareUpdates.dismiss")
            }
        }
    }

    @ViewBuilder
    func firmwareReleaseRow(_ release: FirmwareRelease, minimumHeight: CGFloat? = nil) -> some View {
        if let url = release.url {
            Link(destination: url) {
                HStack(spacing: 8) {
                    Text(release.version)
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    Spacer(minLength: 8)
                    Text("View release")
                        .fleetFont(.caption2, weight: .semibold)
                    Image(systemName: "arrow.up.right")
                        .fleetFont(.caption2, weight: .semibold)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(FleetTheme.accent)
                .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("detail.firmwareRelease.\(release.version)")
        }
    }

    func hashrateHero(_ info: MinerInfo, compact: Bool = false) -> some View {
        // A field the firmware never sent is not a zero reading. `MinerInfo`'s conveniences fall back
        // to 0, so read the raw keys here and show "Not reported" when they are absent.
        let hashrate = compact ? FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys)
            : FleetFormat.sensor(info, keys: "hashRate", "hashrate")
        let shares = MinerShareSummary(info: info)
        let metrics = compact ? shares.reportedMetrics : shares.metrics
        let shape = RoundedRectangle(cornerRadius: 24)
        return VStack(alignment: .leading, spacing: 10) {
            hashrateHeroHeading(info, compact: compact)
            HStack(alignment: .center, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    hashrateHeroValue(hashrate, compact: compact)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(hashrateTitle)
                        .accessibilityValue(hashrate.map { FleetFormat.hashrateWithUnit($0) } ?? "Not reported")
                        .accessibilityIdentifier(compact ? "detail.previewHashrate" : "detail.hashrate")
                    if compact {
                        compactHashrateModelRow(info)
                    } else {
                        hashrateHeroModelRow(info)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isXMRig, !dynamicTypeSize.isAccessibilitySize {
                    Image(FleetArtLoop.brand.staticImageName)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: FleetLayout.isMac ? 132 : 98, height: FleetLayout.isMac ? 96 : 74)
                        .scaleEffect(1.16)
                        .accessibilityHidden(true)
                }
            }
            if !metrics.isEmpty {
                Divider().accessibilityHidden(true)
                sharesSummary(metrics, accepted: shares.sharesAccepted, compact: compact)
            }
            if !usesNumberFirstDetail || store.isDemo {
                sampleAge
                    .fleetFont(.caption2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .foregroundStyle(FleetTheme.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay {
            shape.strokeBorder(
                LinearGradient(colors: [FleetWelcomeLighting.amber.opacity(0.42), FleetTheme.separator,
                                        FleetWelcomeLighting.amber.opacity(0.20)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .allowsHitTesting(false)
        }
    }

    private var hashrateTitle: String {
        if store.isDemo { return "SAMPLE HASHRATE" }
        if snapshot?.error != nil { return "LAST KNOWN HASHRATE" }
        return isLive ? "LIVE HASHRATE" : "LATEST HASHRATE"
    }

    func hashrateHeroHeading(_ info: MinerInfo, compact: Bool = false) -> some View {
        let poolContext = MinerMiningContext.resolve(info: info)
        let poolTitle = poolContext.pool == nil ? "Pool not reported" : poolContext.providerLabel
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 7))
        return layout {
            Label(hashrateTitle, systemImage: "waveform.path")
                .fleetFont(.caption, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            if !stacked { Spacer(minLength: 6) }
            if !compact || poolContext.pool != nil {
                HStack(alignment: .center, spacing: 6) {
                    if let coin = poolContext.pool?.coin {
                        CoinGeckoIcon(coin: coin, fallbackTicker: miningMarket?.ticker ?? coin.ticker, size: 18)
                            .frame(width: 18, height: 18)
                            .accessibilityHidden(true)
                    }
                    Text(poolTitle)
                        .fleetFont(.caption, weight: .semibold)
                        .lineLimit(stacked ? nil : 1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundStyle(FleetTheme.ink)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(FleetTheme.ink.opacity(0.055), in: Capsule())
            }
        }
        .accessibilityIdentifier("detail.poolContext")
    }

    func hashrateHeroModelRow(_ info: MinerInfo) -> some View {
        let chipText = isXMRig ? "XMRIG CPU" : MinerCapabilityPresentation.asicDescriptor(info: info)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(chipText ?? "ASIC NOT REPORTED")
                .fleetFont(.caption2, weight: .medium, design: .monospaced)
                .lineLimit(1)
            Text("·")
                .fleetFont(.caption2, weight: .medium, design: .monospaced)
            MinerUptimeLabel(
                reportedSeconds: info.raw["uptimeSeconds"]?.intValue,
                observedAt: snapshot?.updatedAt,
                identifier: "detail.uptime",
                color: FleetTheme.secondary
            )
        }
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        .minimumScaleFactor(0.75)
    }

    @ViewBuilder private func compactHashrateModelRow(_ info: MinerInfo) -> some View {
        let chip = MinerCapabilityPresentation.asicDescriptor(info: info)
        let uptime = info.raw["uptimeSeconds"]?.intValue.flatMap { $0 >= 0 ? $0 : nil }
        if chip != nil || uptime != nil {
            let stacked = dynamicTypeSize.isAccessibilitySize
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 7))
            layout {
                if let chip {
                    Text(chip).fleetFont(.caption2, weight: .medium, design: .monospaced)
                }
                if let uptime {
                    if chip != nil, !stacked { Text("·").accessibilityHidden(true) }
                    MinerUptimeLabel(reportedSeconds: uptime, observedAt: nil,
                                     identifier: "detail.uptime", color: FleetTheme.secondary)
                }
            }
        }
    }

    @ViewBuilder
    func hashrateHeroValue(_ hashrate: Double?, compact: Bool = false) -> some View {
        if let hashrate {
            let value = FleetFormat.hashrate(hashrate)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value)
                    .fleetDisplayFont(role: .extraLarge64, weight: .bold)
                    .monospacedDigit()
                    .minimumScaleFactor(0.45)
                    .lineLimit(1)
                    .fleetHeadlineNumericUpdate(value, reduceMotion: reduceMotion || (compact && !store.isDemo))
                Text(FleetFormat.hashrateUnit(hashrate))
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(FleetTheme.ink)
        } else {
            Label {
                Text("Not reported")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
            } icon: {
                Image(systemName: "waveform.slash")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(width: 32, height: 32)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sharesSummary(_ metrics: [MinerShareSummary.Metric], accepted: Int?, compact: Bool) -> some View {
        // The proposal puts the share counters on one row so the control card stays in the first
        // viewport. Accessibility sizes keep the single-column stack.
        let columns = Array(repeating: GridItem(.flexible(), alignment: .leading),
                            count: dynamicTypeSize.isAccessibilitySize ? 1 : min(metrics.count, 3))
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: compact ? 1 : 3) {
                    Text(metric.title)
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (compact ? 2 : 1))
                        .minimumScaleFactor(0.7)
                    Text(metric.value)
                        .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.7)
                        .fleetNumericUpdate(metric.value, reduceMotion: reduceMotion)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(metric.title), \(metric.value)")
                .accessibilityIdentifier("detail.shares.\(metric.id)")
                .fleetShareRise(metric.id == "accepted" ? accepted : nil)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// Best shares belong beside the latest reading, where a miner owner can compare this
    /// session with the miner's reported all-time record without opening Diagnostics.
    /// These are difficulty shares, not proof that this miner found a block.
    func bestShares(_ info: MinerInfo, compact: Bool = false) -> some View {
        let best = MiningDifficultyFormat.short(info.raw["bestDiff"])
        let bestValue = MiningDifficultyFormat.parse(info.raw["bestDiff"])
        let session = MiningDifficultyFormat.short(info.raw["bestSessionDiff"])
        return VStack(alignment: .leading, spacing: compact ? 5 : 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("BEST SHARES", systemImage: "trophy.fill")
                    .fleetFont(.caption2, weight: .medium, design: .monospaced)
                    .foregroundStyle(FleetTheme.accent)
                Spacer(minLength: 8)
                if !compact || !dynamicTypeSize.isAccessibilitySize {
                    Text("Reported by miner")
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            if compact && dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    bestShareReadings(best: best, bestValue: bestValue, session: session, compact: true, divider: false)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        bestShareReadings(best: best, bestValue: bestValue, session: session, compact: compact, divider: true)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        bestShareReadings(best: best, bestValue: bestValue, session: session, compact: compact, divider: false)
                    }
                }
            }
            Text("A higher difficulty share is a stronger share, not a mined block.")
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fleetCard(padding: compact ? 10 : FleetSurfaceSpacing.cardInset,
                   border: FleetTheme.comparisonBorder.opacity(0.25), borderWidth: 0.5)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func bestShareReadings(best: String?, bestValue: Decimal?, session: String?,
                                                compact: Bool, divider: Bool) -> some View {
        if !compact || best != nil {
            bestShareMetric(title: "Best", value: best, id: "detail.bestShare.ever", compact: compact)
                .fleetRecordShine(bestValue)
        }
        if divider && (!compact || (best != nil && session != nil)) {
            Divider().frame(height: 34).overlay(FleetTheme.separator)
        }
        if !compact || session != nil {
            bestShareMetric(title: "Best this session", value: session, id: "detail.bestShare.session", compact: compact)
        }
    }

    private func bestShareMetric(title: String, value: String?, id: String, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 1 : 3) {
            Text(title)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .lineLimit(compact && dynamicTypeSize.isAccessibilitySize ? nil : 1)
            let displayValue = value ?? "Not reported"
            Text(displayValue)
                .fleetFont(compact ? .title3 : .title2, weight: .bold, design: .rounded)
                .foregroundStyle(FleetTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fleetNumericUpdate(displayValue, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityLabel("\(title), \(value ?? "not reported")")
    }

    var sampleAge: some View {
        HStack(spacing: 3) {
            if store.isDemo, let updated = snapshot?.updatedAt {
                Text("Sampled")
                Text(updated, style: .relative)
                Text("ago")
            } else if isLive, snapshot?.info != nil, snapshot?.error == nil {
                Text("Live now")
            } else if let updated = snapshot?.updatedAt {
                Text("Updated")
                Text(updated, style: .relative)
                Text("ago")
            } else {
                Text("No reading recorded yet")
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sampleAgeAccessibilityLabel)
        .accessibilityIdentifier("detail.sampleAge")
    }

    var sampleAgeAccessibilityLabel: String {
        if store.isDemo, snapshot?.updatedAt != nil { return "Sampled reading" }
        if isLive, snapshot?.info != nil, snapshot?.error == nil { return "Live now" }
        if snapshot?.updatedAt != nil { return "Updated reading" }
        return "No reading recorded yet"
    }
}
