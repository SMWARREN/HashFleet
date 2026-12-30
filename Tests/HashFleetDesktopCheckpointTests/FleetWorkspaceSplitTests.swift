#if os(macOS)
import AppKit
import AppKitBackend
@_spi(Backends) import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetWorkspaceSplitTests {
    @Test func retiringAnOffscreenHarnessReleasesItsMountedViewGraph() {
        weak var retainedToken: LifetimeToken?
        autoreleasepool {
            let token = LifetimeToken()
            retainedToken = token
            let harness = DesktopCompatibilityHarness(view: LifetimeView(token: token))
            harness.layout(width: 500)
            #expect(textFields(in: harness.root).contains("Lifetime fixture"))
        }
        #expect(retainedToken == nil)
    }

    private final class LifetimeToken {}

    private struct LifetimeView: View {
        let token: LifetimeToken
        var body: some View { Text("Lifetime fixture") }
    }

    @Test func visibilityBindingResizesTheSameTwoNativePanes() throws {
        var visibility: FleetWorkspaceVisibility = .all
        let binding = Binding(get: { visibility }, set: { visibility = $0 })
        let view = FleetWorkspaceSplit(columnVisibility: binding) {
            Text("Network information")
        } detail: {
            GeometryReader { proxy in Text("Detail width \(Int(proxy.size.width))") }
        }
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 1280)
        let panes = try #require(split(in: harness.root))
        let sidebarContent = try #require(panes.sidebar.subviews.first)
        let detailContent = try #require(panes.detail.subviews.first)
        #expect(!panes.sidebar.isHidden && !panes.divider.isHidden)
        #expect(panes.sidebar.frame.width == 300)
        #expect(panes.divider.frame.minX == 300 && panes.divider.frame.width == 1)
        #expect(panes.detail.frame.minX == 301 && panes.detail.frame.width == 979)
        #expect(textFields(in: panes.sidebar).contains("Network information"))
        #expect(textFields(in: panes.detail).contains("Detail width 979"))

        binding.wrappedValue = .detailOnly
        harness.layout(width: 1280)
        #expect(panes.sidebar.isHidden && panes.divider.isHidden)
        #expect(panes.detail.frame.minX == 0 && panes.detail.frame.width == 1280)
        #expect(textFields(in: panes.detail).contains("Detail width 1280"))

        binding.wrappedValue = .all
        harness.layout(width: 1280)
        #expect(!panes.sidebar.isHidden && !panes.divider.isHidden)
        #expect(panes.detail.frame.minX == 301 && panes.detail.frame.width == 979)
        #expect(panes.sidebar.subviews.first === sidebarContent)
        #expect(panes.detail.subviews.first === detailContent)
        #expect(textFields(in: panes.detail).contains("Detail width 979"))
        #expect(!harness.window.isVisible)
    }

    @Test func sidebarWidthClampsAndNarrowsBeforeTheDetailClips() throws {
        var requestedWidth = 100.0
        let binding = Binding(get: { requestedWidth }, set: { requestedWidth = $0 })
        let view = DesktopSplitContainer(
            isSidebarVisible: true, sidebarWidth: binding, sidebar: Text("Sidebar"),
            detail: Color.clear.frame(minWidth: 450, maxWidth: .infinity)
        )
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 1280)
        let panes = try #require(split(in: harness.root))
        #expect(panes.sidebar.frame.width == 260 && panes.detail.frame.width == 1019)

        binding.wrappedValue = 900
        harness.layout(width: 1280)
        #expect(panes.sidebar.frame.width == 400 && panes.detail.frame.width == 879)

        harness.layout(width: 780)
        #expect(panes.sidebar.frame.width == 329 && panes.detail.frame.width == 450)
        #expect(panes.detail.frame.maxX == 780)
        #expect(binding.wrappedValue == 900, "A small window should not overwrite the preferred width")

        harness.layout(width: 700)
        #expect(panes.sidebar.frame.width == 260 && panes.detail.frame.width == 450)
        #expect(panes.detail.frame.maxX == 711, "The layout requests both panes' minimums")

        harness.layout(width: 1280)
        #expect(panes.sidebar.frame.width == 400 && panes.detail.frame.width == 879)
    }

    private func split(in view: NSView) -> (sidebar: NSView, detail: NSView, divider: NSView)? {
        let children = view.subviews
        if children.count == 3 { return (children[0], children[1], children[2]) }
        guard children.count == 1 else { return nil }
        return split(in: children[0])
    }

    private func textFields(in view: NSView) -> [String] {
        if let text = view as? NSTextField { return [text.stringValue] }
        return view.subviews.flatMap { textFields(in: $0) }
    }
}

