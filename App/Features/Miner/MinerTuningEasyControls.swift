#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import class WinUI.AutomationProperties
import class WinUI.FrameworkElement
import class WinUI.TextBox
#elseif os(macOS)
import AppKit
#endif
#else
import SwiftUI
#endif

/// Direct draft entry. Leaving a field or dismissing its keyboard stages a value, never a write.
struct MinerTuningEasyControls: View {
    let title: String
    let field: MinerTuningEasyField
    @Binding var setpoint: Double
    let isBeyondReference: Bool
    let isRestricted: Bool
    let isEnabled: Bool
    let accessibilityPrefix: String
    let valueIdentifier: String
    var resetGeneration = 0
    #if HASHFLEET_DESKTOP_ADAPTER
    var editsLocked = false
    @Environment(\.desktopTextScale) private var textScale
    #else
    var sessionFocus: FocusState<MinerTuningEasyField?>.Binding?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var inputWidth = 96
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 22
    @ScaledMetric(relativeTo: .caption) private var unitColumnWidth = 30
    @FocusState private var standaloneFocus: MinerTuningEasyField?

    private var focus: FocusState<MinerTuningEasyField?>.Binding { sessionFocus ?? $standaloneFocus }
    private var isFocused: Bool { focus.wrappedValue == field }
    #endif
    var onValidityChanged: (Bool) -> Void = { _ in }
    @State private var input = MinerTuningEasyInputState()

    private var warningColor: Color { isRestricted || isBeyondReference ? .red : FleetTheme.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isEnabled {
                inputRow
                Text("Draft: \(MinerTuningDraft.numericText(setpoint)) \(field.unit)")
                    .fleetOverviewID(valueIdentifier)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .fleetFont(.caption)
                    #else
                    .fleetFont(.caption, design: .rounded)
                    .monospacedDigit()
                    #endif
                    .fleetOverviewInk(warningColor)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                fieldLabel
                Text("Not reported")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID(valueIdentifier)
                Text("A current reading is needed to edit.")
                    .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            if isRestricted || isBeyondReference {
                Text(isRestricted ? "Device limit" : "Over reference")
                    .fleetFont(.caption).fleetOverviewInk(FleetTheme.warning)
            }
            #else
            if isRestricted {
                Label("Device limit", systemImage: "lock.shield.fill")
                    .fleetFont(.caption).foregroundStyle(.red)
            } else if isBeyondReference {
                Label("Over reference", systemImage: "exclamationmark.triangle.fill")
                    .fleetFont(.caption).foregroundStyle(.red)
            }
            #endif
            if let error = input.error {
                Text(error)
                    .fleetOverviewID("\(accessibilityPrefix).customError")
                    .fleetFont(.caption).fleetOverviewInk(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.vertical, 7)
        #if HASHFLEET_DESKTOP_ADAPTER
        .onAppear { resetInput() }
        .onChange(of: resetGeneration) { resetInput() }
        .onChange(of: isEnabled) { resetInput() }
        .onChange(of: setpoint) { input.receive(value: isEnabled ? setpoint : nil, isFocused: false) }
        #else
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(accessibilityPrefix).easyControls")
        .onAppear { resetInput() }
        .onChange(of: resetGeneration) { _, _ in resetInput() }
        .onChange(of: isEnabled) { _, _ in resetInput() }
        .onChange(of: setpoint) { _, value in
            input.receive(value: isEnabled ? value : nil, isFocused: isFocused)
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { commitInput() }
        }
        #endif
    }

    private var fieldLabel: some View {
        HStack(spacing: 10) {
            #if !HASHFLEET_DESKTOP_ADAPTER
            Image(systemName: field == .frequency ? "gauge.with.dots.needle.67percent" : "bolt")
                .foregroundStyle(FleetTheme.accent)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            #endif
            Text(title).fleetOverviewInk(FleetTheme.ink)
        }
        .fleetFont(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var inputRow: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 10) {
            fieldLabel
            Spacer(minLength: 0)
            inputField.frame(minWidth: 100, idealWidth: 160, maxWidth: 210)
            Text(field.unit).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
        }
        #else
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            fieldLabel
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
                .layoutPriority(1)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: 6) {
                inputField
                    .frame(
                        minWidth: dynamicTypeSize.isAccessibilitySize ? nil : 58,
                        idealWidth: dynamicTypeSize.isAccessibilitySize ? nil : inputWidth,
                        maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : inputWidth
                    )
                    .id(field)
                Text(field.unit)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(width: unitColumnWidth, alignment: .leading)
            }
        }
        #endif
    }

    private var inputField: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let label = "\(title) in \(field.unit)"
        let id = "\(accessibilityPrefix).customInput"
        return compatibleInput(label: label, id: id)
        #else
        TextField("Enter \(field.unit)", text: Binding(get: { input.text }, set: editInput))
            .fleetFont(.title3, weight: .semibold, design: .rounded)
            .foregroundStyle(FleetTheme.accent)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .monospacedDigit()
            .focused(focus, equals: field)
            #if !os(macOS)
            .keyboardType(field == .frequency ? .decimalPad : .numberPad)
            #endif
            .onSubmit { if isFocused { focus.wrappedValue = nil } }
            .accessibilityLabel("\(title) in \(field.unit)")
            .accessibilityHint("Stages the draft when you finish editing. Nothing is sent until you review and confirm Apply.")
            .accessibilityIdentifier("\(accessibilityPrefix).customInput")
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private func compatibleInput(label: String, id: String) -> some View {
        TextField("Enter \(field.unit)", text: Binding(get: { input.text }, set: editInput))
            #if os(Windows)
            .inspect(.onCreate) { (element: FrameworkElement) in
                guard let box = element as? TextBox else { return }
                AutomationProperties.setName(box, label)
                AutomationProperties.setAutomationId(box, id)
                box.isSpellCheckEnabled = false
            }
            #elseif os(macOS)
            .inspect(.onCreate) { (box: NSTextField) in
                box.setAccessibilityLabel(label)
                box.setAccessibilityIdentifier(id)
            }
            #endif
            .frame(minHeight: 36)
            .disabled(editsLocked)
    }
    #endif

    private func editInput(_ text: String) {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard isEnabled, !editsLocked else { return }
        #endif
        input.edit(text, field: field)
        #if os(macOS) || HASHFLEET_DESKTOP_ADAPTER
        // Desktop fields can keep focus when Review is pressed. Stage valid typing immediately.
        if let value = input.stageWhileEditing(field: field), value != setpoint { setpoint = value }
        #endif
        onValidityChanged(input.error == nil)
    }

    private func resetInput() {
        input.reset(value: isEnabled ? setpoint : nil)
        #if !HASHFLEET_DESKTOP_ADAPTER
        if isFocused { focus.wrappedValue = nil }
        #endif
        onValidityChanged(true)
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private func commitInput() {
        guard isEnabled else { return }
        if let value = input.commit(field: field) {
            setpoint = value
        } else if input.error == nil {
            input.receive(value: setpoint, isFocused: false)
        }
        onValidityChanged(input.error == nil)
    }
    #endif
}
