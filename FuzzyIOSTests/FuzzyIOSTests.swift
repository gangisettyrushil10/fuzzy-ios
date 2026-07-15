import Foundation
import XCTest
import ZIPFoundation
@testable import FuzzyIOS

final class FuzzyIOSTests: XCTestCase {
    func testFileTypeDetectionDistinguishesReadableAndFutureFormats() {
        XCTAssertEqual(FileTypeDetector.kind(forExtension: "PDF"), .pdf)
        XCTAssertEqual(FileTypeDetector.kind(forExtension: "epub"), .epub)
        XCTAssertEqual(FileTypeDetector.kind(forExtension: "markdown"), .markdown)
        XCTAssertEqual(FileTypeDetector.kind(forExtension: "azw3"), .mobi)
        XCTAssertNil(FileTypeDetector.kind(forExtension: "pages"))
        XCTAssertTrue(FuzzyDocumentKind.epub.isReadable)
        XCTAssertFalse(FuzzyDocumentKind.mobi.isReadable)
    }

    func testReviewSchedulerAppliesDistinctIntervals() {
        let reviewedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let source = makeHighlight()

        let again = ReviewScheduler.applying(.again, to: source, reviewedAt: reviewedAt)
        XCTAssertEqual(again.repetitions, 0)
        XCTAssertEqual(again.intervalDays, 0.04, accuracy: 0.0001)
        XCTAssertLessThan(again.ease, source.ease)

        let good = ReviewScheduler.applying(.good, to: source, reviewedAt: reviewedAt)
        XCTAssertEqual(good.repetitions, 1)
        XCTAssertEqual(good.intervalDays, 1, accuracy: 0.0001)

        let easy = ReviewScheduler.applying(.easy, to: source, reviewedAt: reviewedAt)
        XCTAssertEqual(easy.repetitions, 1)
        XCTAssertEqual(easy.intervalDays, 4, accuracy: 0.0001)
        XCTAssertGreaterThan(easy.ease, source.ease)
    }

    func testSQLiteDocumentPassageAndPositionRoundTrip() async throws {
        let fixture = try makeStoreFixture()
        let store = fixture.store
        let directory = fixture.directory
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let document = makeDocument()
        try await store.saveDocument(document, operation: .create)

        let passage = Passage(
            id: UUID(),
            documentID: document.id,
            ordinal: 0,
            pageNumber: nil,
            locatorLabel: "Section 1",
            characterOffset: 0,
            text: "Local persistence keeps reading memory available offline.",
            wordCount: 7,
            createdAt: .now
        )
        try await store.replacePassages(documentID: document.id, passages: [passage])
        try await store.updateReadingPosition(
            ReadingPosition(
                documentID: document.id,
                progress: 0.65,
                pageNumber: nil,
                characterOffset: 42,
                updatedAt: .now
            )
        )

        let loadedDocument = try await store.document(id: document.id)
        let loadedPassages = try await store.loadPassages(documentID: document.id)
        XCTAssertEqual(loadedDocument?.title, document.title)
        XCTAssertEqual(loadedDocument?.readingProgress ?? 0, 0.65, accuracy: 0.0001)
        var normalizedPassage = passage
        normalizedPassage.createdAt = try XCTUnwrap(loadedPassages.first).createdAt
        XCTAssertEqual(loadedPassages, [normalizedPassage])
        XCTAssertEqual(normalizedPassage.createdAt.timeIntervalSince1970, passage.createdAt.timeIntervalSince1970, accuracy: 1)

        let operations = try await store.pendingSyncOperations()
        XCTAssertTrue(operations.contains(where: { $0.entityType == .document }))
        XCTAssertTrue(operations.contains(where: { $0.entityType == .readingPosition }))
    }

