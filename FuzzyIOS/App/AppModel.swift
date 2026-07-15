import Foundation
import SwiftUI

struct ImportActivity: Identifiable, Equatable {
    let id = UUID()
    var fileName: String
    var stage: String
    var completed: Int
    var total: Int
}

struct AppNotice: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var message: String
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var documents: [FuzzyDocument]
    @Published private(set) var highlights: [FuzzyHighlight]
    @Published private(set) var atlasNodes: [AtlasNode]
    @Published private(set) var settings: AppSettings
    @Published private(set) var pendingSyncOperationCount = 0
    @Published var activeDocumentID: FuzzyDocument.ID?
    @Published var importActivity: ImportActivity?
    @Published var notice: AppNotice?
    @Published private(set) var isLoading = false

    private let store: SQLiteStore?
    private let importer = DocumentImportService()
    private let askService = GroundedAskService()
    private let atlasBuilder = AtlasBuilder()
    private var startupTask: Task<Void, Never>?
    private var positionSaveTask: Task<Void, Never>?

    init(store: SQLiteStore? = nil, previewData: Bool = false) {
        if previewData {
            self.store = nil
            documents = FuzzyDocument.samples
            highlights = FuzzyHighlight.samples
            atlasNodes = AtlasNode.samples
            settings = .defaults
            activeDocumentID = FuzzyDocument.samples.first?.id
        } else {
            self.store = store ?? (try? SQLiteStore())
            documents = []
            highlights = []
            atlasNodes = []
            settings = .defaults
            activeDocumentID = nil
            if self.store == nil {
                notice = AppNotice(
                    title: "Local library unavailable",
                    message: "Fuzzy could not open its on-device database. Restart the app and try again."
                )
            }
        }
    }

    deinit {
        startupTask?.cancel()
        positionSaveTask?.cancel()
    }

    static let preview = AppModel(previewData: true)

    var reviewCards: [ReviewCard] {
        highlights
            .filter(\.isDue)
            .sorted { lhs, rhs in
                if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite }
                return lhs.dueAt < rhs.dueAt
            }
            .map(ReviewCard.init(highlight:))
    }

    var activeDocument: FuzzyDocument? {
        guard let activeDocumentID else { return documents.first }
        return documents.first(where: { $0.id == activeDocumentID })
    }

    func start() async {
        if let startupTask {
            await startupTask.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.reload()
            await self.processSharedInbox()
        }
        startupTask = task
        await task.value
    }

    func importOpenedURL(_ url: URL) async {
        guard url.isFileURL else { return }
        await start()
        await importFiles([url])
    }

    func reload() async {
        guard let store else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedDocuments = store.loadDocuments()
            async let loadedHighlights = store.loadHighlights()
            async let loadedSettings = store.loadSettings()
            async let loadedOps = store.pendingSyncOperations()
            let (documents, highlights, settings, operations) = try await (
                loadedDocuments,
                loadedHighlights,
                loadedSettings,
                loadedOps
            )
            self.documents = documents
            self.highlights = highlights
            self.settings = settings
            pendingSyncOperationCount = operations.count
            if activeDocumentID == nil || !documents.contains(where: { $0.id == activeDocumentID }) {
                activeDocumentID = documents.first?.id
            }
        } catch {
            show(error, title: "Could not load Fuzzy")
        }
    }

    @discardableResult
    func importFiles(_ urls: [URL]) async -> [URL] {
        guard let store, !urls.isEmpty else { return [] }
        var acceptedURLs: [URL] = []
        for (index, url) in urls.enumerated() {
            importActivity = ImportActivity(
                fileName: url.lastPathComponent,
                stage: "Inspecting",
                completed: index,
                total: urls.count
            )
            do {
                let inspection = try await importer.inspect(url)
                if let duplicate = try await store.document(withHash: inspection.fileHash) {
                    activeDocumentID = duplicate.id
                    acceptedURLs.append(url)
                    notice = AppNotice(
                        title: "Already in your library",
                        message: "\(duplicate.title) has the same file contents, so Fuzzy opened the existing copy."
                    )
                    continue
                }

                importActivity?.stage = "Copying"
                var document = try await importer.copyIntoLibrary(inspection)
                try await store.saveDocument(document, operation: .create)
                documents.insert(document, at: 0)
                activeDocumentID = document.id

                importActivity?.stage = "Indexing"
                document = await indexDocument(document)
                if let localIndex = documents.firstIndex(where: { $0.id == document.id }) {
                    documents[localIndex] = document
                }
                acceptedURLs.append(url)
            } catch {
                show(error, title: "Import failed")
            }
        }
        importActivity = nil
        await refreshPendingSyncCount()
        return acceptedURLs
    }

    @discardableResult
    func indexDocument(_ document: FuzzyDocument) async -> FuzzyDocument {
        guard let store else { return document }
        var updated = document
        updated.indexState = .indexing
        updated.updatedAt = .now
        replaceDocumentInMemory(updated)
        try? await store.updateDocumentIndex(
            id: updated.id,
            state: .indexing,
            indexedCount: updated.indexedPassageCount,
            expectedCount: updated.expectedPassageCount,
            excerpt: updated.sampleExcerpt
        )

        do {
            let result = try await importer.index(updated)
            try await store.replacePassages(documentID: updated.id, passages: result.passages)
            if let title = result.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                updated.title = title
            }
            if let author = result.author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
                updated.author = author
            }
            updated.indexState = .ready
            updated.indexedPassageCount = result.passages.count
            updated.expectedPassageCount = result.expectedPassageCount
            updated.pageCount = updated.kind == .pdf ? result.expectedPassageCount : updated.pageCount
            updated.sampleExcerpt = result.excerpt
            updated.updatedAt = .now
            try await store.saveDocument(updated, operation: .update)
            replaceDocumentInMemory(updated)
            return updated
        } catch {
            updated.indexState = .failed
            updated.updatedAt = .now
            try? await store.updateDocumentIndex(
                id: updated.id,
                state: .failed,
                indexedCount: updated.indexedPassageCount,
                expectedCount: updated.expectedPassageCount,
                excerpt: updated.sampleExcerpt
            )
            replaceDocumentInMemory(updated)
            show(error, title: "Indexing needs attention")
            return updated
        }
    }

    func retryIndexing(_ document: FuzzyDocument) async {
        _ = await indexDocument(document)
        await refreshPendingSyncCount()
    }

    func passages(for documentID: UUID) async -> [Passage] {
        guard let store else {
            return (try? await PreviewLocalStore().loadPassages(documentID: documentID)) ?? []
        }
        do {
            return try await store.loadPassages(documentID: documentID)
        } catch {
            show(error, title: "Could not open indexed text")
            return []
        }
    }

    func highlights(for documentID: UUID) -> [FuzzyHighlight] {
        highlights.filter { $0.documentID == documentID }
    }

    func scheduleReadingPosition(
        documentID: UUID,
        progress: Double,
        pageNumber: Int?,
        characterOffset: Int?
    ) {
        let clamped = min(max(progress, 0), 1)
        if let index = documents.firstIndex(where: { $0.id == documentID }) {
            documents[index].readingProgress = clamped
            documents[index].currentPage = pageNumber
            documents[index].lastOpenedAt = .now
        }
        activeDocumentID = documentID

        positionSaveTask?.cancel()
        let position = ReadingPosition(
            documentID: documentID,
            progress: clamped,
            pageNumber: pageNumber,
            characterOffset: characterOffset,
            updatedAt: .now
        )
        positionSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled, let self, let store = self.store else { return }
            do {
                try await store.updateReadingPosition(position)
                await self.refreshPendingSyncCount()
            } catch {
                self.show(error, title: "Could not save reading position")
            }
        }
    }

    func createHighlight(
        document: FuzzyDocument,
        text: String,
        locator: SourceLocator,
        note: String,
        tags: [String],
        color: HighlightColor,
        isFavorite: Bool
    ) async -> FuzzyHighlight? {
        guard let store else { return nil }
        let cleanedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedText.isEmpty else {
            notice = AppNotice(title: "Select a passage", message: "Select text in the reader before creating a highlight.")
            return nil
        }
        let now = Date()
        let highlight = FuzzyHighlight(
            id: UUID(),
            documentID: document.id,
            documentTitle: document.title,
            text: cleanedText,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            tags: normalizedTags(tags),
            color: color,
            isFavorite: isFavorite,
            locator: locator,
            ease: 2.5,
            intervalDays: 0,
            repetitions: 0,
            dueAt: now,
            lastReviewedAt: nil,
            createdAt: now,
            updatedAt: now
        )
        do {
            try await store.saveHighlight(highlight, operation: .create)
            highlights.insert(highlight, at: 0)
            await refreshPendingSyncCount()
            return highlight
        } catch {
            show(error, title: "Could not save highlight")
            return nil
        }
    }

    func updateHighlight(_ highlight: FuzzyHighlight) async {
        guard let store else { return }
        var updated = highlight
        updated.tags = normalizedTags(updated.tags)
        updated.updatedAt = .now
        do {
            try await store.saveHighlight(updated, operation: .update)
            replaceHighlightInMemory(updated)
            await refreshPendingSyncCount()
        } catch {
            show(error, title: "Could not update highlight")
        }
    }

    func deleteHighlight(_ highlight: FuzzyHighlight) async {
        guard let store else { return }
        do {
            try await store.deleteHighlight(highlight)
            highlights.removeAll { $0.id == highlight.id }
            await refreshPendingSyncCount()
        } catch {
            show(error, title: "Could not delete highlight")
        }
    }

    func grade(_ card: ReviewCard, as grade: ReviewGrade) async {
        guard let store else { return }
        let updated = ReviewScheduler.applying(grade, to: card.highlight)
        do {
            try await store.recordReview(highlight: updated, grade: grade)
            replaceHighlightInMemory(updated)
            await refreshPendingSyncCount()
        } catch {
            show(error, title: "Could not save review")
        }
    }

    func ask(document: FuzzyDocument, question: String) async -> GroundedAnswer {
        let passages = await passages(for: document.id)
        let answer = askService.answer(
            question: question,
            document: document,
            passages: passages,
            mode: settings.aiMode
        )
        if let store {
            try? await store.recordAIResponse(answer)
        }
        return answer
    }

    func buildAtlas(for document: FuzzyDocument) async {
        let passages = await passages(for: document.id)
        atlasNodes = atlasBuilder.build(document: document, passages: passages)
    }

    func exportHighlights(_ selection: [FuzzyHighlight]? = nil) -> URL? {
        do {
            return try MarkdownExporter.makeFile(
                highlights: selection ?? highlights,
                includePassageText: settings.includeSensitiveTextInExports
            )
        } catch {
            show(error, title: "Could not export highlights")
            return nil
        }
    }

    func updateSettings(_ newSettings: AppSettings) async {
        guard let store else {
            settings = newSettings
            return
        }
        do {
            try await store.saveSettings(newSettings)
            settings = newSettings
            await refreshPendingSyncCount()
        } catch {
            show(error, title: "Could not save settings")
        }
    }

    func deleteDocument(_ document: FuzzyDocument) async {
        guard let store else { return }
        do {
            try importer.removeLocalFile(for: document)
            try await store.deleteDocument(id: document.id, stableID: document.stableID)
            documents.removeAll { $0.id == document.id }
            highlights.removeAll { $0.documentID == document.id }
            if activeDocumentID == document.id { activeDocumentID = documents.first?.id }
            await refreshPendingSyncCount()
        } catch {
            show(error, title: "Could not remove document")
        }
    }

    func deleteAllLocalData() async {
        guard let store else { return }
        do {
            let libraryURL = try AppPaths.library()
            let files = try FileManager.default.contentsOfDirectory(
                at: libraryURL,
                includingPropertiesForKeys: nil
            )
            for file in files { try? FileManager.default.removeItem(at: file) }
            try await store.deleteAllData()
            documents = []
            highlights = []
            atlasNodes = []
            settings = .defaults
            pendingSyncOperationCount = 0
            activeDocumentID = nil
        } catch {
            show(error, title: "Could not erase local data")
        }
    }

    func createWelcomeDocument() async {
        let text = """
        Fuzzy is a local-first reading workspace for documents you own.

        Select any passage in this reader and save it as a highlight. Every highlight becomes a memory object that can return in Daily Review. Ask uses only indexed passages from the current document and always exposes its citations.

        Import a PDF, EPUB, Markdown file, or plain-text document from Files when you are ready. Your source files stay on this device. The pending sync queue stores operations locally, but no backend is contacted in this build.

        Atlas is deliberately source-backed. It extracts recurring concepts from indexed passages and shows exactly where each concept came from. If indexing is incomplete, Fuzzy says so instead of presenting partial coverage as a complete map.
        """
        let temporaryURL = FileManager.default.temporaryDirectory.appendingPathComponent("Welcome to Fuzzy.txt")
        do {
            try text.write(to: temporaryURL, atomically: true, encoding: .utf8)
            await importFiles([temporaryURL])
            try? FileManager.default.removeItem(at: temporaryURL)
        } catch {
            show(error, title: "Could not create the sample")
        }
    }

    private func processSharedInbox() async {
        do {
            guard let inbox = try AppPaths.sharedInbox() else { return }
            let files = try FileManager.default.contentsOfDirectory(
                at: inbox,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            guard !files.isEmpty else { return }
            let acceptedFiles = await importFiles(files)
            for file in acceptedFiles { try? FileManager.default.removeItem(at: file) }
        } catch {
            show(error, title: "Shared import failed")
        }
    }

    private func normalizedTags(_ tags: [String]) -> [String] {
        Array(
            Set(
                tags
                    .flatMap { $0.split(separator: ",").map(String.init) }
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .filter { !$0.isEmpty }
            )
        ).sorted()
    }

    private func replaceDocumentInMemory(_ document: FuzzyDocument) {
        if let index = documents.firstIndex(where: { $0.id == document.id }) {
            documents[index] = document
        }
    }

    private func replaceHighlightInMemory(_ highlight: FuzzyHighlight) {
        if let index = highlights.firstIndex(where: { $0.id == highlight.id }) {
            highlights[index] = highlight
        }
    }

    private func refreshPendingSyncCount() async {
        guard let store else { return }
        if let operations = try? await store.pendingSyncOperations() {
            pendingSyncOperationCount = operations.count
        }
    }

    private func show(_ error: Error, title: String) {
        notice = AppNotice(title: title, message: error.localizedDescription)
    }
}
