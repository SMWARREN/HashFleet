import Foundation
import SwiftCrossUI

#if os(Windows)
import UWP
import WinUI
import WinUIBackend
import WindowsFoundation
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

extension View {
    /// Can also be applied to the native selection control, which owns keyboard focus.
    func fleetMinerContextMenu(_ commands: FleetMinerRowCommands) -> some View {
        #if os(Windows)
        inspect([.onCreate, .afterUpdate]) { (element: WinUI.FrameworkElement) in
            installDesktopMinerContextMenu(commands, on: element)
        }
        #elseif os(macOS)
        inspect([.onCreate, .afterUpdate]) { (element: NSView) in
            installDesktopMinerContextMenu(commands, on: element)
        }
        #endif
    }
}

#if os(Windows)
@MainActor func installDesktopMinerContextMenu(_ commands: FleetMinerRowCommands, on element: WinUI.FrameworkElement) {
    let menu: DesktopMinerMenu
    if let current = element.contextFlyout as? DesktopMinerMenu {
        menu = current
    } else {
        menu = DesktopMinerMenu()
        element.contextFlyout = menu
        if let panel = element as? WinUI.Panel, panel.background == nil {
            // A transparent native surface also accepts context clicks between labels.
            panel.background = WinUI.SolidColorBrush(UWP.Color(a: 0, r: 0, g: 0, b: 0))
        }
    }
    menu.configure(commands)
}

private final class DesktopMinerMenu: WinUI.MenuFlyout {
    private let copy = WinUI.MenuFlyoutItem()
    private let open = WinUI.MenuFlyoutItem()
    private var commands: FleetMinerRowCommands?

    override init() {
        super.init()
        copy.text = FleetMinerRowCommands.copyTitle
        open.text = FleetMinerRowCommands.openTitle
        items.append(copy)

        copy.click.addHandler { [weak self] _, _ in
            guard let address = self?.commands?.address else { return }
            let content = UWP.DataPackage()
            do {
                try content.setText(address)
                UWP.Clipboard.setContent(content)
            } catch {
                // Do not put stale or incomplete contents on the clipboard.
            }
        }
        open.click.addHandler { [weak self] _, _ in
            guard let url = self?.commands?.webInterface else { return }
            // Keep the application responsive when the system opens the browser.
            _ = UWP.Launcher.launchUriAsync(WindowsFoundation.Uri(url.absoluteString))
        }
    }

    func configure(_ newCommands: FleetMinerRowCommands) {
        guard commands != newCommands else { return }
        let previouslyOfferedWeb = commands?.webInterface != nil
        let offersWeb = newCommands.webInterface != nil
        if offersWeb != previouslyOfferedWeb {
            if offersWeb { items.append(open) } else { items.removeAt(1) }
        }
        commands = newCommands
    }
}
#elseif os(macOS)
@MainActor func installDesktopMinerContextMenu(_ commands: FleetMinerRowCommands, on element: NSView) {
    let menu = element.menu as? DesktopMinerMenu ?? DesktopMinerMenu()
    menu.configure(commands)
    element.menu = menu
}

private final class DesktopMinerMenu: NSMenu {
    private var commands: FleetMinerRowCommands?

    func configure(_ newCommands: FleetMinerRowCommands) {
        guard commands != newCommands else { return }
        commands = newCommands
        removeAllItems()
        let copy = NSMenuItem(title: FleetMinerRowCommands.copyTitle, action: #selector(copyAddress(_:)), keyEquivalent: "")
        copy.target = self
        copy.representedObject = newCommands.address
        addItem(copy)
        if let url = newCommands.webInterface {
            let open = NSMenuItem(title: FleetMinerRowCommands.openTitle, action: #selector(openWebInterface(_:)), keyEquivalent: "")
            open.target = self
            open.representedObject = url
            addItem(open)
        }
    }

    @objc private func copyAddress(_ item: NSMenuItem) {
        guard let address = item.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
    }

    @objc private func openWebInterface(_ item: NSMenuItem) {
        guard let url = item.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }
}
#endif
