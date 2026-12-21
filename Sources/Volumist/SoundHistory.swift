import AppKit

struct RecentSound: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: NSImage?
    var started: Date
    var isPlaying: Bool
    var isMuted = false
}

/// Which apps played something lately, to find out where a sound came from. It lives in memory and
/// knows when an app played, not what.
struct SoundHistory {
    static let limit = 6
    static let gap: TimeInterval = 5 // a shorter pause belongs to the same sound

    /// Newest first.
    private(set) var sounds: [RecentSound] = []
    private var lastPlayed: [String: Date] = [:]

    mutating func update(playing: [AppIdentity], now: Date) {
        let ids = Set(playing.map(\.key))
        for index in sounds.indices { sounds[index].isPlaying = ids.contains(sounds[index].id) }
        for app in playing {
            let isNew = lastPlayed[app.key].map { now.timeIntervalSince($0) > Self.gap } ?? true
            lastPlayed[app.key] = now
            guard isNew else { continue }
            sounds.removeAll { $0.id == app.key }
            sounds.append(RecentSound(id: app.key, name: app.name, icon: app.icon, started: now, isPlaying: true))
        }
        sounds.sort { $0.started == $1.started ? $0.name < $1.name : $0.started > $1.started }
        sounds = Array(sounds.prefix(Self.limit))
        lastPlayed = lastPlayed.filter { ids.contains($0.key) || now.timeIntervalSince($0.value) <= Self.gap }
    }
}