    func testSavingHighlightCreatesSyncOperationAndPersistsReviewState() async throws {
        let fixture = try makeStoreFixture()
        let store = fixture.store
        let directory = fixture.directory
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let document = makeDocument()
        try await store.saveDocument(document, operation: .create)
        var highlight = makeHighlight(document: document)
        try await store.saveHighlight(highlight, operation: .create)

        highlight = ReviewScheduler.applying(.good, to: highlight)
        try await store.recordReview(highlight: highlight, grade: .good)

        let loaded = try await store.loadHighlights()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].text, highlight.text)
        XCTAssertEqual(loaded[0].repetitions, 1)
        XCTAssertGreaterThan(loaded[0].dueAt, Date())

        let operations = try await store.pendingSyncOperations()
        XCTAssertTrue(operations.contains(where: {
            $0.entityType == .highlight && $0.operation == .create && $0.payloadJSON.contains(highlight.text)
        }))
        XCTAssertTrue(operations.contains(where: { $0.entityType == .reviewEvent }))
    }

    func testSettingsRemainLocalAndEnterSyncReadyQueue() async throws {
        let fixture = try makeStoreFixture()
        let store = fixture.store
        let directory = fixture.directory
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        var settings = AppSettings.defaults
        settings.hapticsEnabled = false
        try await store.saveSettings(settings)

        let loadedSettings = try await store.loadSettings()
        XCTAssertEqual(loadedSettings, settings)
        let operations = try await store.pendingSyncOperations()
        XCTAssertEqual(operations.filter { $0.entityType == .settings }.count, 1)
    }

    func testTextInspectionHashingAndIndexingAreDeterministic() async throws {
        let sourceURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuzzy-import-\(UUID().uuidString).txt")
        let body = Array(repeating: "Grounded answers point back to local passages.", count: 140)
            .joined(separator: "\n")
        try body.write(to: sourceURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let importer = DocumentImportService()
        let firstInspection = try await importer.inspect(sourceURL)
        let secondInspection = try await importer.inspect(sourceURL)
        XCTAssertEqual(firstInspection.fileHash, secondInspection.fileHash)
        XCTAssertEqual(firstInspection.kind, .text)

        let document = try await importer.copyIntoLibrary(firstInspection)
        defer { try? importer.removeLocalFile(for: document) }
        let result = try await importer.index(document)
        XCTAssertGreaterThan(result.passages.count, 1)
        XCTAssertEqual(result.passages.first?.characterOffset, 0)
        XCTAssertEqual(result.passages[1].characterOffset, (result.passages[0].text as NSString).length + 2)
        XCTAssertTrue(result.excerpt.contains("Grounded answers"))
    }

    func testRejectedImportIsNotMarkedAcceptedOrRemoved() async throws {
        let fixture = try makeStoreFixture()
        let store = fixture.store
        let directory = fixture.directory
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("unsupported-\(UUID().uuidString).pages")
        try Data("unsupported".utf8).write(to: sourceURL)
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let model = await AppModel(store: store)
        let accepted = await model.importFiles([sourceURL])

        XCTAssertTrue(accepted.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
    }

    func testWhitespaceOnlyTextFailsInsteadOfCreatingAnEmptyReader() async throws {
        let sourceURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("empty-\(UUID().uuidString).txt")
        try " \n\t \n".write(to: sourceURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let importer = DocumentImportService()
        let inspection = try await importer.inspect(sourceURL)
        let document = try await importer.copyIntoLibrary(inspection)
        defer { try? importer.removeLocalFile(for: document) }

        do {
            _ = try await importer.index(document)
            XCTFail("Whitespace-only text should not produce a ready reader")
        } catch DocumentImportError.noReadableText {
            // Expected: the app can now show a clear failed-index state.
        }
    }

    func testDRMFreeEPUBSpineIsExtractedIntoReadablePassages() async throws {
        let epubURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuzzy-fixture-\(UUID().uuidString).epub")
        try makeMinimalEPUB(at: epubURL)
        defer { try? FileManager.default.removeItem(at: epubURL) }

        let importer = DocumentImportService()
        let inspection = try await importer.inspect(epubURL)
        let document = try await importer.copyIntoLibrary(inspection)
        defer { try? importer.removeLocalFile(for: document) }
        let result = try await importer.index(document)

        XCTAssertEqual(result.title, "Evidence and Memory")
        XCTAssertEqual(result.author, "Fuzzy Tests")
        XCTAssertTrue(result.passages.first?.text.contains("source-backed concept") == true)
        XCTAssertFalse(result.passages.first?.text.contains("remote-style-marker") == true)
        XCTAssertFalse(result.passages.first?.text.contains("remote-script-marker") == true)
        XCTAssertEqual(result.expectedPassageCount, result.passages.count)
    }

    func testGroundedAskNeverReturnsAnUncitedMatch() {
        let document = makeDocument(indexState: .ready, indexed: 2, expected: 2)
        let passages = [
            makePassage(document: document, ordinal: 0, text: "Photosynthesis converts light energy into chemical energy in plants."),
            makePassage(document: document, ordinal: 1, text: "Cellular respiration releases energy from glucose.")
        ]
        let answer = GroundedAskService().answer(
            question: "How do plants convert light energy?",
            document: document,
            passages: passages
        )
        XCTAssertFalse(answer.citations.isEmpty)
        XCTAssertTrue(answer.citations[0].text.contains("Photosynthesis"))
        XCTAssertEqual(answer.citations[0].passageID, passages[0].id)
        XCTAssertFalse(answer.isIndexPartial)
    }

    func testAtlasConceptsAlwaysCarrySourcePassages() {
        let document = makeDocument(indexState: .ready, indexed: 2, expected: 2)
        let passages = [
            makePassage(document: document, ordinal: 0, text: "Evidence grounds a claim. Evidence makes a claim inspectable."),
            makePassage(document: document, ordinal: 1, text: "Readers revisit evidence when a claim is difficult.")
        ]
        let nodes = AtlasBuilder().build(document: document, passages: passages)
        let evidence = nodes.first(where: { $0.label == "Evidence" })
        XCTAssertNotNil(evidence)
        XCTAssertFalse(evidence?.citations.isEmpty ?? true)
        XCTAssertTrue(evidence?.citations.allSatisfy { !$0.text.isEmpty } ?? false)
    }

    func testMarkdownExportIncludesSourceNoteAndTags() throws {
        let highlight = makeHighlight()
        let url = try MarkdownExporter.makeFile(highlights: [highlight], includePassageText: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let output = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(output.contains(highlight.documentTitle))
        XCTAssertTrue(output.contains(highlight.locator.label))
        XCTAssertTrue(output.contains(highlight.note))
        XCTAssertTrue(output.contains("#learning"))
    }

    func testMarkdownExportCanOmitSensitivePassageText() throws {
        let highlight = makeHighlight()
        let url = try MarkdownExporter.makeFile(highlights: [highlight], includePassageText: false)
        defer { try? FileManager.default.removeItem(at: url) }
        let output = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(output.contains(highlight.text))
        XCTAssertTrue(output.contains("Passage text omitted"))
        XCTAssertTrue(output.contains(highlight.locator.label))
        XCTAssertTrue(output.contains(highlight.note))
    }

    private func makeStoreFixture() throws -> StoreFixture {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuzzy-store-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return StoreFixture(
            store: try SQLiteStore(
                databaseURL: directory.appendingPathComponent("fuzzy.sqlite3"),
                deviceID: "ios_test_device"
            ),
            directory: directory
        )
    }

    private func makeDocument(
        indexState: DocumentIndexState = .queued,
        indexed: Int = 0,
        expected: Int? = nil
    ) -> FuzzyDocument {
        let id = UUID()
        return FuzzyDocument(
            id: id,
            stableID: "doc_\(id.uuidString)",
            title: "Test Reading",
            author: "Fuzzy Tests",
            kind: .text,
            fileName: "test.txt",
            relativePath: "Library/test.txt",
            fileHash: UUID().uuidString,
            fileSize: 512,
            importedAt: .now,
            updatedAt: .now,
            lastOpenedAt: nil,
            readingProgress: 0,
            currentPage: nil,
            pageCount: nil,
            indexState: indexState,
            indexedPassageCount: indexed,
            expectedPassageCount: expected,
            sampleExcerpt: "Test reading excerpt"
        )
    }

    private func makeHighlight(document: FuzzyDocument? = nil) -> FuzzyHighlight {
        let source = document ?? makeDocument()
        return FuzzyHighlight(
            id: UUID(),
            documentID: source.id,
            documentTitle: source.title,
            text: "Evidence should stay attached to the source passage.",
            note: "Review this tomorrow.",
            tags: ["learning"],
            color: .yellow,
            isFavorite: true,
            locator: .text(offset: 18, length: 52, progress: 0.2),
            ease: 2.5,
            intervalDays: 0,
            repetitions: 0,
            dueAt: .now,
            lastReviewedAt: nil,
            createdAt: .now,
            updatedAt: .now
        )
    }

    private func makePassage(document: FuzzyDocument, ordinal: Int, text: String) -> Passage {
        Passage(
            id: UUID(),
            documentID: document.id,
            ordinal: ordinal,
            pageNumber: ordinal + 1,
            locatorLabel: "Page \(ordinal + 1)",
            characterOffset: nil,
            text: text,
            wordCount: text.split(whereSeparator: \.isWhitespace).count,
            createdAt: .now
        )
    }

    private func makeMinimalEPUB(at url: URL) throws {
        let archive = try Archive(url: url, accessMode: .create)
        try add(
            "META-INF/container.xml",
            text: """
            <?xml version="1.0"?>
            <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
              <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
            </container>
            """,
            to: archive
        )
        try add(
            "OEBPS/content.opf",
            text: """
            <?xml version="1.0" encoding="UTF-8"?>
            <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
              <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
                <dc:title>Evidence and Memory</dc:title>
                <dc:creator>Fuzzy Tests</dc:creator>
              </metadata>
              <manifest><item id="chapter" href="chapter.xhtml" media-type="application/xhtml+xml"/></manifest>
              <spine><itemref idref="chapter"/></spine>
            </package>
            """,
            to: archive
        )
        try add(
            "OEBPS/chapter.xhtml",
            text: """
            <html xmlns="http://www.w3.org/1999/xhtml"><body>
              <style>remote-style-marker { color: red; }</style>
              <script>remote-script-marker</script>
              <img src="https://example.invalid/never-requested.png" alt=""/>
              <h1>A Source-Backed Reader</h1>
              <p>A source-backed concept stays connected to its evidence.</p>
              <p>Review turns a useful passage into durable memory.</p>
            </body></html>
            """,
            to: archive
        )
    }

    private func add(_ path: String, text: String, to archive: Archive) throws {
        let data = Data(text.utf8)
        try archive.addEntry(
            with: path,
            type: .file,
            uncompressedSize: Int64(data.count),
            provider: { position, size in
                let start = Int(position)
                let end = min(start + size, data.count)
                return data.subdata(in: start..<end)
            }
        )
    }
}

private struct StoreFixture {
    let store: SQLiteStore
    let directory: URL
}
