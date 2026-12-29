#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Keep the original leading artwork separate from the centered app title.
struct FleetHeaderArtwork: View {
    #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
    private let artworkSize: CGFloat = 44
    #else
    private let artworkSize: CGFloat = 34
    #endif
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.colorScheme) private var colorScheme
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Group {
            if let artwork = Bundle.module.url(forResource: colorScheme == .dark ? "HeaderDark" : "HeaderLight",
                                               withExtension: "png") {
                Image(artwork).resizable().desktopDecorativeArtwork()
            }
        }
        .frame(width: Double(artworkSize), height: Double(artworkSize))
        #else
        Image("HashFleetHeader")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: artworkSize, height: artworkSize)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
        #endif
    }
}
