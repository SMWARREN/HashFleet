#if os(Windows)
import UWP
import WindowsFoundation

/// Lets layout respond to the OS setting. WinUI still scales its own TextBlocks.
@MainActor
final class DesktopTextScaleObserver {
    private let settings = UWP.UISettings()
    private let update: @MainActor (Double) -> Void
    private var registration: EventCleanup?

    var currentScale: Double { settings.textScaleFactor }

    init(update: @escaping @MainActor (Double) -> Void) {
        self.update = update
        // The WinRT delegate lacks isolation annotations and can be called off the UI thread.
        // Make only the signal Sendable. Read UISettings and update layout on the main actor.
        registration = settings.textScaleFactorChanged.addHandler { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.update(self.currentScale)
            }
        }
    }

    isolated deinit { registration?.dispose() }
}
#endif
