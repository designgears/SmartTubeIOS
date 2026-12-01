import Foundation

// MARK: - LiveDelay

/// How far behind the live edge a live stream plays (Settings › Playback › Live Delay).
///
/// Automatic leaves it to the player: three segments (18 s on Kick, 15 s on YouTube).
/// Lowest is one segment, as close as HLS can play: the newest segment is still being
/// published, so anything closer leaves nothing to play and the player stalls and falls
/// back further than Automatic (measured on Apple TV in x86sim: Kick at 0–1 s and YouTube
/// at 2 s ended 30 s behind). The stream's own delay (encoding, the CDN) comes on top.
public enum LiveDelay: Int, Codable, CaseIterable, Sendable {
    /// What a new install (or settings saved before this existed) uses. Measured on Apple TV
    /// (x86sim): 9.2 s behind real time on Kick and 17.8 s on YouTube, against 18 s and
    /// 23.5 s on Automatic, with no stalls over two minutes.
    public static let standard = LiveDelay.lowest

    case automatic = -1
    /// One segment behind the edge, whatever the stream's segment length.
    case lowest = 0
    case seconds6 = 6
    case seconds10 = 10
    case seconds15 = 15
    case seconds20 = 20
    case seconds30 = 30
    case seconds45 = 45
    case seconds60 = 60

    /// The fixed offset from the live edge; nil for Automatic and Lowest, which depend on the
    /// stream (`offset(holdBack:)`).
    public var seconds: TimeInterval? {
        rawValue > 0 ? TimeInterval(rawValue) : nil
    }

    /// The offset to set before the stream has loaded, when its segment length isn't known
    /// yet: the value itself for a fixed delay, a typical segment (Kick's 6 s) for Lowest.
    /// The player replaces it when it reads the playlist, but it starts loading near it, so
    /// playback starts seconds sooner than from the player's own three segments back.
    public var startingOffset: TimeInterval? {
        switch self {
        case .automatic: nil
        case .lowest: 6
        default: seconds
        }
    }

    /// The offset to play at for a stream whose player holds back `holdBack` seconds (three
    /// segments); nil for Automatic (the player's own). Never under one segment.
    public func offset(holdBack: TimeInterval) -> TimeInterval? {
        guard self != .automatic, holdBack.isFinite, holdBack > 0 else { return nil }
        let segment = holdBack / 3
        return max(seconds ?? segment, segment)
    }

    public var title: String {
        switch self {
        case .automatic: "Automatic"
        case .lowest: "Lowest"
        default: "\(rawValue) s"
        }
    }
}
