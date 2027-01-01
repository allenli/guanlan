import XCTest
@testable import Guanlan

final class TranslationTests: XCTestCase {
    func testBlocksPreserveImagesAndStructure() {
        let html = """
        <p>Hello world.</p>
        <figure><img src="https://example.com/photo.jpg"><figcaption>A caption</figcaption></figure>
        <h2>Subhead</h2>
        <ul><li>One</li><li>Two</li></ul>
        """
        let blocks = ArticleTranslation.blocks(from: html)
        XCTAssertEqual(blocks.count, 5)
        XCTAssertEqual(blocks[0].kind, .paragraph)
        XCTAssertEqual(blocks[1].kind, .image)
        XCTAssertEqual(blocks[1].imageURL, "https://example.com/photo.jpg")
        XCTAssertEqual(blocks[1].text, "A caption")
        XCTAssertEqual(blocks[2].kind, .heading(level: 2))
        XCTAssertEqual(blocks[3].kind, .listItem)
        XCTAssertEqual(blocks[4].kind, .listItem)

        let output = ArticleTranslation.buildHTML(
            blocks: blocks,
            translations: [0: "你好世界", 1: "照片说明", 2: "小标题", 3: "一", 4: "二"]
        )
        XCTAssertTrue(output.contains("<p>你好世界</p>"))
        XCTAssertTrue(output.contains("<figcaption>照片说明</figcaption>"))
        XCTAssertTrue(output.contains("<h2>小标题</h2>"))
        XCTAssertTrue(output.contains("<ul><li>一</li><li>二</li></ul>"))
        XCTAssertTrue(output.contains("https://example.com/photo.jpg"))
    }

    func testBilingualHTMLKeepsEnglishAndChinese() {
        let html = """
        <p>Hello world.</p>
        <h2>Subhead</h2>
        <figure><img src="https://example.com/photo.jpg"><figcaption>Photo caption</figcaption></figure>
        """
        let blocks = ArticleTranslation.blocks(from: html)
        let output = ArticleTranslation.buildHTML(
            blocks: blocks,
            translations: [0: "你好世界", 1: "小标题", 2: "照片说明"],
            bilingual: true
        )
        XCTAssertTrue(output.contains("Hello world."), "对照模式必须保留英文原文")
        XCTAssertTrue(output.contains("你好世界"))
        XCTAssertTrue(output.contains("bilingual-translation"))
        XCTAssertTrue(output.contains("bilingual-original"))
        XCTAssertTrue(output.contains("Photo caption"))
        XCTAssertTrue(output.contains("照片说明"))
    }

    func testLikelyEnglishDetection() {
        XCTAssertTrue(ArticleTranslation.isLikelyEnglish(
            title: "A new way to build software",
            contentHTML: "<p>This is a long English article about software engineering, compilers, and reliable systems.</p>",
            sourceLanguage: "en"
        ))
        XCTAssertFalse(ArticleTranslation.isLikelyEnglish(
            title: "国产芯片新进展",
            contentHTML: "<p>这是一篇关于国产芯片与人工智能产业的中文报道，内容全部为简体中文。</p>",
            sourceLanguage: "zh-Hans"
        ))
        XCTAssertTrue(ArticleTranslation.isLikelyEnglish(
            title: "Hello",
            contentHTML: "<p>This English article has no explicit source language metadata but is clearly written in English for readers.</p>",
            sourceLanguage: nil
        ))
    }

    func testBlocksFallbackForPlainTextContent() {
        let blocks = ArticleTranslation.blocks(from: "<div>First sentence.<br>Second sentence.</div>")
        XCTAssertFalse(blocks.isEmpty)
    }
}
