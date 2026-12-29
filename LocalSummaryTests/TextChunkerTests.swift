import XCTest
@testable import LocalSummary

final class TextChunkerTests: XCTestCase {
    func testEmptyAndWhitespaceOnlyInput() {
        XCTAssertEqual(TextChunker.chunk(""), [])
        XCTAssertEqual(TextChunker.chunk(" \t\n\n "), [])
    }

    func testShortInputPreservesInternalWhitespace() {
        XCTAssertEqual(TextChunker.chunk("  one\n\ntwo \n"), ["one\n\ntwo"])
    }

    func testDefaultLimitAndOneCharacterOverflow() {
        let full = String(repeating: "字", count: 1200)
        XCTAssertEqual(TextChunker.chunk(full), [full])
        XCTAssertEqual(TextChunker.chunk(full + "末"), [full, "末"])
    }

    func testPacksWholeParagraphsWithOneNewline() {
        let chunks = TextChunker.chunk("ab\n\ncd\n\ne\nf", maxCharacters: 5)
        XCTAssertEqual(chunks, ["ab\ncd", "e\nf"])
    }

    func testOversizedParagraphSplitsAtLinesBeforeSentences() {
        let chunks = TextChunker.chunk("朝。昼\n夜。朝", maxCharacters: 6)
        XCTAssertEqual(chunks, ["朝。昼", "夜。朝"])
    }

    func testJapaneseSentenceTerminatorsAndUnterminatedTail() {
        let chunks = TextChunker.chunk("朝。昼！夜？明日", maxCharacters: 3)
        XCTAssertEqual(chunks, ["朝。", "昼！", "夜？", "明日"])
    }

    func testCharacterFallbackKeepsGraphemeClustersIntact() {
        let chunks = TextChunker.chunk("あ👩🏽‍💻いうえ", maxCharacters: 2)
        XCTAssertEqual(chunks, ["あ👩🏽‍💻", "いう", "え"])
    }

    func testGroupingCountsTwoNewlinesBetweenTexts() {
        XCTAssertEqual(TextChunker.groupTexts([]), [])
        let groups = TextChunker.groupTexts(["ab", "cd", "e", "fgh"], maxCharacters: 6)
        XCTAssertEqual(groups, [["ab", "cd"], ["e", "fgh"]])
        XCTAssertEqual(TextChunker.groupTexts(["ab", "cd"], maxCharacters: 5), [["ab"], ["cd"]])
    }
}
