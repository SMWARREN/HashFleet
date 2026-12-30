#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif

/// Keep the same preferred and fallback compositions on both desktop backends.
/// The fallback is chosen by measuring the preferred content, not by device or window width.
struct FleetHorizontalFit<Preferred: View, Fallback: View>: View {
    let preferred: Preferred
    let fallback: Fallback

    init(@ViewBuilder _ preferred: () -> Preferred, @ViewBuilder fallback: () -> Fallback) {
        self.preferred = preferred()
        self.fallback = fallback()
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        HorizontalFitChildren(
            preferred: AnyViewGraphNode(for: preferred, backend: backend, environment: environment),
            fallback: AnyViewGraphNode(for: fallback, backend: backend, environment: environment)
        )
    }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        backend.createContainer()
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let storage = children.requiring(HorizontalFitChildren<Preferred, Fallback>.self)
        let ideal = storage.preferred.computeLayout(
            with: preferred, proposedSize: ProposedViewSize(nil, proposedSize.height), environment: environment
        )
        let available = proposedSize.width.flatMap { $0.isFinite ? max(0, $0.rounded(.down)) : nil }
        storage.usePreferred = available.map { ideal.size.width.rounded(.up) <= $0 } ?? true
        let chosen = if storage.usePreferred {
            storage.preferred.computeLayout(with: preferred, proposedSize: proposedSize, environment: environment)
        } else {
            storage.fallback.computeLayout(with: fallback, proposedSize: proposedSize, environment: environment)
        }
        return ViewLayoutResult(size: chosen.size, childResults: [chosen],
                                participateInStackLayoutsWhenEmpty: chosen.participateInStackLayoutsWhenEmpty)
            .with(\.isNeverFocusable, chosen.isNeverFocusable)
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        let storage = children.requiring(HorizontalFitChildren<Preferred, Fallback>.self)
        if storage.mountedPreferred != storage.usePreferred {
            if storage.mountedPreferred != nil { backend.remove(childAt: 0, from: widget) }
            let next = storage.usePreferred ? storage.preferred.widget : storage.fallback.widget
            backend.insert(next.into(), into: widget, at: 0)
            storage.mountedPreferred = storage.usePreferred
        }
        // Only the chosen branch participates in accessibility, input or drawing.
        if storage.usePreferred { _ = storage.preferred.commit() } else { _ = storage.fallback.commit() }
        backend.setPosition(ofChildAt: 0, in: widget, to: .zero)
        backend.setSize(of: widget, to: layout.size.vector)
    }
    #else
    var body: some View {
        ViewThatFits(in: .horizontal) {
            preferred
            fallback
        }
    }
    #endif
}

#if HASHFLEET_DESKTOP_ADAPTER
@MainActor
private final class HorizontalFitChildren<Preferred: View, Fallback: View>: ViewGraphNodeChildren {
    let preferred: AnyViewGraphNode<Preferred>
    let fallback: AnyViewGraphNode<Fallback>
    var usePreferred = true
    var mountedPreferred: Bool?

    var widgets: [AnyWidget] { [preferred.widget, fallback.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: preferred), .init(wrapping: fallback)] }

    init(preferred: AnyViewGraphNode<Preferred>, fallback: AnyViewGraphNode<Fallback>) {
        self.preferred = preferred
        self.fallback = fallback
    }
}
#endif
