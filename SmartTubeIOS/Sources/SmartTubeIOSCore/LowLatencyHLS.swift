import Foundation

// MARK: - Low-latency HLS (Amazon IVS: Kick, Twitch)
//
// IVS publishes a segment only once it's complete, and its playlist already trails real time
// by a few seconds. The two segments being encoded right now are listed as
// `#EXT-X-PREFETCH:<url>`: they can be fetched as they're produced. IVS's own players do,
// and run a few seconds behind live; AVPlayer ignores the tag and starts three segments
// further back. Listing them as ordinary segments moves the live edge forward by about two
// segments (~8 s on Kick).

/// A media playlist with each `#EXT-X-PREFETCH` segment listed as an ordinary one (the
/// duration of the last complete segment), every segment URI made absolute against
/// `baseURL`. A playlist without prefetch lines only has its URIs made absolute.
public func hlsPromotingPrefetchSegments(_ playlist: String, baseURL: URL) -> String {
    var lastDuration = "4.0"
    var promoted = false
    var output: [String] = []
    for line in playlist.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#EXTINF:") {
            let value = trimmed.dropFirst("#EXTINF:".count).split(separator: ",").first.map(String.init)
            if let value, Double(value) != nil { lastDuration = value }
            output.append(line)
        } else if trimmed.hasPrefix("#EXT-X-PREFETCH:") {
            // Only the segment being encoded now: the next one hasn't started, and a request
            // that sends nothing for seconds is one AVPlayer gives up on.
            guard !promoted else { continue }
            promoted = true
            let uri = String(trimmed.dropFirst("#EXT-X-PREFETCH:".count))
            output.append("#EXTINF:\(lastDuration),")
            output.append(hlsAbsoluteURI(uri, baseURL: baseURL))
        } else if !trimmed.isEmpty, !trimmed.hasPrefix("#") {
            output.append(hlsAbsoluteURI(trimmed, baseURL: baseURL))
        } else {
            output.append(line)
        }
    }
    return output.joined(separator: "\n")
}

/// A multivariant playlist whose variant and rendition playlists load through `scheme` (so
/// a resource loader sees them), resolved against `baseURL`.
public func hlsRoutingPlaylists(_ multivariant: String, through scheme: String, baseURL: URL) -> String {
    func routed(_ uri: String) -> String {
        guard var parts = URLComponents(string: hlsAbsoluteURI(uri, baseURL: baseURL)) else { return uri }
        parts.scheme = scheme
        return parts.string ?? uri
    }
    return multivariant.components(separatedBy: "\n").map { line in
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty, !trimmed.hasPrefix("#") { return routed(trimmed) }
        guard trimmed.hasPrefix("#EXT-X-MEDIA:"),
            let start = trimmed.range(of: "URI=\""),
            let end = trimmed[start.upperBound...].firstIndex(of: "\"")
        else { return line }
        let uri = String(trimmed[start.upperBound..<end])
        return trimmed.replacingCharacters(in: start.upperBound..<end, with: routed(uri))
    }.joined(separator: "\n")
}

private func hlsAbsoluteURI(_ uri: String, baseURL: URL) -> String {
    URL(string: uri, relativeTo: baseURL)?.absoluteString ?? uri
}
