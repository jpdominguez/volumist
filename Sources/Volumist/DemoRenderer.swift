import AppKit
import AVFoundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// `Volumist --render-demo <file.mp4 | file.gif> [<stills-folder>]`: animates the real interface with sample data.
/// It doesn't touch audio: what it shows is scripted, not a recording. With a folder, it only saves a still per
/// second there.
enum DemoRenderer {
    private struct Scene {
        let id: String
        let duration: Double
        let title: String
        let detail: String
        /// The first visible point of the window, from each time in the scene.
        let top: [(time: Double, y: CGFloat)]
        /// Where the pointer is, in window points. It eases from one to the next.
        let pointer: [(time: Double, x: CGFloat, y: CGFloat)]
        var clicks: [Double] = []
    }

    private static let scenes = [
        Scene(id: "volume", duration: 5, title: "A volume for each app", detail: "From silence to 150%, with a limiter that avoids harsh clipping.",
              top: [(0, 0)], pointer: [(0, 260, 60), (1, 222.5, 153), (1.4, 222.5, 153), (2.5, 288, 153), (2.8, 288, 153), (4.2, 149, 153)]),
        Scene(id: "mute", duration: 2.8, title: "Mute the noisy ones", detail: "One click, and the rest keep playing.",
              top: [(0, 0)], pointer: [(1, 334, 343)], clicks: [1.2]),
        Scene(id: "output", duration: 4.6, title: "Send each app where you want", detail: "The call to your headphones, the music to the speakers.",
              top: [(0, 0)], pointer: [(1, 100, 175), (1.4, 100, 175), (2.5, 130, 249)], clicks: [1.2, 2.8]),
        Scene(id: "call", duration: 8, title: "Calls come first", detail: "When a call starts, the other apps fade down. When it ends, they come back.",
              top: [(0, 122)], pointer: [(1, 250, 400)]),
        Scene(id: "leveling", duration: 4.2, title: "Even out loud and quiet parts", detail: "No more jumping at ads and explosions.",
              top: [(0, 110)], pointer: [(0.8, 334, 167), (1.4, 334, 167), (2.3, 30, 256), (2.8, 30, 256), (3.4, 160, 285)], clicks: [1, 2.6]),
        Scene(id: "equalizer", duration: 7.4, title: "An equalizer for each app", detail: "Start from a preset, or shape the 10 bands and save your own.",
              top: [(0, 110)], pointer: [(0.8, 300, 303), (1.4, 300, 303), (2.2, 260, 353), (2.8, 260, 353), (3.7, 258.5, 355), (4, 258.5, 355),
                                         (5, 258.5, 330), (5.3, 258.5, 330), (5.8, 290, 355), (6, 290, 355), (6.8, 290, 337)],
              clicks: [1, 2.5]),
        Scene(id: "balance", duration: 3.2, title: "Balance left and right", detail: "Also for each app on its own.",
              top: [(0, 110)], pointer: [(1, 201.5, 232), (1.3, 201.5, 232), (2.5, 157, 232)]),
        Scene(id: "second", duration: 4.4, title: "Play on two outputs at once", detail: "The speakers and the monitor, for example.",
              top: [(0, 110)], pointer: [(0.8, 300, 207), (1.4, 300, 207), (2.3, 260, 279)], clicks: [1, 2.6]),
        Scene(id: "remember", duration: 4, title: "A sound for each output", detail: "Volumist remembers how you like each app on your headphones and on the speakers.",
              top: [(0, 110)], pointer: [(1, 30, 279.5), (1.5, 30, 279.5), (2.1, 200, 340)], clicks: [1.2]),
        Scene(id: "outputs", duration: 5, title: "Control every output", detail: "Change its volume or mute it, even on monitors with no volume of their own.",
              top: [(0, 0)], pointer: [(1, 241, 72), (1.3, 241, 72), (2.5, 195.5, 72), (2.7, 195.5, 72), (3.5, 337, 94)], clicks: [3.7]),
        Scene(id: "map", duration: 13, title: "Place apps around you", detail: "With headphones, put the call in front and the music behind.",
              top: [(0, 0), (1.2, 36)],
              pointer: [(0.8, 310, 22), (1.3, 310, 22), (2.3, 104, 453), (2.6, 104, 453), (4, 180, 213), (4.3, 180, 213), (5.2, 32, 453),
                        (5.5, 32, 453), (7, 122, 360), (7.3, 122, 360), (8.2, 32, 453), (8.5, 32, 453), (9.9, 289, 270)],
              clicks: [1]),
        Scene(id: "sounds", duration: 6.4, title: "What made that sound?", detail: "See which apps played something, and mute the culprit.",
              top: [(0, 0), (1.2, 122)], pointer: [(0.8, 310, 22), (1.3, 310, 22), (2.4, 60, 416), (3, 60, 416), (4.2, 330, 482)],
              clicks: [1, 2.7, 4.6]),
        Scene(id: "headphones", duration: 9, title: "Nothing plays out loud", detail: "If your headphones disconnect, the speakers are muted until they return.",
              top: [(0, 162), (2.2, 0)], pointer: [(1, 22, 530), (1.5, 22, 530), (2.1, 60, 555), (2.4, 60, 555), (3.3, 250, 250)], clicks: [1.3]),
        Scene(id: "end", duration: 5, title: "Free and open source", detail: "github.com/jpdominguez/volumist",
              top: [(0, 0)], pointer: [(1, 250, 250)]),
    ]

