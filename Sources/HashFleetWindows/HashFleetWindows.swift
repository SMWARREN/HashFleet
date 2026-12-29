import Foundation
import HashFleetDesktopCompatibility
import SwiftCrossUI
import WinUIBackend

@main
struct HashFleetWindows: App {
    let backend = WinUIBackend(urlSchemes: nil)

    var body: some Scene {
        WindowGroup(launch.windowTitle) {
            launchContent
        }
        .defaultSize(width: 1280, height: 912)
    }

    // Keep the existing offline default until the native workspace passes acceptance.
    private var launch: DesktopWorkspaceLaunch { .init(arguments: ProcessInfo.processInfo.arguments) }

    @ViewBuilder private var launchContent: some View {
        switch launch {
        case .workspace:
            DesktopFleetWorkspace(appearanceOverride: appearance)
        case .preview:
            DesktopFleetPreview(appearanceOverride: appearance)
        case .addMinerFixture:
            #if DEBUG
            DesktopFleetWorkspace(addMinerAcceptance: appearance)
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        case .selectedMinerFixture:
            #if DEBUG
            DesktopFleetWorkspace(selectedMinerAcceptance: appearance)
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        case .welcomeFixture:
            #if DEBUG
            DesktopFleetWorkspace(welcomeAcceptance: appearance)
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        case .readingsFixture:
            #if DEBUG
            DesktopFleetWorkspace(readingsAcceptance: appearance)
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        case .fileWorkflowsFixture:
            #if DEBUG
            DesktopFleetWorkspace(fileWorkflowsAcceptance: appearance)
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        case .originalMinerLab:
            #if DEBUG
            if let workspace = DesktopFleetWorkspace(originalMinerLab: ProcessInfo.processInfo.environment,
                                                     appearanceOverride: appearance) {
                workspace
            } else {
                Text("Original miner lab configuration refused")
            }
            #else
            DesktopFleetPreview(appearanceOverride: appearance)
            #endif
        }
    }

    private var appearance: ColorScheme? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--light") { return .light }
        if arguments.contains("--dark") { return .dark }
        return nil
    }
}
