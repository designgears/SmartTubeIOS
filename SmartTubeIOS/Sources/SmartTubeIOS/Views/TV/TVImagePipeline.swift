#if os(tvOS)
import ImageIO
import SmartTubeIOSCore
import SwiftUI
import UIKit

// MARK: - TVImagePipeline
//
// Thumbnail loading for the tvOS UI. Replaces AsyncImage, which has no memory cache
// (rows re-download and re-fade every time they scroll back in) and decodes full-size
// images on the main thread while rendering (scroll hitches, ~3.7 MB per 1280×720 thumb).
//
// - Downloads go through a URLSession with a disk URLCache.
// - Images are downsampled off the main thread with ImageIO to the pixel size they are
//   displayed at, and decoded up front (kCGImageSourceShouldCacheImmediately).
// - Decoded images live in a cost-limited NSCache, so revisited rows render instantly.
// - Concurrent requests for the same image share one download.

/// Decoded image wrapper so it can cross isolation domains (CGImage is immutable).
final class TVDecodedImage: @unchecked Sendable {
    let image: UIImage
    init(_ image: UIImage) { self.image = image }
}

enum TVImagePipeline {
    nonisolated(unsafe) private static let memory: NSCache<NSString, TVDecodedImage> = {
        let cache = NSCache<NSString, TVDecodedImage>()
        cache.totalCostLimit = 96 * 1024 * 1024  // decoded bytes
        cache.countLimit = 600
        return cache
    }()

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: config)
    }()

    private static let loader = TVImageLoader()

    /// `refreshSlot` (a live preview: `LiveRefresh.previewSlot`) makes each slot its own entry.
    static func key(_ url: URL, _ maxPixel: Int, refreshSlot: Int? = nil) -> NSString {
        "\(url.absoluteString)#\(maxPixel)\(refreshSlot.map { "@\($0)" } ?? "")" as NSString
    }

    /// Synchronous cache hit (used to render without any placeholder when possible).
    static func cached(_ url: URL, maxPixel: Int, refreshSlot: Int? = nil) -> UIImage? {
        memory.object(forKey: key(url, maxPixel, refreshSlot: refreshSlot))?.image
    }

    /// Loads, downsamples and caches; returns nil on failure. With a `refreshSlot` the image is
    /// fetched past the HTTP cache once per slot (a live preview redrawn at the same address).
    static func image(_ url: URL, maxPixel: Int, refreshSlot: Int? = nil) async -> UIImage? {
        if let hit = cached(url, maxPixel: maxPixel, refreshSlot: refreshSlot) { return hit }
        guard
            let decoded = await loader.load(
                url, maxPixel: maxPixel, refreshSlot: refreshSlot, session: session)
        else { return nil }
        let image = decoded.image
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        memory.setObject(decoded, forKey: key(url, maxPixel, refreshSlot: refreshSlot), cost: cost)
        return image
    }

    /// Display scale (2 on a 4K TV, 1 at 1080p). Set once at launch by `TVRootView`.
    nonisolated(unsafe) static var screenScale: CGFloat = 2

    /// Pixel size for a view `points` wide on the current display.
    static func pixels(for points: CGFloat) -> Int {
        Int((points * screenScale).rounded())
    }

    /// Best-effort background warm-up (e.g. the next cards in a row).
    static func prefetch(_ urls: [URL], maxPixel: Int) {
        for url in urls where cached(url, maxPixel: maxPixel) == nil {
            Task(priority: .utility) { _ = await image(url, maxPixel: maxPixel) }
        }
    }

    /// Warms the thumbnails of the cards just past `index` (a grid row or two ahead).
    static func prefetchThumbnails(_ videos: [Video], after index: Int, pointWidth: CGFloat, count: Int = 8) {
        let upcoming = videos.dropFirst(index + 1).prefix(count)
        prefetch(upcoming.compactMap { TVVideoThumbnail.urls(for: $0).first }, maxPixel: pixels(for: pointWidth))
    }

    nonisolated static func downsample(_ data: Data, maxPixel: Int) -> TVDecodedImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,  // decode now, off the main thread
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return TVDecodedImage(UIImage(cgImage: cgImage))
    }
}

/// De-duplicates concurrent downloads of the same image.
private actor TVImageLoader {
    private var inFlight: [NSString: Task<TVDecodedImage?, Never>] = [:]

    func load(_ url: URL, maxPixel: Int, refreshSlot: Int?, session: URLSession) async -> TVDecodedImage? {
        let key = TVImagePipeline.key(url, maxPixel, refreshSlot: refreshSlot)
        if let task = inFlight[key] { return await task.value }
        var request = URLRequest(url: url)
        if refreshSlot != nil { request.cachePolicy = .reloadIgnoringLocalCacheData }
        let task = Task.detached(priority: .userInitiated) { [request] () -> TVDecodedImage? in
            guard let (data, response) = try? await session.data(for: request),
                let http = response as? HTTPURLResponse, http.statusCode == 200
            else { return nil }
            return TVImagePipeline.downsample(data, maxPixel: maxPixel)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }
}

// MARK: - TVRemoteImage

/// Fills its frame with the first URL in `urls` that loads (later ones are fallbacks),
/// downsampled to `pointWidth` on screen. Cached images render immediately (no fade).
struct TVRemoteImage: View {
    let urls: [URL]
    let pointWidth: CGFloat
    var contentMode: ContentMode = .fill
    /// A live preview: re-read once per slot (`LiveRefresh.previewSlot`); the current image
    /// stays up until the new one arrives.
    var refreshSlot: Int?

    @State private var image: UIImage?
    /// The slot `image` was loaded for.
    @State private var loadedSlot: Int?

    private struct LoadKey: Hashable {
        let url: URL?
        let slot: Int?
    }

    init(urls: [URL], pointWidth: CGFloat, contentMode: ContentMode = .fill, refreshSlot: Int? = nil) {
        self.urls = urls
        self.pointWidth = pointWidth
        self.contentMode = contentMode
        self.refreshSlot = refreshSlot
        let maxPixel = TVImagePipeline.pixels(for: pointWidth)
        let cached = urls.first.flatMap {
            TVImagePipeline.cached($0, maxPixel: maxPixel, refreshSlot: refreshSlot)
        }
        _image = State(initialValue: cached)
        _loadedSlot = State(initialValue: cached == nil ? nil : refreshSlot)
    }

    var body: some View {
        // The placeholder defines the layout size; the image is an overlay so a `.fill`
        // image can never grow the view beyond the frame it was proposed.
        Color.white.opacity(0.06)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: LoadKey(url: urls.first, slot: refreshSlot)) {
                guard image == nil || loadedSlot != refreshSlot else { return }
                let maxPixel = TVImagePipeline.pixels(for: pointWidth)
                for url in urls {
                    if let loaded = await TVImagePipeline.image(url, maxPixel: maxPixel, refreshSlot: refreshSlot) {
                        withAnimation(.easeOut(duration: 0.18)) { image = loaded }
                        loadedSlot = refreshSlot
                        return
                    }
                }
            }
    }
}
#endif
