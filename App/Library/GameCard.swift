import SwiftUI
import VesselCore

/// Library tile. Hovering tilts the card in 3D toward the pointer, slides the artwork and title
/// on separate parallax planes and sweeps a specular glare across the surface.
struct GameCard: View {
    let game: Game
    let isRunning: Bool
    let namespace: Namespace.ID
    var isSource: Bool = true
    let onOpen: () -> Void
    let onPlay: () -> Void

    @State private var hover: CGPoint?
    @State private var size: CGSize = CGSize(width: 200, height: 300)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tilt: (x: Double, y: Double) {
        guard let hover, !reduceMotion, size.width > 0 else { return (0, 0) }
        let nx = (hover.x / size.width) - 0.5
        let ny = (hover.y / size.height) - 0.5
        return (Double(-ny) * 14, Double(nx) * 14)
    }

    var body: some View {
        let isHovering = hover != nil
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottom) {
                CoverArtView(game: game)
                    .scaleEffect(isHovering ? 1.12 : 1.0)
                    .offset(x: CGFloat(tilt.y) * -0.9, y: CGFloat(tilt.x) * 0.9)
                    .matchedGeometryEffect(id: "cover-\(game.id)", in: namespace, isSource: isSource)

                // Glare that follows the pointer
                if let hover {
                    RadialGradient(colors: [Color.white.opacity(0.28), .clear], center: .init(x: hover.x / max(size.width, 1),
                                                                                             y: hover.y / max(size.height, 1)),
                                   startRadius: 0, endRadius: size.width * 0.9)
                        .blendMode(.screen)
                        .allowsHitTesting(false)
                }

                // Bottom scrim with quick play
                LinearGradient(colors: [.clear, Theme.void.opacity(0.92)], startPoint: .center, endPoint: .bottom)
                    .opacity(isHovering ? 1 : 0)

                HStack {
                    if isRunning {
                        Pill(text: "Running", symbol: "dot.radiowaves.left.and.right", color: Theme.ion)
                    } else {
                        Button(action: onPlay) {
                            Label("Play", systemImage: "play.fill")
                        }
                        .buttonStyle(EmberButtonStyle())
                        .accessibilityIdentifier("library.card.play")
                    }
                    Spacer()
                }
                .padding(12)
                .offset(x: CGFloat(tilt.y) * 0.6, y: CGFloat(tilt.x) * -0.6)
                .opacity(isHovering || isRunning ? 1 : 0)

                VStack {
                    HStack {
                        AntiCheatBadge(ids: game.antiCheat, compact: true)
                        Spacer()
                        if game.isFavorite {
                            Image(systemName: "star.fill").foregroundStyle(Theme.solar).shadow(radius: 4)
                        }
                    }
                    Spacer()
                }
                .padding(10)
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(isHovering ? AnyShapeStyle(Theme.emberGradient) : AnyShapeStyle(Theme.hairline),
                                  lineWidth: isHovering ? 1.5 : 1)
            )
            .background(GeometryReader { geo in
                Color.clear.onAppear { size = geo.size }.onChange(of: geo.size) { _, new in size = new }
            })
            .rotation3DEffect(.degrees(tilt.x), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(tilt.y), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .shadow(color: (isHovering ? Theme.ember : .black).opacity(isHovering ? 0.35 : 0.5),
                    radius: isHovering ? 28 : 12, y: isHovering ? 18 : 8)
            .scaleEffect(isHovering ? 1.035 : 1)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.8)) { hover = location }
                case .ended:
                    withAnimation(Theme.spring) { hover = nil }
                }
            }
            .onTapGesture(perform: onOpen)

            VStack(alignment: .leading, spacing: 3) {
                Text(game.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.bone)
                    .lineLimit(1)
                Text(game.lastPlayed.map { "Played \($0.formatted(.relative(presentation: .named)))" } ?? game.source.label)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.smoke)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .zIndex(isHovering ? 1 : 0)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(game.name)
    }
}
