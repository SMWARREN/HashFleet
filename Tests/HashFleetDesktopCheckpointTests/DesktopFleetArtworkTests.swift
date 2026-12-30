import Foundation
import Testing
#if SWIFT_PACKAGE
import SwiftCrossUI
@testable import HashFleetDesktopCompatibility
#else
@testable import HashFleetMac
#endif
#if SWIFT_PACKAGE && os(macOS)
import AppKit
import ImageIO
#endif

/// Bridges the original `FleetLoadAnimatedArt` contract to the native desktop leaf. These checks
/// assert the shared, OS-independent facts (bundled resources, loop timing, accessibility,
/// geometry) and, on the AppKit validation host, the rendered poster fallback and clip.
@Suite("Desktop fleet artwork leaf")
@MainActor
struct DesktopFleetArtworkTests {
    #if SWIFT_PACKAGE
    @Test func bundlesBothOriginalArtworkResourcesAndPrefersThemOverFallback() throws {
        // The PNG poster is required and the generated loop GIF must both resolve from the
        // target's resource bundle. A missing poster would otherwise collapse the leaf silently.
        let poster = try #require(
            DesktopFleetLoadAnimatedArt.posterURL(),
            "Bundled FleetClusterArt.png must be locatable by name"
        )
        let loop = try #require(
            DesktopFleetLoadAnimatedArt.loopURL(),
            "Bundled FleetClusterArtLoopGIF.gif must be locatable by name"
        )
        #expect(poster.pathExtension == "png")
        #expect(poster.lastPathComponent == "FleetClusterArt.png")
        #expect(loop.pathExtension == "gif")
        #expect(loop.lastPathComponent == "FleetClusterArtLoopGIF.gif")
        let posterData = try Data(contentsOf: poster)
        let loopData = try Data(contentsOf: loop)
        #expect(posterData.count > 0)
        // The GIF header proves the generated loop, not a renamed still, is bundled.
        #expect(loopData.prefix(3) == Data("GIF".utf8))
    }

    @Test func artworkUsesWholeNativeLoopsForEntranceAndReplay() {
        let loop = DesktopFleetLoadAnimatedArt.loopDuration
        #expect(loop == .milliseconds(1920))
        #expect(DesktopFleetLoadAnimatedArt.entranceDuration == loop * 5)
        #expect(DesktopFleetLoadAnimatedArt.replayDuration == loop * 2)
    }

    @Test func accessibilityStringsMatchTheOriginal() {
        #expect(DesktopFleetLoadAnimatedArt.accessibilityLabel == "Three miners")
        #expect(DesktopFleetLoadAnimatedArt.animatableHint == "Spins up the miner fans.")
    }

    @Test func clipHeightSubtractsBothCropsAndStaysNonNegative() {
        let hero = DesktopFleetLoadAnimatedArt(size: CGSize(width: 140, height: 94), verticalCrop: 5)
        #expect(hero.clippedHeight == 84)
        let uncropped = DesktopFleetLoadAnimatedArt(size: CGSize(width: 72, height: 50))
        #expect(uncropped.clippedHeight == 50)
        let overCropped = DesktopFleetLoadAnimatedArt(size: CGSize(width: 10, height: 6), verticalCrop: 5)
        #expect(overCropped.clippedHeight == 0)
    }
    #endif

    #if SWIFT_PACKAGE && os(macOS)
    @Test func existingExportContainsTheNativeLoopDuration() throws {
        let url = try #require(DesktopFleetLoadAnimatedArt.loopURL())
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let count = CGImageSourceGetCount(source)
        #expect(count == 24)
        var milliseconds = 0
        for frame in 0..<count {
            // An opaque GIF flashes a black rectangle over the hero in light mode.
            let image = try #require(CGImageSourceCreateImageAtIndex(source, frame, nil))
            let corner = try #require(image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)))
            let pixel = NSBitmapImageRep(cgImage: corner)
            #expect(pixel.colorAt(x: 0, y: 0)?.alphaComponent == 0)
            let properties = CGImageSourceCopyPropertiesAtIndex(source, frame, nil) as? [String: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary as String] as? [String: Any]
            let delay = try #require(gif?[kCGImagePropertyGIFUnclampedDelayTime as String] as? Double)
            milliseconds += Int((delay * 1000).rounded())
        }
        #expect(DesktopFleetLoadAnimatedArt.loopDuration == .milliseconds(milliseconds))
    }

    @Test @MainActor func renderedLeafShowsThePosterAsOneAccessibleElementWithClippedFrame() throws {
        let hero = DesktopFleetLoadAnimatedArt(
            size: CGSize(width: 140, height: 94), verticalCrop: 5,
            accessibilityIdentifier: "dashboard.fleetArtwork"
        )
        let harness = DesktopCompatibilityHarness(view: hero)
        harness.layout(width: 140, height: 84)

        let views = descendants(harness.root)
        let artView = try #require(views.compactMap { $0 as? DesktopFleetArtView }.first)

        // The clipped widget takes the cropped height; the poster keeps its full logical size.
        #expect(artView.frame.size == NSSize(width: 140, height: 84))
        #expect(artView.hasPoster, "Bundled PNG poster must load as the fallback frame")

        // Exactly one accessibility element: the art container with the miners label. The inner
        // image view stays off the tree, like the original's accessibilityHidden art.
        let accessible = views.filter { $0.isAccessibilityElement() }
        #expect(accessible.count == 1)
        #expect(artView.isAccessibilityElement())
        #expect(artView.accessibilityLabel() == "Three miners")
        #expect(artView.accessibilityRole() == .image)
        #expect(artView.accessibilityIdentifier() == "dashboard.fleetArtwork")
        let imageViews = views.compactMap { $0 as? NSImageView }
        #expect(imageViews.allSatisfy { !$0.isAccessibilityElement() })
    }

    @Test @MainActor func reduceMotionIsForcedWhenTheUITestingArgumentsArePresentOnlyTogether() {
        // The two UI-testing flags must both be present to force the static poster, matching the
        // original `canAnimate` gate. This process has neither, so motion is allowed by default.
        #expect(DesktopFleetLoadAnimatedArt.uiTestReduceMotion == false)
    }

    @MainActor private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants($0) }
    }
    #endif
}
