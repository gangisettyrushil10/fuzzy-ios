import CryptoKit
import Foundation
import PDFKit
import ZIPFoundation

enum DocumentImportError: LocalizedError {
    case unsupportedType(String)
    case recognizedButUnavailable(FuzzyDocumentKind)
    case unreadableFile
    case noReadableText
    case invalidEPUB(String)
    case missingLocalCopy

    var errorDescription: String? {
        switch self {
        case .unsupportedType(let fileExtension):
            "Fuzzy cannot import .\(fileExtension.isEmpty ? "unknown" : fileExtension) files yet."
        case .recognizedButUnavailable(.mobi):
            "Locked Kindle books cannot be imported. Export a DRM-free EPUB or PDF that you own instead."
        case .recognizedButUnavailable(.docx):
            "Word import is recognized but not available in this build. Export the document as PDF first."
        case .recognizedButUnavailable:
            "This file type is recognized but not readable in this build."
        case .unreadableFile:
            "The selected file could not be read."
        case .noReadableText:
            "This file does not contain readable text."
        case .invalidEPUB(let reason):
            "This EPUB could not be opened: \(reason)"
        case .missingLocalCopy:
            "The local document copy is missing. Import the file again."
        }
    }
}

struct FileInspection: Sendable {
    var sourceURL: URL
    var kind: FuzzyDocumentKind
    var fileHash: String
    var fileSize: Int64
    var suggestedTitle: String
    var author: String?
    var pageCount: Int?
}

struct DocumentIndexResult: Sendable {
    var passages: [Passage]
    var title: String?
    var author: String?
    var expectedPassageCount: Int
    var excerpt: String
}

struct DocumentImportService: Sendable {
    func inspect(_ sourceURL: URL) async throws -> FileInspection {
        try await Task.detached(priority: .userInitiated) {
            let accessed = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if accessed { sourceURL.stopAccessingSecurityScopedResource() }
            }

            guard let kind = FileTypeDetector.kind(for: sourceURL) else {
                throw DocumentImportError.unsupportedType(sourceURL.pathExtension)
            }
            guard kind.isReadable else {
                throw DocumentImportError.recognizedButUnavailable(kind)
            }
            guard FileManager.default.isReadableFile(atPath: sourceURL.path) else {
                throw DocumentImportError.unreadableFile
            }

            let resourceValues = try sourceURL.resourceValues(forKeys: [.fileSizeKey, .nameKey])
            let fileSize = Int64(resourceValues.fileSize ?? 0)
            let fileHash = try Self.sha256(of: sourceURL)
            var title = sourceURL.deletingPathExtension().lastPathComponent
            var author: String?
            var pageCount: Int?

            if kind == .pdf, let pdf = PDFDocument(url: sourceURL) {
                pageCount = pdf.pageCount
                if let metadataTitle = pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
                   !metadataTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = metadataTitle
                }
                author = pdf.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String
            }