    private static let starts: [String: Double] = {
        var starts: [String: Double] = [:]
        var time = 0.0
        for scene in scenes {
            starts[scene.id] = time
            time += scene.duration
        }
        return starts
    }()

    private static func eased(_ time: Double, from start: Double, to end: Double) -> Double {
        let x = min(max((time - start) / max(end - start, 0.001), 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    /// Seconds since a scene started. Negative before it.
    private static func since(_ scene: String, _ time: Double) -> Double { time - (starts[scene] ?? 0) }

    private static let pointerPath = scenes.flatMap { scene in
        scene.pointer.map { (time: starts[scene.id]! + $0.time, x: $0.x, y: $0.y) }
    }

    private static func pointer(at time: Double) -> CGPoint {
        var last = pointerPath[0]
        for (index, next) in pointerPath.enumerated() where index > 0 {
            if time < next.time {
                // The first move of a scene starts with it, not when the last one ended.
                let from = max(last.time, scenes.map { starts[$0.id]! }.last { $0 <= next.time } ?? 0)
                let t = eased(time, from: from, to: next.time)
                return CGPoint(x: last.x + (next.x - last.x) * t, y: last.y + (next.y - last.y) * t)
            }
            last = next
        }
        return CGPoint(x: last.x, y: last.y)
    }

    private static let tops = scenes.flatMap { scene in scene.top.map { (time: starts[scene.id]! + $0.time, y: $0.y) } }

    private static func top(at time: Double) -> CGFloat {
        var y = tops[0].y
        for next in tops where time >= next.time { y += (next.y - y) * eased(time, from: next.time, to: next.time + 0.9) }
        return y
    }

    private static let clicks = scenes.flatMap { scene in scene.clicks.map { starts[scene.id]! + $0 } }

    // A real menu can't be captured here, so the dropdowns are drawn to look the same.
    private struct Menu {
        let opens: Double
        let closes: Double
        let origin: CGPoint
        let width: CGFloat
        let titles: [String]
        var frame: CGRect { CGRect(origin: origin, size: CGSize(width: width, height: CGFloat(titles.count) * menuRowHeight + 12)) }
    }
    private static let menuRowHeight: CGFloat = 22
    private static let menus = [
        Menu(opens: starts["output"]! + 1.2, closes: starts["output"]! + 2.8, origin: CGPoint(x: 52, y: 188), width: 200,
             titles: ["System Output (AirPods)", "AirPods", "MacBook Speakers", "Display Audio"]),
        Menu(opens: starts["equalizer"]! + 1, closes: starts["equalizer"]! + 2.5, origin: CGPoint(x: 198, y: 314), width: 150,
             titles: Equalizer.presets.map(\.name)),
        Menu(opens: starts["second"]! + 1, closes: starts["second"]! + 2.6, origin: CGPoint(x: 198, y: 218), width: 150,
             titles: ["No other output", "AirPods", "Display Audio"]),
    ]

    private static func icon(_ path: String) -> NSImage {
        let file = Bundle(path: path)?.object(forInfoDictionaryKey: "CFBundleIconFile") as? String
        let bundled = file.flatMap {
            NSImage(contentsOfFile: "\(path)/Contents/Resources/\(($0 as NSString).deletingPathExtension).icns")
        }
        return bundled ?? NSWorkspace.shared.icon(forFile: path)
    }

    // MARK: - What the window shows

    @MainActor
    private static func update(_ engine: AudioEngine, icons: [String: NSImage], time: Double) {
        let hand = pointer(at: time)
        func after(_ scene: String, _ delay: Double) -> Bool { since(scene, time) >= delay }
        /// The pointer while it drags something, and then where it was dropped.
        func dragged(_ scene: String, _ start: Double, _ end: Double) -> CGPoint? {
            guard after(scene, start) else { return nil }
            return after(scene, end) ? pointer(at: starts[scene]! + end) : hand
        }

        let volume = dragged("volume", 1.2, 4.4).map { (Double($0.x) - 60) / 162.5 } ?? 1
        let output = after("output", 2.8) ? "MacBook Speakers" : nil
        let lowering = eased(since("call", time), from: 1.2, to: 2.4) * (1 - eased(since("call", time), from: 5.8, to: 7))
        let inCall = since("call", time) >= 1.2 && since("call", time) < 5.8
        var equalizer = after("equalizer", 2.5) ? Equalizer.presets[1].gains : Equalizer.flat
        for (band, start, end) in [(7, 3.9, 5.2), (8, 5.9, 7.0)] {
            if let point = dragged("equalizer", start, end) {
                equalizer[band] = (355 - Double(point.y)) / 35 * Equalizer.range.upperBound
            }
        }
        let balance = dragged("balance", 1.2, 2.8).map { (Double($0.x) - 201.5) / 112 } ?? 0

        let map = SoundMap(engine: engine, side: 300)
        func position(_ start: Double, _ end: Double) -> SoundPosition? {
            dragged("map", start, end).flatMap { map.position(at: CGPoint(x: $0.x - 14, y: $0.y - 127)) }
        }

        func app(_ name: String, _ volume: Double, playing: Bool = true) -> AudioApp {
            AudioApp(id: name, name: name, icon: icons[name], isPlaying: playing, volume: volume, isMuted: false,
                     outputUID: nil, outputName: nil, outputMissing: false)
        }
        var spotify = app("Spotify", volume)
        spotify.outputUID = output
        spotify.outputName = output
        spotify.isLowered = inCall
        spotify.balance = balance
        spotify.equalizer = equalizer
        spotify.levelsVolume = after("leveling", 2.6)
        spotify.secondOutputUID = after("second", 2.6) ? "Display Audio" : nil
        spotify.secondOutputName = spotify.secondOutputUID
        spotify.soundOutputName = after("remember", 1.2) ? "MacBook Speakers" : nil
        spotify.position = position(5.4, 7.2)
        var vlc = app("VLC", 0.7)
        vlc.isLowered = inCall
        vlc.isMuted = after("sounds", 4.6)
        vlc.position = position(8.4, 10.1)
        var teams = app("Teams", 1, playing: inCall || after("map", 0))
        teams.neverLower = true
        teams.position = position(2.5, 4.2)
        var discord = app("Discord", 0.8, playing: !after("mute", 1.2))
        discord.isMuted = after("mute", 1.2)
        engine.setPreview(apps: [spotify, vlc, teams, discord], call: inCall ? "Teams" : nil,
                          expanded: after("leveling", 1) && !after("sounds", 0) ? "Spotify" : nil)
        engine.showsMap = after("map", 1) && !after("sounds", 1)

        let isDisconnected = since("headphones", time) >= 3.3 && since("headphones", time) < 6.8
        engine.mutesWithoutHeadphones = after("headphones", 1.3)
        let noon = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1.8e9)).addingTimeInterval(12 * 3600)
        engine.setPreview(sounds: [("Spotify", 0.0, true), ("Teams", 340, false), ("VLC", 610, true), ("Discord", 1935, false)].map {
            RecentSound(id: $0.0, name: $0.0, icon: icons[$0.0], started: noon.addingTimeInterval(-$0.1), isPlaying: $0.2,
                        isMuted: $0.0 == "VLC" ? vlc.isMuted : $0.0 == "Discord")
        }, headphoneMute: isDisconnected ? .init(output: "MacBook Speakers", headphones: "AirPods", headphonesName: "AirPods",
                                                 wereCurrent: true) : nil,
           showsSounds: after("sounds", 2.7) && !after("headphones", 0))

        let speakers = dragged("outputs", 1.2, 2.6).map { (Double($0.x) - 150) / 114 } ?? 0.8
        var outputs = [
            OutputLevel(id: "MacBook Speakers", name: "MacBook Speakers", volume: speakers, isHardware: true,
                        isCurrent: isDisconnected, isMuted: isDisconnected),
            OutputLevel(id: "Display Audio", name: "Display Audio", volume: 1, isHardware: false, isCurrent: false,
                        isMuted: after("outputs", 3.7)),
        ]
        if !isDisconnected {
            outputs.insert(OutputLevel(id: "AirPods", name: "AirPods", volume: 0.6, isHardware: true, isCurrent: true,
                                       isMuted: false), at: 0)
        }
        engine.setPreview(outputs: outputs)

        let duck = 1 - 0.75 * lowering
        let quiet = isDisconnected ? 0 : 1.0
        engine.levels.levels = [
            "Spotify": Float((0.5 + 0.25 * sin(time * 9) * sin(time * 2.3)) * volume * volume * duck * quiet),
            "VLC": Float(vlc.isMuted ? 0 : (0.3 + 0.15 * abs(sin(time * 5.3))) * duck * quiet),
            "Teams": Float(inCall ? 0.35 + 0.3 * abs(sin(time * 3.1)) * abs(sin(time * 7.7)) : 0),
            "Discord": Float(discord.isMuted ? 0 : 0.2 + 0.15 * abs(sin(time * 6.1))),
        ]
    }

    // MARK: - Drawing

    /// The video is 16:9, as players expect. The GIF is narrower, to look larger in the README.
    nonisolated(unsafe) private static var canvas = CGSize(width: 960 * 16 / 9.0, height: 960)
    private static let zoom: CGFloat = 2
    private static var card: CGRect { CGRect(x: canvas.width - 756, y: 20, width: 720, height: 920) }

    /// Draws a frame, in the canvas's size whatever that of the context.
    @MainActor
    private static func draw(_ view: NSView, time: Double, in context: CGContext, plain: Bool) {
        // Enough pixels for the context, which may be larger than the canvas.
        let density = max(zoom * context.ctm.a, 2)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * density),
                                            pixelsHigh: Int(view.bounds.height * density), bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0) else { return }
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let panel = bitmap.cgImage else { return }
        let size = view.bounds.size
        let top = min(max(top(at: time), 0), max(size.height - card.height / zoom, 0))
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: card.minX + x * zoom, y: card.maxY - (y - top) * zoom)
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.restoreGraphicsState() }
        let violet = NSColor(red: 0.42, green: 0.24, blue: 0.95, alpha: 1), blue = NSColor(red: 0.08, green: 0.6, blue: 0.86, alpha: 1)
        if plain { // a GIF has 256 colors, so a gradient would look dirty
            NSColor(red: 0.29, green: 0.36, blue: 0.9, alpha: 1).setFill()
            NSRect(origin: .zero, size: canvas).fill()
        } else {
            NSGradient(starting: violet, ending: blue)?.draw(in: NSRect(origin: .zero, size: canvas), angle: -30)
        }

        let visible = min(card.height, (size.height - top) * zoom)
        let shown = CGRect(x: card.minX, y: card.maxY - visible, width: card.width, height: visible)
        let outline = NSBezierPath(roundedRect: shown, xRadius: 24, yRadius: 24)
        NSGraphicsContext.saveGraphicsState()
        if !plain {
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 30
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.set()
        }
        NSColor(white: 0.93, alpha: 1).setFill()
        outline.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        context.interpolationQuality = .high
        context.draw(panel, in: CGRect(x: card.minX, y: card.maxY - (size.height - top) * zoom,
                                       width: size.width * zoom, height: size.height * zoom))
        NSGraphicsContext.restoreGraphicsState()

        if let menu = menus.first(where: { time >= $0.opens && time < $0.closes }) { draw(menu, time: time, point: point) }

        let hand = pointer(at: time)
        for click in clicks where time >= click && time < click + 0.5 {
            let progress = (time - click) / 0.5
            let center = point(hand.x, hand.y)
            let radius = 10 + 34 * progress
            NSColor.systemBlue.withAlphaComponent(0.55 * (1 - progress)).setStroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                   width: radius * 2, height: radius * 2))
            ring.lineWidth = 5
            ring.stroke()
        }

        let tip = point(hand.x, hand.y)
        let arrow = NSBezierPath()
        for (index, offset) in [(0.0, 0.0), (0, -38), (9, -30), (16, -45), (23, -42), (16, -27), (28, -27)].enumerated() {
            let vertex = NSPoint(x: tip.x + offset.0, y: tip.y + offset.1)
            if index == 0 { arrow.move(to: vertex) } else { arrow.line(to: vertex) }
        }
        arrow.close()
        NSColor.black.setFill()
        NSColor.white.setStroke()
        arrow.lineWidth = 3
        arrow.stroke()
        arrow.fill()

        drawCaption(time: time)
    }

    private static func drawCaption(time: Double) {
        guard let index = scenes.lastIndex(where: { time >= starts[$0.id]! }) else { return }
        let scene = scenes[index]
        let local = time - starts[scene.id]!
        let alpha = eased(local, from: 0, to: 0.35) * (index == scenes.count - 1 ? 1 : 1 - eased(local, from: scene.duration - 0.25, to: scene.duration))
        let left: CGFloat = 70, width = card.minX - 70 - 50

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        func text(_ string: String, _ size: CGFloat, _ weight: NSFont.Weight, _ opacity: Double) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: NSColor.white.withAlphaComponent(opacity), .paragraphStyle: paragraph])
        }
        text("Volumist", 34, .semibold, 0.9).draw(at: NSPoint(x: left, y: canvas.height - 110))
        let title = text(scene.title, 62, .bold, alpha), detail = text(scene.detail, 30, .regular, 0.88 * alpha)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let bounds = NSSize(width: width, height: 600)
        let titleHeight = ceil(title.boundingRect(with: bounds, options: options).height)
        let detailHeight = ceil(detail.boundingRect(with: bounds, options: options).height)
        let bottom = (canvas.height - titleHeight - 24 - detailHeight) / 2
        detail.draw(with: NSRect(x: left, y: bottom, width: width, height: detailHeight), options: options)
        title.draw(with: NSRect(x: left, y: bottom + detailHeight + 24, width: width, height: titleHeight), options: options)
    }

    private static func draw(_ menu: Menu, time: Double, point: (CGFloat, CGFloat) -> CGPoint) {
        let frame = menu.frame
        let origin = point(frame.minX, frame.maxY)
        let rect = NSRect(x: origin.x, y: origin.y, width: frame.width * zoom, height: frame.height * zoom)
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor(white: 0.97, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).fill()
        NSGraphicsContext.restoreGraphicsState()

        let hovered = pointer(at: time)
        for (index, title) in menu.titles.enumerated() {
            let rowTop = frame.minY + 6 + CGFloat(index) * menuRowHeight
            let isHovered = hovered.y >= rowTop && hovered.y < rowTop + menuRowHeight
                && hovered.x >= frame.minX && hovered.x < frame.maxX
            let bottom = point(frame.minX + 5, rowTop + menuRowHeight)
            if isHovered {
                NSColor.systemBlue.setFill()
                NSBezierPath(roundedRect: NSRect(x: bottom.x, y: bottom.y, width: (frame.width - 10) * zoom,
                                                 height: menuRowHeight * zoom), xRadius: 8, yRadius: 8).fill()
            }
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 25), .foregroundColor: isHovered ? NSColor.white : NSColor.black]
            if index == 0 { ("✓" as NSString).draw(at: NSPoint(x: bottom.x + 10, y: bottom.y + 7), withAttributes: attributes) }
            (title as NSString).draw(at: NSPoint(x: bottom.x + 42, y: bottom.y + 7), withAttributes: attributes)
        }
    }

    // MARK: - Files

    @MainActor
    static func render(to path: String, stills: String?) {
        _ = NSApplication.shared
        let icons = ["Spotify": icon("/Applications/Spotify.app"), "VLC": icon("/Applications/VLC.app"),
                     "Teams": icon("/Applications/Microsoft Teams.app"), "Discord": icon("/Applications/Discord.app")]
        let engine = AudioEngine(preview: [], output: "AirPods", call: nil, expanded: nil, previewLevels: [:])
        engine.showsWholeList = true
        let view = NSHostingView(rootView: MixerView(engine: engine).background(Color(nsColor: .windowBackgroundColor)))
        view.appearance = NSAppearance(named: .aqua)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.contentView = view

        func frame(at time: Double, in context: CGContext, plain: Bool) {
            autoreleasepool {
                update(engine, icons: icons, time: time)
                RunLoop.main.run(until: Date().addingTimeInterval(0.002))
                view.setFrameSize(view.fittingSize)
                view.layoutSubtreeIfNeeded()
                draw(view, time: time, in: context, plain: plain)
            }
        }
        func bitmap(scale: CGFloat) -> CGContext {
            let context = CGContext(data: nil, width: Int(canvas.width * scale), height: Int(canvas.height * scale),
                                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            context.scaleBy(x: scale, y: scale)
            return context
        }
        let duration = scenes.reduce(0) { $0 + $1.duration }
        if path.hasSuffix(".gif") { canvas.width = 1440 }

        if let stills {
            let context = bitmap(scale: 0.5)
            for second in stride(from: 0.5, to: duration, by: 1) {
                frame(at: second, in: context, plain: false)
                guard let image = context.makeImage() else { exit(1) }
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: String(format: "%@/%05.1f.png", stills, second)))
            }
            exit(0)
        }
        try? FileManager.default.removeItem(atPath: path)
        let url = URL(fileURLWithPath: path)
        exit((path.hasSuffix(".gif") ? writeGIF(to: url, duration: duration, bitmap: bitmap, frame: frame)
              : writeVideo(to: url, duration: duration, frame: frame)) ? 0 : 1)
    }

    @MainActor
    private static func writeGIF(to url: URL, duration: Double, bitmap: (CGFloat) -> CGContext, frame: (Double, CGContext, Bool) -> Void) -> Bool {
        let fps = 25.0 // GIF delays are in hundredths of a second, so 30 isn't possible
        let times = (0..<Int(duration * fps)).map { Double($0) / fps }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, times.count, nil) else {
            return false
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let context = bitmap(0.75)
        for time in times {
            frame(time, context, true)
            guard let image = context.makeImage() else { return false }
            CGImageDestinationAddImage(destination, image, [kCGImagePropertyGIFDictionary:
                [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary)
        }
        return CGImageDestinationFinalize(destination)
    }

    @MainActor
    private static func writeVideo(to url: URL, duration: Double, frame: (Double, CGContext, Bool) -> Void) -> Bool {
        let fps: Int32 = 60
        let scale: CGFloat = 1.5
        let width = Int((canvas.width * scale).rounded()), height = Int((canvas.height * scale).rounded())
        // AVAssetWriter leaves a second file behind when it optimizes for the network.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let draft = folder.appendingPathComponent("demo.mp4")
        guard let writer = try? AVAssetWriter(outputURL: draft, fileType: .mp4) else { return false }
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, // what every browser plays
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000, AVVideoExpectedSourceFrameRateKey: fps,
                                              AVVideoMaxKeyFrameIntervalDurationKey: 2, // so that seeking is quick
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        for index in 0..<Int(duration * Double(fps)) {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
            var buffer: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
                  let buffer else { return false }
            CVPixelBufferLockBaseAddress(buffer, [])
            guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                              | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            context.scaleBy(x: scale, y: scale)
            frame(Double(index) / Double(fps), context, false)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: fps)) else { return false }
        }
        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        finished.wait()
        return writer.status == .completed && (try? FileManager.default.moveItem(at: draft, to: url)) != nil
    }
}
