@_spi(Backends) import SwiftCrossUI
import Foundation

#if os(Windows)
import UWP
import WinUI
import WinUIBackend
import WindowsFoundation
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Native OS primitive for the original `FleetLoadAnimatedArt` on the desktop compatibility
/// backend. It is fixed to the `FleetClusterArt` poster and its generated loop, which are the
/// only artwork the real Overview hero mounts, and it preserves the original contract:
///
/// - The same frame geometry whether animating or not, with the identical `verticalCrop`
///   clip, so the card never jumps between states.
/// - The decorative art is one accessibility element with the label "Three miners". When it can
///   animate it also exposes an image+button trait and the hint "Spins up the miner fans.",
///   with a native action that replays a short burst.
/// - Reduce Motion (`UISettings.animationsEnabled` on Windows, Reduce Motion on the AppKit
///   validation host) and `isEnabled == false` keep the static poster.
/// - Like `FleetLoadAnimatedArt`, it plays five full loops on entrance and two on replay.
///   WinUI consumes the original art's bundled GIF export, whose frame timing differs from WebP.
///
/// The bundled PNG poster is always the fallback. If the animated GIF cannot be located or
/// decoded, the static poster is shown with the same geometry and accessibility, exactly like
/// the original's `loopData == nil` branch.
///
/// This type owns no screen, card, or view model; the coordinator mounts it inside the hero.
struct DesktopFleetLoadAnimatedArt: View {
    let size: CGSize
    var verticalCrop: CGFloat = 0
    var isEnabled = true
    var isForcePlaying = false
    var accessibilityIdentifier: String?

    /// The existing GIF export has 24 frames at 80 ms. The Apple WebP remains 48 × 42 ms.
    nonisolated static let loopDuration: Swift.Duration = .milliseconds(1920)
    nonisolated static let entranceDuration = loopDuration * 5
    nonisolated static let replayDuration = loopDuration * 2

    /// The bundled poster/loop names. The dataset/imageset basenames are the resource file names
    /// the desktop target copies (see `Package.swift`).
    nonisolated static let posterResource = "FleetClusterArt"
    nonisolated static let posterExtension = "png"
    nonisolated static let loopResource = "FleetClusterArtLoopGIF"
    nonisolated static let loopExtension = "gif"

    let body = EmptyView()

    init(size: CGSize, verticalCrop: CGFloat = 0, isEnabled: Bool = true,
         isForcePlaying: Bool = false, accessibilityIdentifier: String? = nil) {
        self.size = size
        self.verticalCrop = verticalCrop
        self.isEnabled = isEnabled
        self.isForcePlaying = isForcePlaying
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    /// The clipped frame height, matching `Color.clear.frame(height: size.height - 2 * crop)` in
    /// the original. The poster keeps its full `size`, drawn centered and clipped to this height.
    nonisolated var clippedHeight: CGFloat { max(0, size.height - 2 * verticalCrop) }

    /// Reduce Motion for the UI-testing arguments the original honored, so the two hosts agree on
    /// when the poster must stay still regardless of the OS animation setting.
    nonisolated static var uiTestReduceMotion: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--ui-testing") && arguments.contains("--ui-test-reduce-motion")
    }

    /// Resolves the bundled resource URLs. Prefers the SwiftPM module bundle (desktop target)
    /// and falls back to the main bundle so an app host that copies the files also finds them.
    /// The poster is required; a missing poster yields `nil` and the leaf shows nothing rather
    /// than a wrong-sized placeholder. A missing loop degrades to the static poster.
    nonisolated static func posterURL(in bundle: Bundle = .moduleOrMain) -> URL? {
        bundle.url(forResource: posterResource, withExtension: posterExtension)
    }

    nonisolated static func loopURL(in bundle: Bundle = .moduleOrMain) -> URL? {
        bundle.url(forResource: loopResource, withExtension: loopExtension)
    }

    #if os(Windows)
    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        let canvas = DesktopFleetArtCanvas()
        canvas.configure()
        return AnyWidget(canvas).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        // The art keeps its requested logical frame; the clip only reduces the visible height.
        .leafView(size: ViewSize(size.width, clippedHeight))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        backend.setSize(of: widget, to: layout.size.vector)
        let canvas: DesktopFleetArtCanvas = AnyWidget(widget).into()
        canvas.update(
            fullSize: size, clippedHeight: clippedHeight, verticalCrop: verticalCrop,
            isEnabled: isEnabled && !Self.uiTestReduceMotion, isForcePlaying: isForcePlaying,
            posterURL: Self.posterURL(), loopURL: Self.loopURL(),
            identifier: accessibilityIdentifier
        )
    }
    #elseif os(macOS)
    // The AppKit backend is only used by the offscreen compatibility harness. The shipping Mac
    // app presents the original SwiftUI `FleetLoadAnimatedArt`; this mirrors its geometry,
    // poster fallback, and accessibility so the shared tests can measure the real contract.
    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        AnyWidget(DesktopFleetArtView()).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        .leafView(size: ViewSize(size.width, clippedHeight))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        backend.setSize(of: widget, to: layout.size.vector)
        let view: DesktopFleetArtView = AnyWidget(widget).into()
        view.update(
            fullSize: size, clippedHeight: clippedHeight,
            canAnimate: isEnabled && !Self.uiTestReduceMotion,
            posterURL: Self.posterURL(), loopURL: Self.loopURL(),
            identifier: accessibilityIdentifier
        )
    }
    #endif

    /// Accessibility strings, shared by both hosts and the tests.
    nonisolated static let accessibilityLabel = "Three miners"
    nonisolated static let animatableHint = "Spins up the miner fans."
}