@MainActor
final class DesktopCompatibilityHarness<Content: View> {
    let window: NSCustomWindow
    let root: NSView
    private let backend: AppKitBackend
    private let graph: ViewGraph<Content>
    private let container: NSView
    private let environment: EnvironmentValues
    private let followsContentResize: Bool

    init(view: Content, followsContentResize: Bool = false) {
        let backend = AppKitBackend()
        self.backend = backend
        self.followsContentResize = followsContentResize
        (window, environment, graph, root, container) = autoreleasepool {
            let window = NSCustomWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
            var environment = EnvironmentValues(backend: backend)
            environment.window = window
            let graph = ViewGraph(for: view, backend: backend, environment: environment)
            let root: NSView = graph.rootNode.widget.into()
            let container = backend.createContainer()
            backend.insert(root, into: container, at: 0)
            backend.setChild(ofWindow: window, to: container)
            return (window, environment, graph, root, container)
        }
    }

    isolated deinit {
        // The graph's first commit installs a handler that strongly captures that graph on
        // this fixture's backend. Retire it so prior tests don't keep their graphs alive.
        autoreleasepool {
            backend.setIncomingURLHandler(to: { _ in })
        }
    }

    func layout(width: Double, height: Double? = 500, textScale: Double = 1, view: Content? = nil,
                probeMinimum: Bool = false) {
        // The test runner does not drive normal window events. Drain AppKit temporaries per
        // render instead of making a later async endpoint assertion absorb their cleanup.
        autoreleasepool {
            var environment = environment.with(\.desktopTextScale, textScale)
            if followsContentResize {
                // Unlike the real window, the offscreen graph has no root resize handler by default.
                environment.onResize = { [weak self] _ in
                    self?.layout(width: width, height: height, textScale: textScale, probeMinimum: probeMinimum)
                }
            }
            if probeMinimum {
                // WindowReference measures the minimum independently before committing the real viewport.
                _ = graph.computeLayout(with: view, proposedSize: .zero, environment: environment)
            }
            let size = graph.computeLayout(with: view, proposedSize: .init(width, height), environment: environment).size
            graph.commit()
            backend.setPosition(ofChildAt: 0, in: container, to: .zero)
            window.setContentSize(NSSize(width: size.width, height: size.height))
            container.layoutSubtreeIfNeeded()
        }
    }

    /// Follow the mounted graph because AppKit can queue a sheet on an offscreen parent.
    func sheetContent(containing identifier: String) -> NSView? {
        ErasedViewGraphNode(wrapping: graph.rootNode).transform(with: FindSheetContent(identifier: identifier))
    }

    private struct FindSheetContent: ErasedViewGraphNodeTransformer {
        let identifier: String

        func transform<V: View, Backend: BaseAppBackend>(node: ViewGraphNode<V, Backend>) -> NSView? {
            let widget: NSView = AnyWidget(node.widget).into()
            if widget.accessibilityIdentifier() == identifier, let sheet = widget.window as? NSCustomSheet {
                return sheet.contentView
            }
            for child in node.children.erasedNodes {
                if let content = child.transform(with: self) { return content }
            }
            return nil
        }
    }
}
#endif
