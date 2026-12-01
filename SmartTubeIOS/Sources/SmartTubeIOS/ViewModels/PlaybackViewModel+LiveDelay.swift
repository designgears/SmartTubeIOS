import AVFoundation
import SmartTubeIOSCore
import os

private let playerLog = DiagnosticsLogger(category: "Player")

// MARK: - Live delay

extension PlaybackViewModel {
    /// How often the delay is logged while a live stream plays.
    static let liveDelayLogInterval: TimeInterval = 30

    /// Plays a live stream the chosen distance behind live (Settings › Playback › Live Delay)
    /// and keeps it there: after the player waits on a slow network it skips ahead to the
    /// same distance, instead of staying further behind after every stall. Videos ignore it.
    ///
    /// AVPlayer starts three target durations back (18 s on Kick, 15 s on YouTube), replaces
    /// any offset set earlier with that one when it reads the first playlist, and ends a live
    /// item's seekable range there. So once the item is ready, the chosen offset is set again
    /// and playback moves to it: into media it has already buffered when the delay is shorter.
    func applyLiveDelay(to item: AVPlayerItem) {
        item.automaticallyPreservesTimeOffsetFromLive = true
        liveDelayTask?.cancel()
        let delay = settings.liveDelay
        guard delay != .automatic else { return }
        if let seconds = delay.startingOffset {
            item.configuredTimeOffsetFromLive = CMTime(seconds: seconds, preferredTimescale: 600)
        }
        liveDelayTask = Task { [weak self, weak item] in
            guard let stream = item?.statusStream else { return }
            for await status in stream where status == .readyToPlay { break }
            guard let self, let item, !Task.isCancelled, self.player.currentItem === item, self.isLive else { return }
            await self.moveToLiveDelay(item, delay: delay)
        }
    }

    /// The setting changed while a live stream plays: move to the new distance from live.
    func liveDelayChanged() {
        guard isLive, let item = player.currentItem else { return }
        applyLiveDelay(to: item)
        if settings.liveDelay == .automatic {
            // Automatic: back to the player's own distance (where its seekable range ends).
            guard let range = item.seekableTimeRanges.last?.timeRangeValue else { return }
            item.configuredTimeOffsetFromLive = item.recommendedTimeOffsetFromLive
            seek(to: CMTimeRangeGetEnd(range).seconds)
        }
    }

    private func moveToLiveDelay(_ item: AVPlayerItem, delay: LiveDelay) async {
        let holdBack = item.recommendedTimeOffsetFromLive.seconds
        guard let seconds = delay.offset(holdBack: holdBack) else { return }
        item.configuredTimeOffsetFromLive = CMTime(seconds: seconds, preferredTimescale: 600)
        guard let range = item.seekableTimeRanges.last?.timeRangeValue,
            let target = Self.liveDelayTarget(
                seekableStart: range.start.seconds, seekableEnd: CMTimeRangeGetEnd(range).seconds,
                holdBack: holdBack, delay: seconds)
        else { return }
        playerLog.notice(
            "[live] \(delay.title): \(String(format: "%.0f", seconds)) s behind the live edge, at \(String(format: "%.1f", target)) s"
        )
        await item.seek(
            to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero,
            toleranceAfter: .positiveInfinity)
    }

    /// Where to play for `delay` seconds behind the live edge, which lies `holdBack` past the
    /// end of the seekable range; kept inside the stream's window. Nil when a value is unknown.
    nonisolated static func liveDelayTarget(
        seekableStart: TimeInterval, seekableEnd: TimeInterval, holdBack: TimeInterval, delay: TimeInterval
    ) -> TimeInterval? {
        guard seekableStart.isFinite, seekableEnd.isFinite, holdBack.isFinite, holdBack >= 0 else { return nil }
        return max(seekableStart, seekableEnd + holdBack - delay)
    }

    /// How far behind the live edge playback is set to play: the setting (Lowest: one
    /// segment), or the player's own (three segments) on Automatic. The offset asked for, not
    /// a measurement.
    var liveOffsetInEffect: TimeInterval? {
        guard isLive, let item = player.currentItem else { return nil }
        let holdBack = item.recommendedTimeOffsetFromLive.seconds
        let offset = settings.liveDelay.offset(holdBack: holdBack) ?? holdBack
        return offset.isFinite ? offset : nil
    }

    /// Seconds between what's on screen and now, from the stream's own timestamps
    /// (`EXT-X-PROGRAM-DATE-TIME`): the delay a viewer feels, encoder and CDN included.
    var secondsBehindRealTime: TimeInterval? {
        guard isLive, let shown = player.currentItem?.currentDate() else { return nil }
        return max(0, Date().timeIntervalSince(shown))
    }

    /// "13.0 s (offset 6 s)" for Stats for Nerds: behind real time, and the offset from the
    /// live edge in effect; empty for videos.
    var liveDelaySummary: String {
        guard let offset = liveOffsetInEffect else { return "" }
        let realTime = secondsBehindRealTime.map { String(format: "%.1f s", $0) } ?? "—"
        return realTime + String(format: " (offset %.0f s)", offset)
    }

    /// Logs the delay now and then while a live stream plays.
    func logLiveDelayIfDue() {
        guard isLive, isPlaying, let offset = liveOffsetInEffect else { return }
        let now = Date()
        if let last = lastLiveDelayLog, now.timeIntervalSince(last) < Self.liveDelayLogInterval { return }
        lastLiveDelayLog = now
        let realTime = secondsBehindRealTime.map { String(format: "%.1f s", $0) } ?? "unknown"
        let stalls = player.currentItem?.accessLog()?.events.last?.numberOfStalls ?? 0
        playerLog.notice(
            "[live] \(realTime) behind real time; \(Int(offset)) s from the live edge (setting: \(settings.liveDelay.title)), \(stalls) stall(s)"
        )
    }
}
