import Foundation
import SQLite3

enum SQLiteStoreError: LocalizedError {
    case openFailed(String)
    case statementFailed(String)
    case executionFailed(String)
    case decodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let message): "Could not open the local library: \(message)"
        case .statementFailed(let message): "Could not prepare a local database operation: \(message)"
        case .executionFailed(let message): "Could not update the local library: \(message)"
        case .decodingFailed(let message): "Could not read local library data: \(message)"
        }
    }
}

actor SQLiteStore: LocalStore {
    private let database: OpaquePointer
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let dateFormatter: ISO8601DateFormatter
    private let deviceID: String
    private var clockCounter = 0

    init(databaseURL: URL? = nil, deviceID: String? = nil) throws {
        let resolvedURL = try databaseURL ?? AppPaths.database()
        try FileManager.default.createDirectory(
            at: resolvedURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        var handle: OpaquePointer?
        guard sqlite3_open_v2(
            resolvedURL.path,
            &handle,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
            if let handle { sqlite3_close(handle) }
            throw SQLiteStoreError.openFailed(message)
        }
        database = handle

        let jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        encoder = jsonEncoder

        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
        decoder = jsonDecoder

        dateFormatter = ISO8601DateFormatter()
        self.deviceID = deviceID ?? DeviceIdentity.current

        sqlite3_busy_timeout(handle, 3_000)
        try Self.execute(on: handle, sql: "PRAGMA foreign_keys = ON;")
        try Self.execute(on: handle, sql: "PRAGMA journal_mode = WAL;")
        try Self.execute(on: handle, sql: Self.schema)
    }

    deinit {
        sqlite3_close(database)
    }

    func loadDocuments() throws -> [FuzzyDocument] {
        try query(Self.documentSelect + " ORDER BY COALESCE(last_opened_at, imported_at) DESC;") { statement in
            try decodeDocument(statement)
        }
    }

    func document(withHash hash: String) throws -> FuzzyDocument? {
        try queryOne(Self.documentSelect + " WHERE file_hash = ? LIMIT 1;", bindings: [.text(hash)]) { statement in
            try decodeDocument(statement)
        }
    }

    func document(id: UUID) throws -> FuzzyDocument? {
        try queryOne(Self.documentSelect + " WHERE id = ? LIMIT 1;", bindings: [.text(id.uuidString)]) { statement in
            try decodeDocument(statement)
        }
    }

    func saveDocument(_ document: FuzzyDocument, operation: SyncOperationKind) throws {
        try transaction {
            try writeDocument(document)
            try enqueue(
                entityType: .document,
                entityID: document.stableID,
                operation: operation,
                payloadJSON: try encodeJSON(document)
            )
        }
    }

    func updateDocumentIndex(
        id: UUID,
        state: DocumentIndexState,
        indexedCount: Int,
        expectedCount: Int?,
        excerpt: String
    ) throws {
        let updatedAt = Date()
        try run(
            """
            UPDATE documents
            SET index_state = ?, indexed_passage_count = ?, expected_passage_count = ?,
                sample_excerpt = ?, updated_at = ?
            WHERE id = ?;
            """,
            bindings: [
                .text(state.rawValue), .integer(Int64(indexedCount)), .optionalInteger(expectedCount.map(Int64.init)),
                .text(excerpt), .text(dateString(updatedAt)), .text(id.uuidString)
            ]
        )
    }

    func updateReadingPosition(_ position: ReadingPosition) throws {
        try transaction {
            try run(
                """
                INSERT INTO reading_positions(document_id, progress, page_number, character_offset, updated_at)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(document_id) DO UPDATE SET
                    progress = excluded.progress,
                    page_number = excluded.page_number,
                    character_offset = excluded.character_offset,
                    updated_at = excluded.updated_at;
                """,
                bindings: [
                    .text(position.documentID.uuidString), .double(position.progress),
                    .optionalInteger(position.pageNumber.map(Int64.init)),
                    .optionalInteger(position.characterOffset.map(Int64.init)),
                    .text(dateString(position.updatedAt))
                ]
            )
            try run(
                """
                UPDATE documents
                SET reading_progress = ?, current_page = ?, last_opened_at = ?, updated_at = ?
                WHERE id = ?;
                """,
                bindings: [
                    .double(position.progress), .optionalInteger(position.pageNumber.map(Int64.init)),
                    .text(dateString(position.updatedAt)), .text(dateString(position.updatedAt)),
                    .text(position.documentID.uuidString)
                ]
            )
            try enqueue(
                entityType: .readingPosition,
                entityID: "position_\(position.documentID.uuidString)",
                operation: .update,
                payloadJSON: try encodeJSON(position)
            )
        }
    }

    func deleteDocument(id: UUID, stableID: String) throws {
        try transaction {
            try run("DELETE FROM documents WHERE id = ?;", bindings: [.text(id.uuidString)])
            try enqueue(
                entityType: .document,
                entityID: stableID,
                operation: .delete,
                payloadJSON: "{\"id\":\"\(stableID)\"}"
            )
        }
    }

    func loadPassages(documentID: UUID) throws -> [Passage] {
        try query(
            """
            SELECT id, document_id, ordinal, page_number, locator_label, character_offset,
                   text_content, word_count, created_at
            FROM passages WHERE document_id = ? ORDER BY ordinal ASC;
            """,
            bindings: [.text(documentID.uuidString)]
        ) { statement in
            Passage(
                id: try uuidColumn(statement, 0),
                documentID: try uuidColumn(statement, 1),
                ordinal: Int(sqlite3_column_int64(statement, 2)),
                pageNumber: optionalInt(statement, 3),
                locatorLabel: stringColumn(statement, 4),
                characterOffset: optionalInt(statement, 5),
                text: stringColumn(statement, 6),
                wordCount: Int(sqlite3_column_int64(statement, 7)),
                createdAt: try dateColumn(statement, 8)
            )
        }
    }

    func replacePassages(documentID: UUID, passages: [Passage]) throws {
        try transaction {
            try run("DELETE FROM passages WHERE document_id = ?;", bindings: [.text(documentID.uuidString)])
            for passage in passages {
                try run(
                    """
                    INSERT INTO passages(
                        id, document_id, ordinal, page_number, locator_label, character_offset,
                        text_content, word_count, created_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
                    """,
                    bindings: [
                        .text(passage.id.uuidString), .text(passage.documentID.uuidString),
                        .integer(Int64(passage.ordinal)), .optionalInteger(passage.pageNumber.map(Int64.init)),
                        .text(passage.locatorLabel), .optionalInteger(passage.characterOffset.map(Int64.init)),
                        .text(passage.text), .integer(Int64(passage.wordCount)),
                        .text(dateString(passage.createdAt))
                    ]
                )
            }
        }
    }

    func searchPassages(documentID: UUID, query searchText: String, limit: Int = 12) throws -> [Passage] {
        let terms = searchText
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 2 }

        guard !terms.isEmpty else {
            return Array(try loadPassages(documentID: documentID).prefix(limit))
        }

        let passages = try loadPassages(documentID: documentID)
        var scored: [(passage: Passage, score: Int)] = []
        scored.reserveCapacity(passages.count)
        for passage in passages {
            let lowered = passage.text.lowercased()
            var score = 0
            for term in terms {
                score += max(0, lowered.components(separatedBy: term).count - 1)
            }
            if score > 0 { scored.append((passage, score)) }
        }
        scored.sort { lhs, rhs in
            lhs.score == rhs.score
                ? lhs.passage.ordinal < rhs.passage.ordinal
                : lhs.score > rhs.score
        }
        return scored.prefix(limit).map(\.passage)
    }

    func loadHighlights() throws -> [FuzzyHighlight] {
        try query(Self.highlightSelect + " ORDER BY is_favorite DESC, created_at DESC;") { statement in
            try decodeHighlight(statement)
        }
    }

    func saveHighlight(_ highlight: FuzzyHighlight, operation: SyncOperationKind) throws {
        try transaction {
            try writeHighlight(highlight)
            try enqueue(
                entityType: .highlight,
                entityID: "hl_\(highlight.id.uuidString)",
                operation: operation,
                payloadJSON: try encodeJSON(highlight)
            )
        }
    }

    func deleteHighlight(_ highlight: FuzzyHighlight) throws {
        try transaction {
            try run("DELETE FROM highlights WHERE id = ?;", bindings: [.text(highlight.id.uuidString)])
            try enqueue(
                entityType: .highlight,
                entityID: "hl_\(highlight.id.uuidString)",
                operation: .delete,
                payloadJSON: "{\"id\":\"hl_\(highlight.id.uuidString)\"}"
            )
        }
    }

    func recordReview(highlight: FuzzyHighlight, grade: ReviewGrade) throws {
        struct ReviewPayload: Codable {
            let highlightID: UUID
            let grade: ReviewGrade
            let reviewedAt: Date
            let reviewState: FuzzyHighlight
        }

        try transaction {
            try writeHighlight(highlight)
            let eventID = UUID()
            let payload = ReviewPayload(
                highlightID: highlight.id,
                grade: grade,
                reviewedAt: highlight.lastReviewedAt ?? .now,
                reviewState: highlight
            )
            try enqueue(
                id: eventID,
                entityType: .reviewEvent,
                entityID: "review_\(eventID.uuidString)",
                operation: .create,
                payloadJSON: try encodeJSON(payload)
            )
        }
    }

    func loadSettings() throws -> AppSettings {
        let storedJSON: String? = try queryOne(
            "SELECT value FROM settings WHERE key = 'app_settings' LIMIT 1;",
            decode: { statement in stringColumn(statement, 0) }
        )
        guard let json = storedJSON else {
            return .defaults
        }
        guard let data = json.data(using: .utf8) else {
            throw SQLiteStoreError.decodingFailed("Settings JSON was not UTF-8")
        }
        return try decoder.decode(AppSettings.self, from: data)
    }

    func saveSettings(_ settings: AppSettings) throws {
        let json = try encodeJSON(settings)
        try transaction {
            try run(
                """
                INSERT INTO settings(key, value, updated_at) VALUES ('app_settings', ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at;
                """,
                bindings: [.text(json), .text(dateString(.now))]
            )
            try enqueue(
                entityType: .settings,
                entityID: "settings_app",
                operation: .update,
                payloadJSON: json
            )
        }
    }

    func recordAIResponse(_ response: GroundedAnswer) throws {
        try run(
            """
            INSERT INTO ai_responses(id, document_id, question, answer, citations_json, mode, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?);
            """,
            bindings: [
                .text(response.id.uuidString), .text(response.documentID.uuidString),
                .text(response.question), .text(response.answer),
                .text(try encodeJSON(response.citations)), .text(response.mode.rawValue),
                .text(dateString(response.createdAt))
            ]
        )
    }

    func pendingSyncOperations() throws -> [SyncOp] {
        try query(
            """
            SELECT id, device_id, entity_type, entity_id, operation, payload_json, hlc, state, created_at
            FROM sync_ops WHERE state = 'pending' ORDER BY created_at ASC;
            """
        ) { statement in
            guard
                let entityType = SyncEntityType(rawValue: stringColumn(statement, 2)),
                let operation = SyncOperationKind(rawValue: stringColumn(statement, 4)),
                let state = SyncOperationState(rawValue: stringColumn(statement, 7))
            else {
                throw SQLiteStoreError.decodingFailed("Unknown sync operation value")
            }
            return SyncOp(
                id: try uuidColumn(statement, 0),
                deviceID: stringColumn(statement, 1),
                entityType: entityType,
                entityID: stringColumn(statement, 3),
                operation: operation,
                payloadJSON: stringColumn(statement, 5),
                hybridLogicalClock: stringColumn(statement, 6),
                state: state,
                createdAt: try dateColumn(statement, 8)
            )
        }
    }

    func deleteAllData() throws {
        try transaction {
            try run("DELETE FROM ai_responses;")
            try run("DELETE FROM highlights;")
            try run("DELETE FROM passages;")
            try run("DELETE FROM reading_positions;")
            try run("DELETE FROM documents;")
            try run("DELETE FROM sync_ops;")
            try run("DELETE FROM settings;")
        }
    }

    private func writeDocument(_ document: FuzzyDocument) throws {
        try run(
            """
            INSERT INTO documents(
                id, stable_id, title, author, file_type, file_name, relative_path, file_hash,
                file_size, imported_at, updated_at, last_opened_at, reading_progress, current_page,
                page_count, index_state, indexed_passage_count, expected_passage_count, sample_excerpt
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                stable_id = excluded.stable_id, title = excluded.title, author = excluded.author,
                file_type = excluded.file_type, file_name = excluded.file_name,
                relative_path = excluded.relative_path, file_hash = excluded.file_hash,
                file_size = excluded.file_size, updated_at = excluded.updated_at,
                last_opened_at = excluded.last_opened_at, reading_progress = excluded.reading_progress,
                current_page = excluded.current_page, page_count = excluded.page_count,
                index_state = excluded.index_state, indexed_passage_count = excluded.indexed_passage_count,
                expected_passage_count = excluded.expected_passage_count,
                sample_excerpt = excluded.sample_excerpt;
            """,
            bindings: [
                .text(document.id.uuidString), .text(document.stableID), .text(document.title),
                .optionalText(document.author), .text(document.kind.rawValue), .text(document.fileName),
                .text(document.relativePath), .text(document.fileHash), .integer(document.fileSize),
                .text(dateString(document.importedAt)), .text(dateString(document.updatedAt)),
                .optionalText(document.lastOpenedAt.map(dateString)), .double(document.readingProgress),
                .optionalInteger(document.currentPage.map(Int64.init)),
                .optionalInteger(document.pageCount.map(Int64.init)), .text(document.indexState.rawValue),
                .integer(Int64(document.indexedPassageCount)),
                .optionalInteger(document.expectedPassageCount.map(Int64.init)),
                .text(document.sampleExcerpt)
            ]
        )
    }

    private func decodeDocument(_ statement: OpaquePointer) throws -> FuzzyDocument {
        guard
            let kind = FuzzyDocumentKind(rawValue: stringColumn(statement, 4)),
            let indexState = DocumentIndexState(rawValue: stringColumn(statement, 15))
        else {
            throw SQLiteStoreError.decodingFailed("Unknown document type or indexing state")
        }
        return FuzzyDocument(
            id: try uuidColumn(statement, 0),
            stableID: stringColumn(statement, 1),
            title: stringColumn(statement, 2),
            author: optionalString(statement, 3),
            kind: kind,
            fileName: stringColumn(statement, 5),
            relativePath: stringColumn(statement, 6),
            fileHash: stringColumn(statement, 7),
            fileSize: sqlite3_column_int64(statement, 8),
            importedAt: try dateColumn(statement, 9),
            updatedAt: try dateColumn(statement, 10),
            lastOpenedAt: try optionalDateColumn(statement, 11),
            readingProgress: sqlite3_column_double(statement, 12),
            currentPage: optionalInt(statement, 13),
            pageCount: optionalInt(statement, 14),
            indexState: indexState,
            indexedPassageCount: Int(sqlite3_column_int64(statement, 16)),
            expectedPassageCount: optionalInt(statement, 17),
            sampleExcerpt: stringColumn(statement, 18)
        )
    }

    private func writeHighlight(_ highlight: FuzzyHighlight) throws {
        try run(
            """
            INSERT INTO highlights(
                id, document_id, document_title, selected_text, note, tags_json, color,
                is_favorite, locator_json, ease, interval_days, repetitions, due_at,
                last_reviewed_at, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                document_title = excluded.document_title, selected_text = excluded.selected_text,
                note = excluded.note, tags_json = excluded.tags_json, color = excluded.color,
                is_favorite = excluded.is_favorite, locator_json = excluded.locator_json,
                ease = excluded.ease, interval_days = excluded.interval_days,
                repetitions = excluded.repetitions, due_at = excluded.due_at,
                last_reviewed_at = excluded.last_reviewed_at, updated_at = excluded.updated_at;
            """,
            bindings: [
                .text(highlight.id.uuidString), .text(highlight.documentID.uuidString),
                .text(highlight.documentTitle), .text(highlight.text), .text(highlight.note),
                .text(try encodeJSON(highlight.tags)), .text(highlight.color.rawValue),
                .integer(highlight.isFavorite ? 1 : 0), .text(try encodeJSON(highlight.locator)),
                .double(highlight.ease), .double(highlight.intervalDays),
                .integer(Int64(highlight.repetitions)), .text(dateString(highlight.dueAt)),
                .optionalText(highlight.lastReviewedAt.map(dateString)),
                .text(dateString(highlight.createdAt)), .text(dateString(highlight.updatedAt))
            ]
        )
    }

    private func decodeHighlight(_ statement: OpaquePointer) throws -> FuzzyHighlight {
        guard let color = HighlightColor(rawValue: stringColumn(statement, 6)) else {
            throw SQLiteStoreError.decodingFailed("Unknown highlight color")
        }
        let tags: [String] = try decodeJSON(stringColumn(statement, 5))
        let locator: SourceLocator = try decodeJSON(stringColumn(statement, 8))
        return FuzzyHighlight(
            id: try uuidColumn(statement, 0),
            documentID: try uuidColumn(statement, 1),
            documentTitle: stringColumn(statement, 2),
            text: stringColumn(statement, 3),
            note: stringColumn(statement, 4),
            tags: tags,
            color: color,
            isFavorite: sqlite3_column_int64(statement, 7) == 1,
            locator: locator,
            ease: sqlite3_column_double(statement, 9),
            intervalDays: sqlite3_column_double(statement, 10),
            repetitions: Int(sqlite3_column_int64(statement, 11)),
            dueAt: try dateColumn(statement, 12),
            lastReviewedAt: try optionalDateColumn(statement, 13),
            createdAt: try dateColumn(statement, 14),
            updatedAt: try dateColumn(statement, 15)
        )
    }

    private func enqueue(
        id: UUID = UUID(),
        entityType: SyncEntityType,
        entityID: String,
        operation: SyncOperationKind,
        payloadJSON: String
    ) throws {
        clockCounter += 1
        let createdAt = Date()
        let milliseconds = Int64(createdAt.timeIntervalSince1970 * 1_000)
        let hlc = "\(milliseconds)-\(clockCounter)-\(deviceID)"
        try run(
            """
            INSERT INTO sync_ops(
                id, device_id, entity_type, entity_id, operation, payload_json, hlc, state, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', ?);
            """,
            bindings: [
                .text(id.uuidString), .text(deviceID), .text(entityType.rawValue), .text(entityID),
                .text(operation.rawValue), .text(payloadJSON), .text(hlc), .text(dateString(createdAt))
            ]
        )
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE;")
        do {
            let result = try body()
            try run("COMMIT;")
            return result
        } catch {
            try? run("ROLLBACK;")
            throw error
        }
    }

    private func run(_ sql: String, bindings: [SQLiteBinding] = []) throws {
        try withStatement(sql, bindings: bindings) { statement in
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw SQLiteStoreError.executionFailed(errorMessage)
            }
        }
    }

    private func query<T>(
        _ sql: String,
        bindings: [SQLiteBinding] = [],
        decode: (OpaquePointer) throws -> T
    ) throws -> [T] {
        try withStatement(sql, bindings: bindings) { statement in
            var rows: [T] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    rows.append(try decode(statement))
                case SQLITE_DONE:
                    return rows
                default:
                    throw SQLiteStoreError.executionFailed(errorMessage)
                }
            }
        }
    }

    private func queryOne<T>(
        _ sql: String,
        bindings: [SQLiteBinding] = [],
        decode: (OpaquePointer) throws -> T
    ) throws -> T? {
        try withStatement(sql, bindings: bindings) { statement in
            switch sqlite3_step(statement) {
            case SQLITE_ROW: return try decode(statement)
            case SQLITE_DONE: return nil
            default: throw SQLiteStoreError.executionFailed(errorMessage)
            }
        }
    }

    private func withStatement<T>(
        _ sql: String,
        bindings: [SQLiteBinding],
        body: (OpaquePointer) throws -> T
    ) throws -> T {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw SQLiteStoreError.statementFailed(errorMessage)
        }
        defer { sqlite3_finalize(statement) }
        for (offset, binding) in bindings.enumerated() {
            try binding.apply(to: statement, index: Int32(offset + 1), errorMessage: errorMessage)
        }
        return try body(statement)
    }

    private func encodeJSON<T: Encodable>(_ value: T) throws -> String {
        let data = try encoder.encode(value)
        guard let json = String(data: data, encoding: .utf8) else {
            throw SQLiteStoreError.decodingFailed("Could not encode JSON as UTF-8")
        }
        return json
    }

    private func decodeJSON<T: Decodable>(_ json: String) throws -> T {
        guard let data = json.data(using: .utf8) else {
            throw SQLiteStoreError.decodingFailed("Stored JSON was not UTF-8")
        }
        return try decoder.decode(T.self, from: data)
    }

    private func dateString(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    private func dateColumn(_ statement: OpaquePointer, _ index: Int32) throws -> Date {
        let value = stringColumn(statement, index)
        guard let date = dateFormatter.date(from: value) else {
            throw SQLiteStoreError.decodingFailed("Invalid date: \(value)")
        }
        return date
    }

    private func optionalDateColumn(_ statement: OpaquePointer, _ index: Int32) throws -> Date? {
        guard let value = optionalString(statement, index) else { return nil }
        guard let date = dateFormatter.date(from: value) else {
            throw SQLiteStoreError.decodingFailed("Invalid date: \(value)")
        }
        return date
    }

    private func uuidColumn(_ statement: OpaquePointer, _ index: Int32) throws -> UUID {
        let value = stringColumn(statement, index)
        guard let id = UUID(uuidString: value) else {
            throw SQLiteStoreError.decodingFailed("Invalid UUID: \(value)")
        }
        return id
    }

    private func stringColumn(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let value = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: value)
    }

    private func optionalString(_ statement: OpaquePointer, _ index: Int32) -> String? {
        sqlite3_column_type(statement, index) == SQLITE_NULL ? nil : stringColumn(statement, index)
    }

    private func optionalInt(_ statement: OpaquePointer, _ index: Int32) -> Int? {
        sqlite3_column_type(statement, index) == SQLITE_NULL
            ? nil
            : Int(sqlite3_column_int64(statement, index))
    }

    private var errorMessage: String {
        String(cString: sqlite3_errmsg(database))
    }

    private static func execute(on database: OpaquePointer, sql: String) throws {
        var errorPointer: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(database, sql, nil, nil, &errorPointer) == SQLITE_OK else {
            let message = errorPointer.map { String(cString: $0) } ?? "Unknown SQLite error"
            sqlite3_free(errorPointer)
            throw SQLiteStoreError.executionFailed(message)
        }
    }

    private static let documentSelect = """
        SELECT id, stable_id, title, author, file_type, file_name, relative_path, file_hash,
               file_size, imported_at, updated_at, last_opened_at, reading_progress, current_page,
               page_count, index_state, indexed_passage_count, expected_passage_count, sample_excerpt
        FROM documents
        """

    private static let highlightSelect = """
        SELECT id, document_id, document_title, selected_text, note, tags_json, color,
               is_favorite, locator_json, ease, interval_days, repetitions, due_at,
               last_reviewed_at, created_at, updated_at
        FROM highlights
        """

    private static let schema = """
        CREATE TABLE IF NOT EXISTS documents(
            id TEXT PRIMARY KEY,
            stable_id TEXT NOT NULL UNIQUE,
            title TEXT NOT NULL,
            author TEXT,
            file_type TEXT NOT NULL,
            file_name TEXT NOT NULL,
            relative_path TEXT NOT NULL,
            file_hash TEXT NOT NULL UNIQUE,
            file_size INTEGER NOT NULL,
            imported_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            last_opened_at TEXT,
            reading_progress REAL NOT NULL DEFAULT 0,
            current_page INTEGER,
            page_count INTEGER,
            index_state TEXT NOT NULL DEFAULT 'queued',
            indexed_passage_count INTEGER NOT NULL DEFAULT 0,
            expected_passage_count INTEGER,
            sample_excerpt TEXT NOT NULL DEFAULT ''
        );

        CREATE TABLE IF NOT EXISTS passages(
            id TEXT PRIMARY KEY,
            document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            ordinal INTEGER NOT NULL,
            page_number INTEGER,
            locator_label TEXT NOT NULL,
            character_offset INTEGER,
            text_content TEXT NOT NULL,
            word_count INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            UNIQUE(document_id, ordinal)
        );
        CREATE INDEX IF NOT EXISTS idx_passages_document ON passages(document_id, ordinal);

        CREATE TABLE IF NOT EXISTS reading_positions(
            document_id TEXT PRIMARY KEY REFERENCES documents(id) ON DELETE CASCADE,
            progress REAL NOT NULL,
            page_number INTEGER,
            character_offset INTEGER,
            updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS highlights(
            id TEXT PRIMARY KEY,
            document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            document_title TEXT NOT NULL,
            selected_text TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            tags_json TEXT NOT NULL DEFAULT '[]',
            color TEXT NOT NULL,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            locator_json TEXT NOT NULL,
            ease REAL NOT NULL DEFAULT 2.5,
            interval_days REAL NOT NULL DEFAULT 0,
            repetitions INTEGER NOT NULL DEFAULT 0,
            due_at TEXT NOT NULL,
            last_reviewed_at TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_highlights_document ON highlights(document_id);
        CREATE INDEX IF NOT EXISTS idx_highlights_due ON highlights(due_at);

        CREATE TABLE IF NOT EXISTS ai_responses(
            id TEXT PRIMARY KEY,
            document_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            question TEXT NOT NULL,
            answer TEXT NOT NULL,
            citations_json TEXT NOT NULL,
            mode TEXT NOT NULL,
            created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS settings(
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS sync_ops(
            id TEXT PRIMARY KEY,
            device_id TEXT NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            operation TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            hlc TEXT NOT NULL,
            state TEXT NOT NULL DEFAULT 'pending',
            created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_sync_ops_state ON sync_ops(state, created_at);
        """
}

private enum SQLiteBinding {
    case text(String)
    case optionalText(String?)
    case integer(Int64)
    case optionalInteger(Int64?)
    case double(Double)

    func apply(to statement: OpaquePointer, index: Int32, errorMessage: String) throws {
        let result: Int32
        switch self {
        case .text(let value):
            result = sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
        case .optionalText(let value):
            if let value {
                result = sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
            } else {
                result = sqlite3_bind_null(statement, index)
            }
        case .integer(let value):
            result = sqlite3_bind_int64(statement, index, value)
        case .optionalInteger(let value):
            if let value {
                result = sqlite3_bind_int64(statement, index, value)
            } else {
                result = sqlite3_bind_null(statement, index)
            }
        case .double(let value):
            result = sqlite3_bind_double(statement, index, value)
        }
        guard result == SQLITE_OK else {
            throw SQLiteStoreError.executionFailed(errorMessage)
        }
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private enum DeviceIdentity {
    private static let key = "fuzzy.device.id"

    static var current: String {
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let value = "ios_\(UUID().uuidString.lowercased())"
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
}
