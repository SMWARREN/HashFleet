import SwiftUI
#if os(macOS)
import AppKit
#endif
import UniformTypeIdentifiers
import HashFleetCore

/// Accessible custom JSON editor view for custom firmware properties.
/// Accepts arbitrary keys and nested JSON, validates format, size, finite numbers, and nonempty objects,
/// preserves unknown keys and integer precision, and hands off the validated UTF-8 JSON text
/// via `onStaged` to the existing PendingMinerWrite review and confirmation flow.
/// All draft state is held strictly in memory. Never executes network operations or merges stock defaults.
struct MinerCustomJSONView: View {
    let device: MinerDevice
    let isDemo: Bool
    let isOffline: Bool
    let onStaged: (String) -> Void

    private enum Feedback {
        case success(String)
        case error(String)
    }

    @State private var draft = MinerCustomJSONDraft()
    @State private var feedback: Feedback?
    @State private var showingFileImporter = false
    @State private var workspaceWidth: CGFloat = 0
    @FocusState private var editorFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    private let editorAnchor = "custom_json.editor"

    private var usesWideWorkspace: Bool {
        FleetLayout.isMac && workspaceWidth >= 720 && !textSize.isAccessibilitySize
    }

    init(
        device: MinerDevice,
        isDemo: Bool = false,
        isOffline: Bool = false,
        initialJSON: String? = nil,
        onStaged: @escaping (String) -> Void
    ) {
        self.device = device
        self.isDemo = isDemo
        self.isOffline = isOffline
        self.onStaged = onStaged
        if let initialJSON {
            _draft = State(initialValue: MinerCustomJSONDraft(rawText: initialJSON))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                masthead
                workspace
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                        if FleetLayout.isMac { workspaceWidth = width }
                    }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .fleetRevealEditingField(editorFocused ? editorAnchor : nil)
        .navigationTitle("Custom JSON")
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Custom JSON")
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .toolbar {
            #if os(iOS)
            if editorFocused {
                ToolbarItem(placement: FleetToolbarLocation.trailing) {
                    Button("Format", action: formatJSON)
                }
            }
            #endif
        }
        .fleetEditingDone(editorFocused, identifier: "custom_json.done") { editorFocused = false }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
            onCompletion: handleFileImport
        )
    }

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Request JSON editor")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .tracking(-0.8)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("custom_json.title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                Text("PATCH /api/system")
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.accent)
                if isDemo {
                    status("Demo · sending locked", symbol: "lock.fill", tint: FleetTheme.secondary)
                } else if isOffline {
                    status("Miner is offline or stale. Settings are read-only.",
                           symbol: "wifi.slash", tint: FleetTheme.warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: "curlybraces")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var workspace: some View {
        let layout = usesWideWorkspace
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 18))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        return layout {
            editorPanel
            actionPanel
                .frame(width: usesWideWorkspace ? 284 : nil, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: FleetLayout.isMac ? 16 : 13, border: FleetTheme.separator, cornerRadius: 18)
    }

    private var editorPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("JSON payload")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("One JSON object · \(MinerCustomJSONDraft.maximumPayloadBytes / 1_024) KiB max")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)

            let shape = RoundedRectangle(cornerRadius: 12)
            TextEditor(text: Binding(get: { draft.rawText }, set: { text in
                draft.rawText = text
                feedback = nil
            }))
            .focused($editorFocused)
            .fleetFont(.subheadline, design: .monospaced)
            .foregroundStyle(FleetTheme.ink)
            .scrollContentBackground(.hidden)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityLabel("Custom JSON payload editor")
            .accessibilityIdentifier(editorAnchor)
            .padding(6)
            .fleetMultilineInputHeight(usesWideWorkspace ? 320 : 220, editing: editorFocused)
            .background(FleetTheme.canvas, in: shape)
            .overlay {
                shape.strokeBorder(editorFocused ? FleetTheme.accent : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            .id(editorAnchor)

            switch feedback {
            case .success(let message):
                status(message, symbol: "checkmark.circle", tint: FleetTheme.positive)
                    .accessibilityIdentifier("custom_json.feedback")
            case .error(let message):
                status(message, symbol: "exclamationmark.triangle", tint: FleetTheme.warning)
                    .accessibilityIdentifier("custom_json.error")
            case nil:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Payload tools")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            let stacked = usesWideWorkspace || textSize.isAccessibilitySize
            let layout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 6))
            layout {
                utility("Format", symbol: "text.alignleft", id: "custom_json.format",
                        hint: "Validates and formats the JSON object.", action: formatJSON)
                utility("Paste", symbol: "doc.on.clipboard", id: "custom_json.paste",
                        hint: "Loads a JSON object from the clipboard.", action: pasteFromClipboard)
                utility("Import", symbol: "arrow.down.doc", id: "custom_json.import_file",
                        hint: "Opens a JSON file.") { showingFileImporter = true }
            }

            Divider().overlay(FleetTheme.separator)
            Text("Only included fields are sent. Review and type APPLY to send the request.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: stageForReview) {
                Label("Review request", systemImage: "hand.raised")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(isOffline && !isDemo)
            .accessibilityHint("Validates the draft and opens it in Endpoint Explorer.")
            .accessibilityIdentifier("custom_json.stage_review")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func utility(
        _ title: String, symbol: String, id: String, hint: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, alignment: usesWideWorkspace || textSize.isAccessibilitySize ? .leading : .center)
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
        .accessibilityHint(hint)
        .accessibilityIdentifier(id)
    }

    private func status(_ message: String, symbol: String, tint: Color) -> some View {
        Label(message, systemImage: symbol)
            .fleetFont(.caption)
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func formatJSON() {
        do {
            try draft.format()
            feedback = .success("Formatted and validated.")
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }

    private func pasteFromClipboard() {
        #if canImport(UIKit)
        let pasteboardString = UIPasteboard.general.string
        #else
        let pasteboardString = NSPasteboard.general.string(forType: .string)
        #endif
        guard let pasteboardString, !pasteboardString.isEmpty else {
            feedback = .error("Clipboard is empty or does not contain text.")
            return
        }
        do {
            try draft.importJSON(pasteboardString)
            feedback = .success("Imported JSON from clipboard.")
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            try draft.importFromFile(url: url)
            feedback = .success("Imported \(url.lastPathComponent).")
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }

    private func stageForReview() {
        feedback = nil
        do {
            let (wireData, _) = try draft.validate()
            guard let json = String(bytes: wireData, encoding: .utf8) else {
                throw MinerToolError.message("The validated request could not be read as UTF-8.")
            }
            editorFocused = false
            onStaged(json)
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }
}

#Preview("Custom JSON editor · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.json-preview")!)
    store.loadDemo()
    return NavigationStack {
        MinerCustomJSONView(
            device: store.devices[0],
            isDemo: true,
            isOffline: false,
            initialJSON: "{\n  \"frequency\": 550\n}"
        ) { _ in }
    }
}
