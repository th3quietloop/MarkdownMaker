import XCTest
@testable import MarkdownMaker

final class ConverterTests: XCTestCase {
    func testDetectsHTML() {
        let input = "<article><h1>Release notes</h1><p>Ready to ship.</p></article>"
        XCTAssertEqual(FormatDetector.detect(input), .html)
    }

    func testDetectsMarkdown() {
        let input = "# Release notes\n\n- Local processing\n- No account"
        XCTAssertEqual(FormatDetector.detect(input), .markdown)
    }

    func testConvertsCommonHTMLElements() {
        let input = """
        <h1>Launch notes</h1>
        <p>The release feels <strong>trustworthy</strong>.</p>
        <ul><li>Local conversion</li><li>Batch export</li></ul>
        <blockquote>Useful tools should be easy to trust.</blockquote>
        """

        let output = HTMLToMarkdown.convert(input)

        XCTAssertTrue(output.contains("# Launch notes"))
        XCTAssertTrue(output.contains("**trustworthy**"))
        XCTAssertTrue(output.contains("- Local conversion"))
        XCTAssertTrue(output.contains("> Useful tools should be easy to trust."))
    }

    func testRemovesExecutableHTMLBlocks() {
        let input = "<p>Keep this.</p><script>alert('nope')</script><style>p{color:red}</style>"
        let output = HTMLToMarkdown.convert(input)

        XCTAssertEqual(output, "Keep this.")
        XCTAssertFalse(output.contains("alert"))
        XCTAssertFalse(output.contains("color:red"))
    }

    func testImagePreservationCanBeDisabled() {
        var options = ConversionOptions()
        options.preserveImages = false

        let output = HTMLToMarkdown.convert(
            #"<p>Caption</p><img src="image.png" alt="Sample">"#,
            options: options
        )

        XCTAssertEqual(output, "Caption")
    }
}

final class AppMetadataTests: XCTestCase {
    func testFormatsVersionFromBundleMetadata() {
        XCTAssertEqual(AppMetadata.versionLabel(for: "0.1.2"), "Version 0.1.2")
    }

    func testUsesFallbackWhenVersionIsMissing() {
        XCTAssertEqual(AppMetadata.versionLabel(for: nil), "Version unavailable")
        XCTAssertEqual(AppMetadata.versionLabel(for: "  "), "Version unavailable")
    }
}
