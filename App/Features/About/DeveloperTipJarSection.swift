import StoreKit
import SwiftUI

/// Section displaying the StoreKit 2 consumable tip jar tiers.
/// Displays localized prices (`product.displayPrice`), handles purchase state,
/// and explains that tips are voluntary with no feature unlock.
struct DeveloperTipJarSection: View {
    @Bindable var service: DeveloperTipJarService
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var receipt: Receipt?

    private struct Receipt {
        let title: String
        let message: String
        let symbol: String
    }

    var body: some View {
        FleetSettingsSection {
            if service.products.isEmpty {
                availabilityRow
            } else {
                #if os(macOS)
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                     minimumColumnWidth: 240, spacing: 10) {
                    ForEach(service.products) { product in
                        tipCard(for: product)
                    }
                }
                #else
                ForEach(service.products) { product in
                    tipRow(for: product)
                }
                #endif
            }
        } header: {
            Label("Developer Tip Jar", systemImage: "heart.circle")
                .labelStyle(.titleAndIcon)
                .fleetFont(.headline)
        } footer: {
            Text("One-time tips through the App Store.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fleetSettingsSectionIdentifier("about.tipjar")
        .task { await loadTipOptions() }
        .onChange(of: service.purchaseState, initial: true) { _, state in
            handleStateChange(state)
        }
        .sheet(isPresented: Binding(
            get: { receipt != nil },
            set: { if !$0 { dismissReceipt() } }
        )) {
            if let receipt {
                FleetAcknowledgementSheet(title: receipt.title, context: "Developer Tip Jar", symbol: receipt.symbol,
                                          message: receipt.message, identifier: "support.tipJar.result")
            }
        }
    }

    #if DEBUG
    static var requestedUITestOutcome: DeveloperTipPurchaseState? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--ui-testing") else { return nil }
        let id = DeveloperTipProduct.small.id
        if arguments.contains("--ui-test-tip-result=success") { return .success(id) }
        if arguments.contains("--ui-test-tip-result=pending") { return .pending(id) }
        if arguments.contains("--ui-test-tip-result=failed") {
            return .failed("The App Store could not complete the tip. Try again later.")
        }
        return nil
    }
    #endif

    private func loadTipOptions() async {
        #if DEBUG
        if let outcome = Self.requestedUITestOutcome {
            guard !service.hasAttemptedLoad else { return }
            service.setTestState(loading: false, error: nil, attempted: true)
            await service.performPurchase(productID: DeveloperTipProduct.small.id) { outcome }
            return
        }
        #endif
        if service.products.isEmpty { await service.loadProducts() }
    }

    private func dismissReceipt() {
        receipt = nil
        service.resetState()
    }

    @ViewBuilder private var availabilityRow: some View {
        if service.isLoadingProducts || !service.hasAttemptedLoad {
            HStack(spacing: 12) {
                ProgressView()
                    .accessibilityHidden(true)
                Text("Loading tip options…")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .accessibilityIdentifier("support.tipJar.loading")
        } else {
            VStack(alignment: .leading, spacing: 10) {
                MonitoringNoteRow(
                    symbol: "exclamationmark.circle", title: "Tip options are currently unavailable",
                    message: service.loadError == nil
                        ? "The App Store did not return tip options. Try again later."
                        : "Check your connection and try again.",
                    tint: FleetTheme.ink
                )
                .accessibilityIdentifier("support.tipJar.unavailable")
                .help(service.loadError ?? "")
                Button {
                    Task { await loadTipOptions() }
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                .accessibilityIdentifier("support.tipJar.retry")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    #if os(macOS)
    private func tipCard(for product: Product) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                tierIcon(for: product)
                Spacer(minLength: 0)
                priceButton(for: product)
            }
            tierDetails(for: product)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
    }
    #else
    private func tipRow(for product: Product) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            HStack(spacing: 12) {
                tierIcon(for: product)
                tierDetails(for: product)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            priceButton(for: product)
        }
    }
    #endif

    private func tierIcon(for product: Product) -> some View {
        Image(systemName: DeveloperTipProduct(rawValue: product.id)?.iconName ?? "heart")
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.accent)
            .frame(width: 38, height: 38)
            .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }

    private func tierDetails(for product: Product) -> some View {
        let tipProduct = DeveloperTipProduct(rawValue: product.id)
        return VStack(alignment: .leading, spacing: 3) {
            Text(product.displayName.isEmpty ? (tipProduct?.defaultTitle ?? "Developer Tip") : product.displayName)
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
            Text(product.description.isEmpty ? (tipProduct?.defaultDescription ?? "") : product.description)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func priceButton(for product: Product) -> some View {
        let isPurchasing = service.purchaseState == .purchasing(product.id)
        return Button {
            Task { await service.purchase(product) }
        } label: {
            if isPurchasing {
                ProgressView().frame(minWidth: 52)
            } else {
                Text(product.displayPrice).monospacedDigit()
            }
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        .disabled(service.isPurchaseInProgress)
        .accessibilityIdentifier("about.tipjar.buy.\(product.id)")
        .accessibilityLabel("Tip \(product.displayPrice)")
    }

    func handleStateChange(_ state: DeveloperTipPurchaseState) {
        switch state {
        case .idle, .purchasing:
            break
        case .success:
            receipt = Receipt(title: "Thank you for the tip",
                              message: "Your tip was received. It helps maintain Hash Fleet and fund open-source development.",
                              symbol: "heart.fill")
        case .pending:
            receipt = Receipt(title: "Tip awaiting approval",
                              message: "The App Store will complete your tip if it’s approved. This can happen with Ask to Buy.",
                              symbol: "clock")
        case .cancelled:
            dismissReceipt()
        case .failed(let message):
            receipt = Receipt(title: "Tip purchase incomplete", message: message, symbol: "exclamationmark.circle")
        }
    }
}