            return FileInspection(
                sourceURL: sourceURL,
                kind: kind,
                fileHash: fileHash,
                fileSize: fileSize,
                suggestedTitle: title,
                author: author,
                pageCount: pageCount
            )
        }.value
    }

    func copyIntoLibrary(_ inspection: FileInspection) async throws -> FuzzyDocument {
        try await Task.detached(priority: .userInitiated) {
            let sourceURL = inspection.sourceURL
            let accessed = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if accessed { sourceURL.stopAccessingSecurityScopedResource() }
            }

            let id = UUID()
            let fileExtension = sourceURL.pathExtension.lowercased()
            let destinationName = fileExtension.isEmpty ? id.uuidString : "\(id.uuidString).\(fileExtension)"
            let destination = try AppPaths.library().appendingPathComponent(destinationName)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destination)

            let now = Date()
            return FuzzyDocument(
                id: id,
                stableID: "doc_\(id.uuidString)",
                title: inspection.suggestedTitle,
                author: inspection.author,
                kind: inspection.kind,
                fileName: sourceURL.lastPathComponent,
                relativePath: "Library/\(destinationName)",
                fileHash: inspection.fileHash,
                fileSize: inspection.fileSize,
                importedAt: now,
                updatedAt: now,
                lastOpenedAt: nil,
                readingProgress: 0,
                currentPage: inspection.kind == .pdf ? 1 : nil,
                pageCount: inspection.pageCount,
                indexState: .queued,
                indexedPassageCount: 0,
                expectedPassageCount: inspection.pageCount,
                sampleExcerpt: ""
            )
        }.value
    }

    func index(_ document: FuzzyDocument) async throws -> DocumentIndexResult {
        try await Task.detached(priority: .utility) {
            let localURL = try AppPaths.url(for: document)
            guard FileManager.default.fileExists(atPath: localURL.path) else {
                throw DocumentImportError.missingLocalCopy
            }

            switch document.kind {
            case .pdf:
                return try Self.indexPDF(document: document, url: localURL)
            case .text:
                return try Self.indexText(document: document, url: localURL, markdown: false)
            case .markdown:
                return try Self.indexText(document: document, url: localURL, markdown: true)
            case .epub:
                return try EPUBTextExtractor.index(document: document, url: localURL)
            case .docx, .mobi:
                throw DocumentImportError.recognizedButUnavailable(document.kind)
            }
        }.value
    }

    func removeLocalFile(for document: FuzzyDocument) throws {
        let url = try AppPaths.url(for: document)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private static func indexPDF(document: FuzzyDocument, url: URL) throws -> DocumentIndexResult {
        guard let pdf = PDFDocument(url: url) else { throw DocumentImportError.unreadableFile }
        var passages: [Passage] = []
        passages.reserveCapacity(pdf.pageCount)
        for pageIndex in 0..<pdf.pageCount {
            let text = pdf.page(at: pageIndex)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            passages.append(
                Passage(
                    id: UUID(),
                    documentID: document.id,
                    ordinal: pageIndex,
                    pageNumber: pageIndex + 1,
                    locatorLabel: "Page \(pageIndex + 1)",
                    characterOffset: nil,
                    text: text,
                    wordCount: text.split(whereSeparator: \.isWhitespace).count,
                    createdAt: .now
                )
            )
        }
        let excerpt = passages.lazy.map(\.text).first(where: { !$0.isEmpty }).map(Self.excerpt) ?? ""
        return DocumentIndexResult(
            passages: passages,
            title: pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
            author: pdf.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String,
            expectedPassageCount: pdf.pageCount,
            excerpt: excerpt
        )
    }

    private static func indexText(document: FuzzyDocument, url: URL, markdown: Bool) throws -> DocumentIndexResult {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard var text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
        else {
            throw DocumentImportError.unreadableFile
        }
        if markdown, let attributed = try? AttributedString(markdown: text) {
            text = String(attributed.characters)
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.noReadableText
        }
        let passages = chunk(text: text, documentID: document.id, locatorPrefix: "Section")
        return DocumentIndexResult(
            passages: passages,
            title: nil,
            author: nil,
            expectedPassageCount: passages.count,
            excerpt: excerpt(text)
        )
    }

    static func chunk(text: String, documentID: UUID, locatorPrefix: String) -> [Passage] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let nsText = normalized as NSString
        let targetLength = 2_400
        var offset = 0
        var displayOffset = 0
        var ordinal = 0
        var passages: [Passage] = []

        while offset < nsText.length {
            var length = min(targetLength, nsText.length - offset)
            if offset + length < nsText.length {
                let searchRange = NSRange(location: offset + max(1_200, length - 500), length: min(500, nsText.length - (offset + max(1_200, length - 500))))
                let breakRange = nsText.range(of: "\n", options: .backwards, range: searchRange)
                if breakRange.location != NSNotFound {
                    length = breakRange.location - offset + breakRange.length
                }
            }
            let range = NSRange(location: offset, length: max(1, length))
            let chunk = nsText.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty {
                passages.append(
                    Passage(
                        id: UUID(),
                        documentID: documentID,
                        ordinal: ordinal,
                        pageNumber: nil,
                        locatorLabel: "\(locatorPrefix) \(ordinal + 1)",
                        characterOffset: displayOffset,
                        text: chunk,
                        wordCount: chunk.split(whereSeparator: \.isWhitespace).count,
                        createdAt: .now
                    )
                )
                displayOffset += (chunk as NSString).length + 2
                ordinal += 1
            }
            offset += max(1, length)
        }
        return passages
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1_048_576) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func excerpt(_ text: String) -> String {
        let compact = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(compact.prefix(260))
    }
}