extension Bundle {
    /// The SwiftPM resource bundle for the desktop target when present, otherwise the main bundle.
    nonisolated static var moduleOrMain: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }
}

#if os(Windows)
/// Native WinUI playback surface. A pinned `BitmapImage` drives the animated GIF with
/// `autoPlay`/`play()`/`stop()`; the poster `Image` underneath is the static fallback and keeps
/// the frame filled when motion is off or the GIF is unavailable. A `RectangleGeometry` clip
/// reproduces the original vertical crop. The only automation element is the poster when still,
/// or a native replay button with pointer, keyboard, and UIA Invoke support.
@MainActor
private final class DesktopFleetArtCanvas: WinUI.Canvas {
    private let poster = WinUI.Image()
    private let animated = WinUI.Image()
    private let replayButton = WinUI.Button()
    private var bitmap: WinUI.BitmapImage?
    private let settings = UWP.UISettings()
    private let artClip = WinUI.RectangleGeometry()
    private var stopTask: Task<Void, Never>?
    // Overview is remounted on navigation. Keep one decoded PNG on the UI thread
    // so a returning card can draw immediately, without sharing GIF playback state.
    private static var cachedPoster: (url: URL, image: WinUI.BitmapImage)?
    private var posterTask: Task<Void, Never>?
    private var loopTask: Task<Void, Never>?
    private var posterResource: URL?
    private var loopResource: URL?
    private var isEnabled = false
    private var isForcePlaying = false
    private var hasRunEntrance = false

    func configure() {
        for image in [poster, animated] {
            image.stretch = .uniform
            image.isHitTestVisible = false
            children.append(image)
        }
        let clear = WinUI.SolidColorBrush(UWP.Color(a: 0, r: 0, g: 0, b: 0))
        replayButton.background = clear
        replayButton.padding = .init()
        replayButton.borderThickness = .init()
        replayButton.useSystemFocusVisuals = true
        if let resources = replayButton.resources {
            for state in ["PointerOver", "Pressed", "Disabled"] {
                _ = resources.insert("ButtonBackground\(state)", clear)
                _ = resources.insert("ButtonBorderBrush\(state)", clear)
            }
        }
        children.append(replayButton)
        animated.opacity = 0
        clip = artClip
        AutomationProperties.setAccessibilityView(self, .raw)
        AutomationProperties.setAccessibilityView(animated, .raw)
        for element in [poster, replayButton] {
            AutomationProperties.setName(element, DesktopFleetLoadAnimatedArt.accessibilityLabel)
        }
        AutomationProperties.setHelpText(replayButton, DesktopFleetLoadAnimatedArt.animatableHint)
        _ = replayButton.click.addHandler { [weak self] _, _ in
            self?.startBurst(DesktopFleetLoadAnimatedArt.replayDuration)
        }
        _ = loaded.addHandler { [weak self] _, _ in self?.applyPlaybackState() }
        _ = unloaded.addHandler { [weak self] _, _ in
            self?.hasRunEntrance = false
            self?.stopAnimation()
        }
        updateAccessibility()
    }

    private var canAnimate: Bool { isEnabled && settings.animationsEnabled && bitmap?.isAnimatedBitmap == true }

    func update(fullSize: CGSize, clippedHeight: CGFloat, verticalCrop: CGFloat,
                isEnabled: Bool, isForcePlaying: Bool,
                posterURL: URL?, loopURL: URL?, identifier: String?) {
        let wasForced = self.isForcePlaying
        self.isEnabled = isEnabled
        self.isForcePlaying = isForcePlaying
        if wasForced && !isForcePlaying { stopAnimation() }

        width = fullSize.width
        height = clippedHeight
        // Both images fill the full logical frame, drawn centered and clipped to the crop.
        for image in [poster, animated] {
            image.width = fullSize.width
            image.height = fullSize.height
            Canvas.setLeft(image, 0)
            Canvas.setTop(image, -verticalCrop)
        }
        replayButton.width = fullSize.width
        replayButton.height = clippedHeight
        artClip.rect = WindowsFoundation.Rect(
            x: 0, y: 0, width: Float(fullSize.width), height: Float(clippedHeight)
        )

        if posterResource != posterURL {
            posterTask?.cancel()
            posterResource = posterURL
            if let cached = Self.cachedPoster, cached.url == posterURL {
                poster.source = cached.image
            } else {
                poster.source = nil
                if let posterURL {
                    posterTask = Task { [weak self] in
                        guard let image = await Self.decode(posterURL), !Task.isCancelled else { return }
                        Self.cachedPoster = (posterURL, image)
                        self?.poster.source = image
                    }
                }
            }
        }
        prepareLoop(loopURL)
        AutomationProperties.setAutomationId(poster, identifier ?? "")
        AutomationProperties.setAutomationId(replayButton, identifier ?? "")
        applyPlaybackState()
    }

