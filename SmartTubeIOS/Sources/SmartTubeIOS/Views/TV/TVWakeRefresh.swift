#if os(tvOS)
import SmartTubeIOSCore
import SwiftUI

// MARK: - Refreshing when the app comes back

extension View {
    /// Runs `refresh` when the app comes back from sleep (`WakeRefresh`), with the
    /// "Updating" tag up meanwhile. A page that wasn't on screen then refreshes when it
    /// next shows; a page showing for the first time loads itself and is left alone.
    func tvRefreshesOnWake(_ refresh: @escaping @MainActor () async -> Void) -> some View {
        modifier(TVWakeRefreshModifier(refresh: refresh))
    }
}

private struct TVWakeRefreshModifier: ViewModifier {
    let refresh: @MainActor () async -> Void
    /// The last wake this page handled; nil until it first shows.
    @State private var handled: Int?

    func body(content: Content) -> some View {
        content.task(id: WakeRefresh.shared.wake) {
            let wake = WakeRefresh.shared.wake
            guard let handled else {
                handled = wake
                return
            }
            guard wake > handled else { return }
            self.handled = wake
            await WakeRefresh.shared.refresh { await refresh() }
        }
    }
}

// MARK: - The "Updating" tag

/// A small spinner and "Updating" in the top corner while pages re-read after the app comes
/// back from sleep. Never focusable; fades in and out.
struct TVUpdatingTag: View {
    var body: some View {
        let updating = WakeRefresh.shared.isUpdating
        HStack(spacing: 10) {
            ProgressView()
                .scaleEffect(0.5)
                .frame(width: 28, height: 28)
            Text("Updating")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .opacity(updating ? 1 : 0)
        .animation(.easeInOut(duration: 0.35), value: updating)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Updating")
        .accessibilityHidden(!updating)
        .accessibilityIdentifier(AccessibilityID.updatingTag)
    }
}
#endif
