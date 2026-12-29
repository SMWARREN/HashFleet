#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI

/// Load the original decorative asset, without relying on Apple asset catalogs.
struct DesktopBundledArtwork: View {
    let resource: String
    let width: Double
    let height: Double

    var body: some View {
        Group {
            if let url = Bundle.module.url(forResource: resource, withExtension: "png") {
                Image(url).resizable().desktopDecorativeArtwork()
            }
        }
        .frame(width: width, height: height)
    }
}
#endif