    private func prepareLoop(_ loopURL: URL?) {
        guard loopResource != loopURL else { return }
        loopResource = loopURL
        loopTask?.cancel()
        stopAnimation()
        animated.source = nil
        bitmap = nil
        hasRunEntrance = false
        guard let loopURL else { return }
        loopTask = Task { [weak self] in
            guard let image = await Self.decode(loopURL), !Task.isCancelled, let self else { return }
            self.bitmap = image
            self.animated.source = image
            self.applyPlaybackState()
        }
    }

    private static func decode(_ url: URL) async -> WinUI.BitmapImage? {
        guard url.isFileURL else { return nil }
        do {
            // Use the on-disk bundle stream. XAML's URI handling is not required to accept a
            // file: URI pointing at SwiftPM's resource bundle in an unpackaged executable.
            let path = url.path.replacingOccurrences(of: "/", with: "\\")
            let absolutePath = path.hasPrefix("\\") && path.dropFirst().dropFirst().first == ":"
                ? String(path.dropFirst()) : path
            guard let file = try await UWP.StorageFile.getFileFromPathAsync(absolutePath).get(),
                  let stream = try await file.openReadAsync().get() else { return nil }
            let image = WinUI.BitmapImage()
            image.autoPlay = false
            try await image.setSourceAsync(stream).get()
            return image
        } catch {
            return nil
        }
    }

    private func updateAccessibility() {
        let allowsReplay = canAnimate
        replayButton.visibility = allowsReplay ? .visible : .collapsed
        replayButton.isTabStop = allowsReplay
        AutomationProperties.setAccessibilityView(replayButton, allowsReplay ? .content : .raw)
        AutomationProperties.setAccessibilityView(poster, allowsReplay ? .raw : .content)
    }

    private func applyPlaybackState() {
        updateAccessibility()
        guard isLoaded, canAnimate else {
            stopAnimation()
            return
        }
        if isForcePlaying {
            stopTask?.cancel()
            stopTask = nil
            if bitmap?.isPlaying != true { startAnimation() }
        } else if !hasRunEntrance {
            hasRunEntrance = true
            startBurst(DesktopFleetLoadAnimatedArt.entranceDuration)
        }
    }

    private func startBurst(_ duration: Swift.Duration) {
        guard isLoaded, canAnimate else { return }
        stopTask?.cancel()
        if bitmap?.isPlaying != true { startAnimation() }
        guard !isForcePlaying else { return }
        stopTask = Task { [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.stopAnimation()
        }
    }

    private func startAnimation() {
        guard let bitmap else { return }
        do {
            try bitmap.play()
            animated.opacity = 1
        } catch {
            stopAnimation()
        }
    }

    private func stopAnimation() {
        stopTask?.cancel()
        stopTask = nil
        if bitmap?.isPlaying == true { try? bitmap?.stop() }
        animated.opacity = 0
    }
}
#elseif os(macOS)
/// Offscreen AppKit stand-in for the compatibility harness. It is not the shipping Mac renderer;
/// it only reproduces the geometry, static poster fallback, and accessibility contract the shared
/// tests assert. It loads the bundled PNG poster and exposes a single accessibility element.
final class DesktopFleetArtView: NSView {
    private let imageView = NSImageView()
    private var loadedPosterURL: URL?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.setAccessibilityElement(false)
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    private(set) var canAnimate = false

    func update(fullSize: CGSize, clippedHeight: CGFloat, canAnimate: Bool,
                posterURL: URL?, loopURL: URL?, identifier: String?) {
        self.canAnimate = canAnimate
        // The poster fills the full logical frame, centered vertically; the view clips to the crop.
        let originY = (clippedHeight - fullSize.height) / 2
        imageView.frame = NSRect(x: 0, y: originY, width: fullSize.width, height: fullSize.height)

        if loadedPosterURL != posterURL {
            loadedPosterURL = posterURL
            imageView.image = posterURL.flatMap { NSImage(contentsOf: $0) }
        }

        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(DesktopFleetLoadAnimatedArt.accessibilityLabel)
        if canAnimate {
            setAccessibilityHelp(DesktopFleetLoadAnimatedArt.animatableHint)
        } else {
            setAccessibilityHelp(nil)
        }
        if let identifier { setAccessibilityIdentifier(identifier) }
    }

    /// Whether the bundled poster resolved and is being shown. Used by the shared test to verify
    /// the fallback path locates the resource.
    var hasPoster: Bool { imageView.image != nil }
}
#endif
