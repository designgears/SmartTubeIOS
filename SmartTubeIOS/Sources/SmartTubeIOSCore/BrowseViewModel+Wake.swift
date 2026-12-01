import Foundation

extension BrowseViewModel {
    /// `refreshInPlace()`, returning once the fresh list is in (the app back from sleep shows
    /// that it's updating meanwhile).
    public func refreshInPlaceAndWait() async {
        refreshInPlace()
        await awaitPendingFetch()
    }
}
