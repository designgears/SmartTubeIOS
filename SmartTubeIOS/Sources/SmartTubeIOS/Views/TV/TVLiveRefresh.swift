#if os(tvOS)
import SmartTubeIOSCore
import SwiftUI

// MARK: - Keeping who's live current

extension View {
    /// Re-checks who's live while this page is up: when it shows, when the app comes back
    /// from the background, when the player closes, when the account or the followed
    /// channels change, and every `LiveRefresh.interval` in between. Never while a video
    /// plays. The stores share reads, so pages opened one after another don't each fetch.
    ///
    /// - Parameter youTube: also the subscribed YouTube channels (`SubscriptionLiveStore`);
    ///   the Twitch and Kick tabs only need their follows (`ExternalLiveStore`).
    func tvKeepsLiveCurrent(youTube: Bool = true) -> some View {
        modifier(TVLiveRefreshModifier(youTube: youTube))
    }
}

private struct TVLiveRefreshModifier: ViewModifier {
    let youTube: Bool

    @Environment(\.innerTubeAPI) private var api
    @Environment(AuthService.self) private var auth
    @Environment(TVNavigator.self) private var navigator
    @Environment(\.scenePhase) private var scenePhase
    private var follows: ExternalFollowStore { .shared }

    private struct Key: Hashable {
        let token: String?
        let follows: [String]
        let paused: Bool
    }

    func body(content: Content) -> some View {
        content.task(
            id: Key(
                token: youTube ? auth.accessToken : nil, follows: follows.all.map(\.id),
                paused: navigator.nowPlaying != nil || scenePhase != .active)
        ) {
            guard navigator.nowPlaying == nil, scenePhase == .active else { return }
            while !Task.isCancelled {
                await tvRefreshWhoIsLive(api: api, auth: auth, youTube: youTube)
                try? await Task.sleep(for: LiveRefresh.interval)
            }
        }
    }
}

/// One re-check of who's live: the followed Twitch and Kick channels, the subscribed
/// YouTube channels (`youTube`, signed in), then the live cards from other feeds on screen
/// (Recommended, a channel's page). Each store skips a read it made moments ago.
@MainActor
func tvRefreshWhoIsLive(api: any InnerTubeAPIProtocol, auth: AuthService, youTube: Bool = true) async {
    let channels = ExternalFollowStore.shared.all
    async let streaming: Void = ExternalLiveStore.shared.refresh(channels: channels)
    if youTube, auth.isSignedIn, let token = auth.accessToken {
        await SubscriptionLiveStore.shared.refresh(api: api, token: token)
    }
    await streaming
    await LiveStatusStore.shared.recheck(api: api)
}
#endif
