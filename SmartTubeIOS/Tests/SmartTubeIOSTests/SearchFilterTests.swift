import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - SearchFilterTests
//
// Tests the SearchFilter model that directly drives the search filter sheet UI:
//   • The filter badge (active indicator) shows when !filter.isDefault
//   • Each option cell shows its .label string
//   • Active filters produce a non-nil encodedParams() sent with the request

@Suite("Search Filter UI")
struct SearchFilterTests {

    // MARK: Badge visibility

    @Test("Default filter shows no badge")
    func defaultFilterIsDefault() {
        #expect(SearchFilter.default.isDefault)
    }

    @Test(
        "Changing any one field activates the filter badge",
        arguments: [
            SearchFilter(sortOrder: .viewCount), SearchFilter(uploadDate: .thisWeek),
            SearchFilter(type: .playlist), SearchFilter(duration: .long),
        ])
    func anyFieldActivatesBadge(filter: SearchFilter) {
        #expect(!filter.isDefault)
    }

    // MARK: Params encoding (sent with search request)

    @Test("Default filter encodes to nil — no extra param sent")
    func defaultFilterEncodesNil() {
        #expect(SearchFilter.default.encodedParams() == nil)
    }

    @Test("Active filter encodes to a non-nil, non-empty string")
    func activeFilterEncodesParams() {
        var filter = SearchFilter()
        filter.sortOrder = .rating
        let params = filter.encodedParams()
        #expect(params != nil)
        #expect(params?.isEmpty == false)
    }

    // MARK: Display labels (shown in filter sheet cells)

    @Test("Every filter option has a label")
    func optionLabels() {
        let labels =
            SearchFilter.SortOrder.allCases.map(\.label) + SearchFilter.UploadDate.allCases.map(\.label)
            + SearchFilter.VideoType.allCases.map(\.label) + SearchFilter.Duration.allCases.map(\.label)
        #expect(!labels.contains(""))
    }
}

// MARK: - SearchFilterCombinedParamsTests

@Suite("Search Filter Combined Params")
struct SearchFilterCombinedParamsTests {

    @Test("Setting all fields produces non-nil params")
    func allFieldsSetProducesParams() {
        var filter = SearchFilter()
        filter.sortOrder = .viewCount
        filter.uploadDate = .thisWeek
        filter.type = .video
        filter.duration = .long
        #expect(filter.encodedParams() != nil)
    }

    @Test("Encoded params are valid base64")
    func encodedParamsAreBase64() throws {
        var filter = SearchFilter()
        filter.sortOrder = .rating
        let params = try #require(filter.encodedParams())
        let data = Data(base64Encoded: params, options: .ignoreUnknownCharacters)
        #expect(data != nil, "encodedParams() must produce a valid base64 string")
    }

    @Test("Only uploadDate set changes params relative to default")
    func uploadDateOnlyChangesParams() {
        var filter = SearchFilter()
        filter.uploadDate = .today
        #expect(filter.encodedParams() != SearchFilter.default.encodedParams())
    }

    @Test("Only duration set produces non-nil params")
    func durationOnlyProducesParams() {
        var filter = SearchFilter()
        filter.duration = .short
        #expect(filter.encodedParams() != nil)
    }

    @Test("Only type set produces non-nil params")
    func typeOnlyProducesParams() {
        var filter = SearchFilter()
        filter.type = .channel
        #expect(filter.encodedParams() != nil)
    }

    @Test("Each non-default SortOrder produces different params")
    func sortOrdersProduceDifferentParams() {
        let nonDefault = SearchFilter.SortOrder.allCases.filter { $0 != .relevance }
        var seen: Set<String> = []
        for order in nonDefault {
            var filter = SearchFilter()
            filter.sortOrder = order
            if let p = filter.encodedParams() {
                seen.insert(p)
            }
        }
        #expect(seen.count == nonDefault.count, "Each sort order should produce unique params")
    }
}
