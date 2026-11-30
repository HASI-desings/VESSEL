import AppKit
import SwiftUI
import VesselCore

/// Loads covers off the main thread and caches decoded images.
@MainActor
final class CoverCache {
    static let shared = CoverCache()
    private let cache = NSCache<NSString, NSImage>()

    func image(at path: String) -> NSImage? {
        cache.object(forKey: path as NSString)
    }

    func load(_ path: String) async -> NSImage? {
        if let cached = image(at: path) { return cached }
        // Read bytes off the main thread (Data is Sendable); build the image on the main actor.
        let data = await Task.detached(priority: .utility) { () -> Data? in
            try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe)
        }.value
        let loaded = data.flatMap { NSImage(data: $0) }
        if let loaded { cache.setObject(loaded, forKey: path as NSString) }
        return loaded
    }

    func invalidate(_ path: String) {
        cache.removeObject(forKey: path as NSString)
    }
}

/// The 2:3 poster for a game: real artwork when available, otherwise a generated
/// typographic poster in a palette derived from the game's name.
struct CoverArtView: View {
    let game: Game
    var cornerRadius: CGFloat = Theme.cardRadius
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                GeneratedPoster(title: game.name)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: game.coverImagePath) {
            guard let path = game.coverImagePath else { image = nil; return }
            let loaded = await CoverCache.shared.load(path)
            withAnimation(.easeOut(duration: 0.3)) { image = loaded }
        }
    }
}

struct GeneratedPoster: View {
    let title: String

    var body: some View {
        let (accent, mid, deep) = PosterPalette.palette(for: title)
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [mid, deep], startPoint: .top, endPoint: .bottom)
                // Light shaft
                Ellipse()
                    .fill(RadialGradient(colors: [accent.opacity(0.85), accent.opacity(0)], center: .center,
                                         startRadius: 0, endRadius: geo.size.width * 0.7))
                    .frame(width: geo.size.width * 1.4, height: geo.size.width * 1.1)
                    .offset(x: -geo.size.width * 0.2, y: -geo.size.height * 0.55)
                    .blur(radius: 10)
                // Horizon lines
                VStack(spacing: geo.size.height * 0.025) {
                    ForEach(0..<7, id: \.self) { i in
                        Rectangle().fill(accent.opacity(0.07 + Double(i) * 0.025)).frame(height: 1)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, geo.size.height * 0.33)
                // Giant initials watermark
                Text(initials)
                    .font(.system(size: geo.size.width * 0.62, weight: .black).width(.compressed))
                    .foregroundStyle(accent.opacity(0.14))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: geo.size.width * 0.06, y: -geo.size.height * 0.02)
                // Title
                VStack(alignment: .leading, spacing: 6) {
                    Rectangle().fill(accent).frame(width: 26, height: 3)
                    Text(title.uppercased())
                        .font(.system(size: max(13, geo.size.width * 0.1), weight: .black).width(.condensed))
                        .foregroundStyle(Theme.bone)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                }
                .padding(geo.size.width * 0.09)
            }
        }
    }

    private var initials: String {
        let words = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let letters = words.prefix(2).compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "V" : letters.uppercased()
    }
}