private enum EPUBTextExtractor {
    static func index(document: FuzzyDocument, url: URL) throws -> DocumentIndexResult {
        let archive = try Archive(url: url, accessMode: .read)
        let containerData = try data(at: "META-INF/container.xml", in: archive)
        let containerParser = EPUBContainerParser()
        guard containerParser.parse(containerData), let packagePath = containerParser.packagePath else {
            throw DocumentImportError.invalidEPUB("missing package manifest")
        }

        let packageData = try data(at: packagePath, in: archive)
        let packageParser = EPUBPackageParser()
        guard packageParser.parse(packageData) else {
            throw DocumentImportError.invalidEPUB("invalid package manifest")
        }

        let packageDirectory = (packagePath as NSString).deletingLastPathComponent
        var fullText = ""
        for idref in packageParser.spine {
            guard let href = packageParser.manifest[idref] else { continue }
            let decodedHref = href.removingPercentEncoding ?? href
            let resourcePath = decodedHref
                .split(whereSeparator: { $0 == "#" || $0 == "?" })
                .first
                .map(String.init) ?? decodedHref
            let entryPath = packageDirectory.isEmpty
                ? resourcePath
                : (packageDirectory as NSString).appendingPathComponent(resourcePath)
            guard let chapterData = try? data(at: standardized(entryPath), in: archive) else { continue }
            let text = htmlText(chapterData)
            if !text.isEmpty {
                fullText += text + "\n\n"
            }
        }

        guard !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.invalidEPUB("no readable spine content")
        }
        let passages = DocumentImportService.chunk(
            text: fullText,
            documentID: document.id,
            locatorPrefix: "Location"
        )
        return DocumentIndexResult(
            passages: passages,
            title: packageParser.title,
            author: packageParser.author,
            expectedPassageCount: passages.count,
            excerpt: String(fullText.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(260))
        )
    }

    private static func data(at path: String, in archive: Archive) throws -> Data {
        guard let entry = archive.first(where: { standardized($0.path) == standardized(path) }) else {
            throw DocumentImportError.invalidEPUB("missing \(path)")
        }
        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("fuzzy-epub-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        _ = try archive.extract(entry, to: temporaryURL)
        return try Data(contentsOf: temporaryURL)
    }

    private static func htmlText(_ data: Data) -> String {
        let parser = EPUBContentParser()
        guard parser.parse(data) else { return "" }
        return parser.text
    }

    private static func standardized(_ path: String) -> String {
        (path as NSString).standardizingPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

private final class EPUBContentParser: NSObject, XMLParserDelegate {
    private static let ignoredElements: Set<String> = ["script", "style", "svg"]
    private static let blockElements: Set<String> = [
        "article", "aside", "blockquote", "body", "br", "div", "h1", "h2", "h3", "h4", "h5", "h6",
        "header", "li", "main", "nav", "ol", "p", "section", "table", "td", "th", "tr", "ul"
    ]

    private var buffer = ""
    private var ignoredDepth = 0

    var text: String {
        buffer
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    func parse(_ data: Data) -> Bool {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        return parser.parse()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = normalizedName(elementName)
        if ignoredDepth > 0 {
            ignoredDepth += 1
        } else if Self.ignoredElements.contains(name) {
            ignoredDepth = 1
        } else if Self.blockElements.contains(name) {
            appendBoundary()
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if ignoredDepth == 0 { buffer += string }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if ignoredDepth > 0 {
            ignoredDepth -= 1
        } else if Self.blockElements.contains(normalizedName(elementName)) {
            appendBoundary()
        }
    }

    private func appendBoundary() {
        if !buffer.hasSuffix("\n") { buffer += "\n" }
    }

    private func normalizedName(_ elementName: String) -> String {
        elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
    }
}

private final class EPUBContainerParser: NSObject, XMLParserDelegate {
    private(set) var packagePath: String?

    func parse(_ data: Data) -> Bool {
        let parser = XMLParser(data: data)
        parser.delegate = self
        return parser.parse()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if elementName.lowercased().hasSuffix("rootfile") {
            packagePath = attributeDict["full-path"]
        }
    }
}

private final class EPUBPackageParser: NSObject, XMLParserDelegate {
    private(set) var title: String?
    private(set) var author: String?
    private(set) var manifest: [String: String] = [:]
    private(set) var spine: [String] = []
    private var activeMetadataElement: String?
    private var buffer = ""

    func parse(_ data: Data) -> Bool {
        let parser = XMLParser(data: data)
        parser.delegate = self
        return parser.parse()
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
        switch name {
        case "title", "creator":
            activeMetadataElement = name
            buffer = ""
        case "item":
            if let id = attributeDict["id"], let href = attributeDict["href"] {
                manifest[id] = href
            }
        case "itemref":
            if let idref = attributeDict["idref"] { spine.append(idref) }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if activeMetadataElement != nil { buffer += string }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.split(separator: ":").last.map(String.init)?.lowercased() ?? elementName.lowercased()
        guard name == activeMetadataElement else { return }
        let value = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "title", !value.isEmpty { title = value }
        if name == "creator", !value.isEmpty { author = value }
        activeMetadataElement = nil
        buffer = ""
    }
}
