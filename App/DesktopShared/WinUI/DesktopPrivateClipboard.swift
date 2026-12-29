#if HASHFLEET_DESKTOP_ADAPTER && os(Windows)
import HashFleetWindowsFileDialog

@MainActor
func copyDesktopPrivateText(_ value: String) -> Bool {
    let units = Array(value.utf16.prefix(1025))
    return units.withUnsafeBufferPointer { HFDesktopCopyPrivateText($0.baseAddress, $0.count) == 1 }
}
#endif
