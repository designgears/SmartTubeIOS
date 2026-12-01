import AVFoundation
import Foundation
import SmartTubeIOSCore
import os

private let lowLatencyLog = Logger(subsystem: "com.void.smarttube.app", category: "LowLatencyHLS")

// MARK: - LowLatencyHLSLoader

/// Plays an Amazon IVS live stream (Kick) closer to live: its playlists load through this
/// resource loader, which lists the segments being encoded (`#EXT-X-PREFETCH`) as ordinary
/// ones (`hlsPromotingPrefetchSegments`). Segments themselves load directly. Keep the loader
/// alive as long as the asset (the asset holds it weakly).
final class LowLatencyHLSLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    static let scheme = "lowlatencyhls"

    private let userAgent: String
    private let lock = NSLock()
    private var tasks: [ObjectIdentifier: URLSessionDataTask] = [:]

    init(userAgent: String) {
        self.userAgent = userAgent
    }

    /// An asset for `url` (a master playlist) with this loader in front of its playlists.
    func asset(for url: URL) -> AVURLAsset? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = Self.scheme
        guard let routed = parts.url else { return nil }
        let asset = AVURLAsset(url: routed)
        asset.resourceLoader.setDelegate(self, queue: .global(qos: .userInitiated))
        return asset
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard let routed = loadingRequest.request.url,
            var parts = URLComponents(url: routed, resolvingAgainstBaseURL: false), parts.scheme == Self.scheme
        else { return false }
        parts.scheme = "https"
        guard let url = parts.url else { return false }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let key = ObjectIdentifier(loadingRequest)
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            self?.lock.withLock { _ = self?.tasks.removeValue(forKey: key) }
            guard error == nil, let data, let http = response as? HTTPURLResponse, http.statusCode < 400,
                let text = String(bytes: data, encoding: .utf8)
            else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                lowLatencyLog.error("playlist failed: HTTP \(status) \(error?.localizedDescription ?? "")")
                loadingRequest.finishLoading(with: error ?? URLError(.badServerResponse))
                return
            }
            let rewritten =
                text.contains("#EXT-X-STREAM-INF")
                ? hlsRoutingPlaylists(text, through: Self.scheme, baseURL: url)
                : hlsPromotingPrefetchSegments(text, baseURL: url)
            let body = Data(rewritten.utf8)
            if let info = loadingRequest.contentInformationRequest {
                info.contentType = "public.m3u-playlist"
                info.contentLength = Int64(body.count)
                info.isByteRangeAccessSupported = false
            }
            loadingRequest.dataRequest?.respond(with: body)
            loadingRequest.finishLoading()
        }
        lock.withLock { tasks[key] = task }
        task.resume()
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        let task = lock.withLock { tasks.removeValue(forKey: ObjectIdentifier(loadingRequest)) }
        task?.cancel()
    }
}
