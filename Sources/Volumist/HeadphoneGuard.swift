import Foundation

/// Mutes the output that takes over when headphones disconnect, so that nothing plays out loud,
/// and unmutes it when they return.
struct HeadphoneGuard {
    enum Action: Equatable { case mute(String), unmute(String) }

    struct Muted: Equatable {
        let output: String
        let headphones: String
        let headphonesName: String
        /// They were the Mac's output, and not just the output of some app.
        let wereCurrent: Bool
    }

    private struct Use {
        let name: String
        let isCurrent: Bool
        let date: Date
    }

    /// macOS may change the output a moment before or after the headphones leave the device list.
    private static let margin: TimeInterval = 5

    private(set) var muted: Muted?
    private var uses: [String: Use] = [:]
    private var usedLast = Set<String>()
    private var lost: (uid: String, use: Use, date: Date)?

    /// - Parameters:
    ///   - headphones: the connected ones, UID to name.
    ///   - inUse: outputs something plays on, plus the Mac's own.
    ///   - current: the Mac's output, or nil if it isn't connected.
    mutating func update(isEnabled: Bool, headphones: [String: String], inUse: Set<String>, current: String?,
                         isMuted: (String) -> Bool, now: Date) -> Action? {
        guard isEnabled else {
            let output = muted.map(\.output)
            self = HeadphoneGuard()
            return output.flatMap { isMuted($0) ? .unmute($0) : nil }
        }
        if lost == nil, let (uid, use) = uses.first(where: { uid, use in
            headphones[uid] == nil && (usedLast.contains(uid) || now.timeIntervalSince(use.date) < Self.margin)
        }) {
            lost = (uid, use, now)
        }
        uses = uses.filter { headphones[$0.key] != nil }
        usedLast = inUse.filter { headphones[$0] != nil }
        for uid in usedLast { uses[uid] = Use(name: headphones[uid] ?? "", isCurrent: uid == current, date: now) }

        if let muted {
            if !isMuted(muted.output) {
                self.muted = nil // the user wanted to hear it
            } else if headphones[muted.headphones] != nil, !muted.wereCurrent || current == muted.headphones {
                self.muted = nil
                return .unmute(muted.output)
            }
        }

        guard let gone = lost else { return nil }
        if headphones[gone.uid] != nil || now.timeIntervalSince(gone.date) > Self.margin {
            lost = nil
            return nil
        }
        guard let current else { return nil } // macOS hasn't chosen another one yet
        lost = nil
        guard headphones[current] == nil, !isMuted(current) else { return nil }
        muted = Muted(output: current, headphones: gone.uid, headphonesName: gone.use.name, wereCurrent: gone.use.isCurrent)
        return .mute(current)
    }
}
