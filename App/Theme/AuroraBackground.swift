import SwiftUI

/// Slowly drifting ember/magma light pools over the void, with film grain and a vignette.
/// Renders with Canvas inside a TimelineView so it costs almost nothing and pauses with Reduce Motion.
struct AuroraBackground: View {
    var intensity: Double = 1
    var palette: [Color] = [Theme.ember, Theme.magma, Theme.solar, Color(hex: 0x3B1E7A)]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let animate = !(reduceMotion || model.settings.reduceMotion)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animate)) { timeline in
            let t = animate ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.void))
                context.addFilter(.blur(radius: min(size.width, size.height) * 0.12))
                let blobs: [(Double, Double, Double, Double)] = [
                    (0.07, 0.0, 0.55, 0.35), (0.05, 1.7, 0.45, 0.30), (0.04, 3.1, 0.35, 0.28), (0.06, 4.4, 0.5, 0.22)
                ]
                for (index, blob) in blobs.enumerated() {
                    let (speed, phase, radiusFactor, alpha) = blob
                    let x = 0.5 + 0.38 * sin(t * speed + phase)
                    let y = 0.5 + 0.32 * cos(t * speed * 1.3 + phase * 0.7)
                    let radius = max(size.width, size.height) * radiusFactor
                    let rect = CGRect(x: x * size.width - radius / 2, y: y * size.height - radius / 2,
                                      width: radius, height: radius)
                    let color = palette[index % palette.count].opacity(alpha * intensity)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .overlay(GrainOverlay().opacity(0.06).blendMode(.overlay))
        .overlay(
            RadialGradient(colors: [.clear, Theme.void.opacity(0.85)], center: .center,
                           startRadius: 200, endRadius: 900)
        )
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Static film grain generated once into a tiled image.
struct GrainOverlay: View {
    private static let tile: Image = {
        let size = 128
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        var seed: UInt32 = 0x9E3779B9
        for i in stride(from: 0, to: pixels.count, by: 4) {
            seed = seed &* 1664525 &+ 1013904223
            let v = UInt8(truncatingIfNeeded: seed >> 24)
            pixels[i] = v; pixels[i + 1] = v; pixels[i + 2] = v; pixels[i + 3] = 255
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)
        if let provider,
           let cg = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) {
            return Image(decorative: cg, scale: 1)
        }
        return Image(systemName: "circle.fill")
    }()

    var body: some View {
        Rectangle().fill(ImagePaint(image: Self.tile, scale: 1))
            .allowsHitTesting(false)
    }
}
