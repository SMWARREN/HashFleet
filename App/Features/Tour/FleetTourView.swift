#if !HASHFLEET_DESKTOP_ADAPTER
import SwiftUI
import HashFleetCore

/// A controlled tap-through of production screens backed only by an isolated sample fleet.
/// The underlying screens cannot receive touch or accessibility actions. Only the highlighted
/// lesson action and navigation controls are enabled, so no OS prompt, share or miner write occurs.
struct FleetTourView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var dontShowAgain: Bool
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    @State private var showsEssentialsWalkthrough: Bool
    @State private var sandbox: FleetGuidedDemoSandbox?
    @State private var coordinator: FleetGlanceCoordinator?
    @State private var index = 0
    @State private var pdfData: Data?
    private var steps: [FleetGuidedDemoStep] {
        showsEssentialsWalkthrough ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
    }

    init(
        dontShowAgain: Binding<Bool> = .constant(false),
        onPreviewCelebration: ((FleetCelebration.Kind) -> Void)? = nil,
        showsEssentialsWalkthrough: Bool = false
    ) {
        _dontShowAgain = dontShowAgain
        self.onPreviewCelebration = onPreviewCelebration
        _showsEssentialsWalkthrough = State(initialValue: showsEssentialsWalkthrough)
    }

    private var step: FleetGuidedDemoStep { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }

    var body: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= 830 && !dynamicTypeSize.isAccessibilitySize
            VStack(spacing: 0) {
                header(isWide: isWide)
                if isWide {
                    HStack(alignment: .top, spacing: 14) {
                        workspace
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                        lessonCoach(isWide: true, isShort: geometry.size.height < 540)
                            .frame(width: 306)
                    }
                    .padding([.horizontal, .bottom], 14)
                } else {
                    workspace
                    lessonCoach(isWide: false, isShort: geometry.size.height < 540)
                }
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle(showsEssentialsWalkthrough ? "Essentials walkthrough" : "Guided demo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            #if os(iOS)
            if showsEssentialsWalkthrough {
                ToolbarItem(placement: .principal) {
                    Text("Essentials walkthrough")
                        .fleetFont(.headline, weight: .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("tour.essentialsTitle")
                }
            }
            #endif
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                Button("Close") { dismiss() }
                    .accessibilityIdentifier("tour.close")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tour.view")
        .task {
            guard sandbox == nil else { return }
            let sample = FleetGuidedDemoSandbox()
            if showsEssentialsWalkthrough { sample.store.preferences.dashboardMode = .essentials }
            sandbox = sample
            coordinator = FleetGlanceCoordinator(defaults: sample.store.defaults,
                storage: FleetGlanceStorage(defaults: nil), isTesting: true, activityName: "GuidedDemo")
            try? FleetEnergySettings(defaults: sample.store.defaults)
                .save(rateText: "0.15", currency: "USD", locale: Locale(identifier: "en_US_POSIX"))
            await sample.prepare()
        }
        .onDisappear { sandbox?.cleanup() }
    }

    private var sampleSummary: String {
        guard let sandbox else { return "Loading sample miners" }
        let coins = sandbox.store.preferences.dashboardCoins?.map(\.ticker).sorted().joined(separator: ", ") ?? "Automatic"
        return "\(sandbox.store.devices.count) sample miners. Display coins: \(coins)."
    }

    private func header(isWide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Label(dynamicTypeSize.isAccessibilitySize ? "Demo" : "Sample fleet", systemImage: "flask.fill")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .lineLimit(1)
                    .fleetPillPadding()
                    .background(FleetTheme.accent.opacity(0.10), in: Capsule())
                    .accessibilityLabel("Demo, sample miners")
                    .accessibilityIdentifier("tour.sampleBanner")
                    .accessibilityValue(sampleSummary)
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text("Lesson").accessibilityHidden(true)
                    }
                    Text("\(index + 1)/\(steps.count)")
                        .monospacedDigit()
                        .accessibilityIdentifier("tour.progress")
                }
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize()

                Menu {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { offset, item in
                        Button(item.title) { goTo(offset) }
                            .accessibilityIdentifier("tour.jump.\(item.id)")
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "list.bullet")
                        if isWide { Text("Lessons") }
                    }
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .padding(.horizontal, isWide ? 12 : 0)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .fleetDesignedMenu()
                .accessibilityLabel("Jump to a lesson")
                .accessibilityIdentifier("tour.chooser")
            }

            if showsEssentialsWalkthrough {
                HStack(spacing: 4) {
                    ForEach(steps.indices, id: \.self) { lesson in
                        Capsule()
                            .fill(lesson <= index ? FleetTheme.accent : FleetTheme.controlBorder)
                            .frame(height: 4)
                    }
                }
                .accessibilityHidden(true)
            } else {
                ProgressView(value: Double(index + 1), total: Double(steps.count))
                    .tint(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder private var workspace: some View {
        if let sandbox, let coordinator {
            guidedScreen(sandbox, coordinator: coordinator)
        } else {
            ProgressView("Loading the sample fleet…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func guidedScreen(_ sample: FleetGuidedDemoSandbox, coordinator: FleetGlanceCoordinator) -> some View {
        guidedNavigation {
            ScrollViewReader { scroll in
                ZStack {
                screenContent(sample, coordinator: coordinator)
                    .environment(\.fleetGuidedDemo, true)
                    .environment(\.fleetGuidedEssentials, showsEssentialsWalkthrough)
                    .environment(\.fleetGuidedTargetID, targetID(sample))
                    .disabled(true)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlayPreferenceValue(FleetTourAnchorKey.self) { anchors in
                    GeometryReader { geometry in
                        FleetGuidedSpotlight(target: anchors[targetID(sample)].map { geometry[$0] },
                            actionTitle: step.tapTitle ?? "Read the highlighted area",
                            isInteractive: step.tapTitle != nil, action: advance)
                            .disabled(false)
                            .allowsHitTesting(true)
                            .accessibilityHidden(false)
                    }
                }
                .task(id: step.id) {
                    // Let the embedded page lay out its real target before scrolling it into view.
                    do {
                        try await Task.sleep(for: .milliseconds(180))
                        try Task.checkCancellation()
                        if let container = scrollContainer {
                            scroll.scrollTo(container, anchor: .top)
                            try await Task.sleep(for: .milliseconds(180))
                        }
                        scroll.scrollTo(targetID(sample), anchor: .center)
                        try await Task.sleep(for: .milliseconds(180))
                        try Task.checkCancellation()
                        scroll.scrollTo(targetID(sample), anchor: .center)
                    } catch { }
                }
            }
        }
        .id(step.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var scrollContainer: String? {
        switch step.id {
        case "openMiner": "fleet-miners"
        case "previewReport": "guide.reportPreviewRow"
        case "alerts": "guide.notificationCheckRow"
        default: nil
        }
    }

    @ViewBuilder
    private func guidedNavigation<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        #if os(macOS)
        content()
        #else
        NavigationStack { content() }
        #endif
    }

    private func targetID(_ sample: FleetGuidedDemoSandbox) -> String {
        if step.id == "openMiner", let device = sample.store.devices.first {
            return "guide.miner.\(device.id.uuidString)"
        }
        return step.target
    }

    @ViewBuilder
    private func screenContent(_ sample: FleetGuidedDemoSandbox, coordinator: FleetGlanceCoordinator) -> some View {
        switch step.screen {
        case .fleet:
            DashboardView(store: sample.store, insights: sample.insights, coordinator: coordinator, startupReady: false)
        case .miner:
            minerScreenContent(sample)
        case .pools:
            if let device = sample.store.devices.first {
                MinerEssentialsPoolsView(device: device, store: sample.store)
            }
        case .coins:
            FleetCoinSelectionView(preferences: sample.store.preferences, automaticCoins: [.btc, .bch])
        case .settings:
            MonitoringSettingsView(
                store: sample.store,
                coordinator: coordinator,
                onPreviewCelebration: onPreviewCelebration
            )
        case .preferences:
            FleetPreferencesView(
                preferences: sample.store.preferences,
                onPreviewCelebration: onPreviewCelebration
            )
        case .energy:
            FleetEnergyView(store: sample.store)
        case .report:
            FleetReportView(store: sample.store)
        case .pdf:
            pdfScreenContent
        case .notifications:
            MonitoringSettingsView(
                store: sample.store,
                coordinator: coordinator,
                onPreviewCelebration: onPreviewCelebration,
                notificationsExpanded: true
            )
        }

    }

    @ViewBuilder
    private func minerScreenContent(_ sample: FleetGuidedDemoSandbox) -> some View {
        if let device = sample.store.devices.first {
            MinerDetailView(device: device, store: sample.store, insights: sample.insights)
        }
    }

    @ViewBuilder
    private var pdfScreenContent: some View {
        if let pdfData { FleetReportPDFPreview(data: pdfData).fleetTourTarget("guide.pdf") }
    }

    @ViewBuilder
    private func lessonCoach(isWide: Bool, isShort: Bool) -> some View {
        if showsEssentialsWalkthrough {
            essentialsCoach(isWide: isWide, isShort: isShort)
        } else {
            guidedDemoCoach(isWide: isWide)
        }
    }

    private func essentialsCoach(isWide: Bool, isShort: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: essentialsLessonSymbol)
                        .fleetFont(.body, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                }
                lessonHeading(isWide: isWide)
            }

            if dynamicTypeSize.isAccessibilitySize || isShort {
                ViewThatFits(in: .vertical) {
                    instruction
                    ScrollView { instruction }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxHeight: 112)
            } else {
                instruction
            }

            if step.tapTitle != nil {
                tapInstruction
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }

            controls
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetTheme.accent.opacity(0.26)).allowsHitTesting(false) }
        .fixedSize(horizontal: false, vertical: true)
        .padding(isWide ? [] : [.horizontal, .bottom], 10)
    }

    private var essentialsLessonSymbol: String {
        switch step.id {
        case "overview": "gauge.with.dots.needle.50percent"
        case "history": "chart.xyaxis.line"
        case "openMiner": "cpu"
        case "minerSettings": "slider.horizontal.3"
        case "pools": "arrow.triangle.branch"
        default: "rectangle.2.swap"
        }
    }

    private func lessonHeading(isWide: Bool) -> some View {
        Text(step.title)
            .fleetFont(isWide ? .title2 : .title3, weight: .bold)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("tour.step.\(step.id)")
    }

    private var tapInstruction: some View {
        Label("Tap the highlighted control", systemImage: "hand.tap")
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(FleetTheme.accent)
    }

    private func guidedDemoCoach(isWide: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            lessonHeading(isWide: isWide)
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView { instruction }.frame(height: 112)
            } else {
                instruction
            }
            if step.tapTitle != nil {
                tapInstruction
            }
            controls
            Toggle("Don’t show again", isOn: $dontShowAgain)
                .fleetFont(.caption)
                .frame(minHeight: 44)
                .accessibilityIdentifier("tour.dontShowAgain")
            #if os(macOS)
                .toggleStyle(FleetSettingsSwitchStyle())
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetTheme.accent.opacity(0.24)).allowsHitTesting(false) }
        .fixedSize(horizontal: false, vertical: true)
        .tint(FleetTheme.accent)
        .padding(isWide ? [] : [.horizontal, .bottom], 10)
    }

    private var instruction: some View {
        Text(step.instruction)
            .fleetFont(.subheadline)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("tour.instruction")
    }

    private var controls: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        let compactBack = showsEssentialsWalkthrough && !isStacked
        let nextTone: FleetPrimaryButtonStyle.Tone = showsEssentialsWalkthrough && step.tapTitle != nil ? .secondary : .accent
        return layout {
            Button("Back") { goTo(index - 1) }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !compactBack))
                .fixedSize(horizontal: false, vertical: true)
                .disabled(index == 0)
                .accessibilityIdentifier("tour.back")
            Button(isLast ? "Done" : "Next") {
                if isLast { dismiss() } else { advance() }
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: nextTone, size: .compact, fullWidth: true))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(isLast ? "tour.done" : "tour.next")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func advance() {
        guard !isLast else { return }
        goTo(index + 1)
    }

    private func goTo(_ target: Int) {
        guard steps.indices.contains(target), let sandbox else { return }
        let selected = steps[target]
        // Scripted practice changes affect only the throwaway sample preference suite.
        if selected.id == "chooseDGB" { sandbox.store.preferences.dashboardCoins = [.btc, .bch] }
        if selected.id == "coinResult" { sandbox.store.preferences.dashboardCoins = [.btc, .bch, .dgb] }
        if selected.screen == .pdf {
            pdfData = FleetReportPDF.render(FleetReportSnapshot.capture(store: sandbox.store))
        }
        index = target
    }
}
#endif
