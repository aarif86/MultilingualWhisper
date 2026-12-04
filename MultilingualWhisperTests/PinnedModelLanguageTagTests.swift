import XCTest
@testable import MultilingualWhisper

final class PinnedModelLanguageTagTests: XCTestCase {
    private func classification(_ tag: LanguageType, _ confidence: Float) -> LanguageClassification {
        LanguageClassification(recommendedModel: .singlish, languageTag: tag, confidence: confidence, components: [tag])
    }

    func testUnsureClassifierFollowsThePinnedMalayModel() {
        XCTAssertEqual(WhisperService.tag(for: classification(.english, 0.3), pinnedTo: .malay), .malay)
    }

    func testConfidentClassifierIsNotOverridden() {
        XCTAssertEqual(WhisperService.tag(for: classification(.arabic, 0.9), pinnedTo: .malay), .arabic)
    }

    func testModelsNotTiedToOneLanguageKeepTheClassifierTag() {
        XCTAssertEqual(WhisperService.tag(for: classification(.english, 0.3), pinnedTo: .multilingual), .english)
        XCTAssertEqual(WhisperService.tag(for: classification(.unknown, 0), pinnedTo: .english), .unknown)
    }
}
