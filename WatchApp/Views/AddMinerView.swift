import HashFleetWatchCore
import SwiftUI

/// Manual setup on the Watch. Validation lives in `WatchFleetStore.addMiner`; this view only surfaces its result.
struct AddMinerView: View {
    let store: WatchFleetStore

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                TextField("192.168.1.50", text: $address)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Local address")
                    .accessibilityHint("Enter the miner’s local IP address or hostname.")
                    .accessibilityIdentifier("watch.add.address")
                    .privacySensitive()
                    .listRowBackground(WatchFleetCardBackground())

                TextField("Name (optional)", text: $name)
                    .accessibilityIdentifier("watch.add.name")
                    .privacySensitive()
                    .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.hashPanel))

                if let errorMessage {
                    validationMessage(errorMessage)
                }

                Button("Add miner", systemImage: "plus", action: save)
                    .buttonStyle(WatchAddMinerButtonStyle())
                    .disabled(trimmedAddress.isEmpty)
                    .accessibilityIdentifier("watch.add.save")
                    .listRowBackground(Color.clear)
            } header: {
                Text("Local address")
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Same Wi-Fi")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.hashGold)
                    Text("Connect your Watch to the miner’s network. Use the IP or .local name shown on the miner.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.hashPanel))
            }
        }
        .navigationTitle("Add miner")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: address) { _, _ in errorMessage = nil }
        .onChange(of: name) { _, _ in errorMessage = nil }
    }

    private func validationMessage(_ message: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityHidden(true)
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
            Text(message).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Color.hashCaution)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
        .accessibilityIdentifier("watch.add.error")
        .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.hashPanel))
    }

    private var trimmedAddress: String {
        address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? trimmedAddress : trimmedName
        do {
            try store.addMiner(name: finalName, address: trimmedAddress)
            errorMessage = nil
            dismiss()
            Task { await store.refresh() }
        } catch WatchMinerValidationError.notLocalAddress {
            errorMessage = "Use a local IP address or a .local name."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WatchAddMinerButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Color.black : Color.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isEnabled ? Color.hashGold : Color.hashPanel, in: Capsule())
            .overlay {
                if !isEnabled {
                    Capsule()
                        .strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
