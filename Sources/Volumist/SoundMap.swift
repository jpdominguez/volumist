import SwiftUI

/// Where an app sounds from, with the listener at (0, 0). x grows to the right and y to the front,
/// and the edge of the map is at a distance of 1.
struct SoundPosition: Codable, Equatable {
    static let nearest = 0.25 // closer than this would be inside the head

    var x: Double
    var y: Double

    /// Keeps it on the map and out of the head.
    init(x: Double, y: Double) {
        let distance = (x * x + y * y).squareRoot()
        guard distance > 0 else { (self.x, self.y) = (0, Self.nearest); return }
        let scale = min(max(distance, Self.nearest), 1) / distance
        (self.x, self.y) = (x * scale, y * scale)
    }

    var description: String {
        let side = x > 0.2 ? "right" : x < -0.2 ? "left" : nil
        let depth = y > 0.2 ? "in front" : y < -0.2 ? "behind" : nil
        return [depth, side.map { "to the \($0)" }].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The listener seen from above, with the apps around. Apps in the tray below sound as usual.
struct SoundMap: View {
    static let width: CGFloat = 332
    static let slot: CGFloat = 36
    static let columns = 9

    @ObservedObject var engine: AudioEngine
    let side: CGFloat // diameter of the map

    private var center: CGPoint { CGPoint(x: Self.width / 2, y: side / 2) }
    private var radius: CGFloat { side / 2 - 22 }
    private var tray: [AudioApp] { engine.apps.filter { $0.position == nil } }

    static func trayHeight(apps: Int) -> CGFloat { CGFloat(max((apps - 1) / columns + 1, 1)) * slot }

    static func height(side: CGFloat, apps: Int) -> CGFloat { side + 8 + trayHeight(apps: apps) }

    /// Nil in the tray, where the app returns to normal.
    func position(at point: CGPoint) -> SoundPosition? {
        guard point.y < side + 4 else { return nil }
        return SoundPosition(x: (point.x - center.x) / radius, y: (center.y - point.y) / radius)
    }

    func point(of app: AudioApp) -> CGPoint {
        if let position = app.position {
            return CGPoint(x: center.x + position.x * radius, y: center.y - position.y * radius)
        }
        let index = tray.firstIndex { $0.id == app.id } ?? 0
        return CGPoint(x: (CGFloat(index % Self.columns) + 0.5) * Self.slot,
                       y: side + 8 + (CGFloat(index / Self.columns) + 0.5) * Self.slot)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                background
                ForEach(engine.apps) { app in icon(app) }
            }
            .frame(width: Self.width, height: Self.height(side: side, apps: tray.count), alignment: .topLeading)
            .coordinateSpace(name: "map")
            Text("Drag an app to where you want to hear it, or back to the tray to return it to normal. Works best with headphones.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var background: some View {
        ZStack {
            Circle().fill(.quaternary.opacity(0.5)).frame(width: side, height: side).position(center)
            ForEach([0.4, 0.7, 1.0], id: \.self) { ring in
                Circle().stroke(.quaternary).frame(width: radius * 2 * ring, height: radius * 2 * ring).position(center)
            }
            Text("Front").font(.caption2).foregroundStyle(.secondary).position(x: center.x, y: 10)
            Text("Behind").font(.caption2).foregroundStyle(.secondary).position(x: center.x, y: side - 10)
            Head().fill(.secondary).frame(width: 34, height: 34).position(center)
            RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.5))
                .frame(width: Self.width, height: Self.trayHeight(apps: tray.count))
                .position(x: Self.width / 2, y: side + 8 + Self.trayHeight(apps: tray.count) / 2)
        }
        .accessibilityHidden(true)
    }

    private func icon(_ app: AudioApp) -> some View {
        Group {
            if let icon = app.icon {
                Image(nsImage: icon).resizable()
            } else {
                Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: 28, height: 28)
        .opacity(app.isPlaying && !app.isMuted ? 1 : 0.5)
        .contentShape(Rectangle())
        .help(app.name)
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("map")).onChanged {
            engine.setPosition(position(at: $0.location), for: app.id)
        })
        .accessibilityElement()
        .accessibilityLabel(app.name)
        .accessibilityValue(app.position?.description ?? "Normal")
        .accessibilityAction(named: "Place in Front") { engine.setPosition(SoundPosition(x: 0, y: 0.6), for: app.id) }
        .accessibilityAction(named: "Place Behind") { engine.setPosition(SoundPosition(x: 0, y: -0.6), for: app.id) }
        .accessibilityAction(named: "Place on the Left") { engine.setPosition(SoundPosition(x: -0.6, y: 0), for: app.id) }
        .accessibilityAction(named: "Place on the Right") { engine.setPosition(SoundPosition(x: 0.6, y: 0), for: app.id) }
        .accessibilityAction(named: "Return to Normal") { engine.setPosition(nil, for: app.id) }
        .position(point(of: app))
    }
}

/// A head from above, looking up.
private struct Head: Shape {
    func path(in rect: CGRect) -> Path {
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height,
                   width: width * rect.width, height: height * rect.height)
        }
        var path = Path(ellipseIn: box(0.14, 0.14, 0.72, 0.8))
        path.addEllipse(in: box(0.02, 0.42, 0.14, 0.26))
        path.addEllipse(in: box(0.84, 0.42, 0.14, 0.26))
        let nose = box(0.38, 0, 0.24, 0.2)
        path.move(to: CGPoint(x: nose.midX, y: nose.minY))
        path.addLine(to: CGPoint(x: nose.maxX, y: nose.maxY))
        path.addLine(to: CGPoint(x: nose.minX, y: nose.maxY))
        path.closeSubpath()
        return path
    }
}
