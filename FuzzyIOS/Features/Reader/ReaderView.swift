import SwiftUI

struct ReaderView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let document: FuzzyDocument
    let initialLocator: SourceLocator?

    @StateObject private var session: ReaderSession
    @State private var passages: [Passage] = []
    @State private var showingAsk = false
    @State private var showingHighlightComposer = false
    @State private var showingSearch = false
    @State private var showingReaderSettings = false
    @State private var showingDocumentHighlights = false
    @State private var showingInspector = false
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 7.0
    @AppStorage("reader.horizontalMargin") private var horizontalMargin = 24.0
    @AppStorage("reader.theme") private var themeRawValue = ReaderTheme.paper.rawValue

    init(document: FuzzyDocument, initialLocator: SourceLocator? = nil) {
        self.document = document
        self.initialLocator = initialLocator
        _session = StateObject(wrappedValue: ReaderSession(document: document, initialLocator: initialLocator))
    }

    private var liveDocument: FuzzyDocument {
        model.documents.first(where: { $0.id == document.id }) ?? document
    }

    private var documentHighlights: [FuzzyHighlight] {
        model.highlights(for: document.id)
    }

    private var readerTheme: ReaderTheme {
        ReaderTheme(rawValue: themeRawValue) ?? .paper
    }

    private var preferences: ReaderPreferences {
        ReaderPreferences(
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            horizontalMargin: horizontalMargin,
            theme: readerTheme
        )
    }

    private var fullText: String {
        passages.map(\.text).joined(separator: "\n\n")
    }

    var body: some View {
        Group {
            switch liveDocument.kind {
            case .pdf:
                pdfReader
            case .text, .markdown, .epub:
                reflowableReader
            case .docx, .mobi:
                UnsupportedReaderView(document: liveDocument)
            }
        }
        .background(readerTheme.background)
        .navigationTitle(liveDocument.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(readerTheme.background, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if horizontalSizeClass == .regular {
                    Button { showingSearch = true } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .help("Search this document")

                    Button { showingHighlightComposer = true } label: {
                        Image(systemName: "highlighter")
                    }
                    .disabled(session.selection == nil)
                    .help("Save selected text")

                    Button { showingAsk = true } label: {
                        Image(systemName: "sparkle.magnifyingglass")
                    }
                    .help("Ask with cited passages")

                    Button { showingReaderSettings = true } label: {
                        Image(systemName: "textformat.size")
                    }
                    .help("Reader settings")

                    Button { showingInspector.toggle() } label: {
                        Image(systemName: "sidebar.right")
                    }
                    .help("Toggle reader inspector")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if horizontalSizeClass != .regular {
                ReaderBottomBar(
                    session: session,
                    onHighlights: { showingDocumentHighlights = true },
                    onSearch: { showingSearch = true },
                    onHighlight: { showingHighlightComposer = true },
                    onAsk: { showingAsk = true },
                    onSettings: { showingReaderSettings = true }
                )
            }
        }
        .inspector(isPresented: $showingInspector) {
            ReaderInspectorView(
                document: liveDocument,
                session: session,
                highlights: documentHighlights,
                onAsk: { showingAsk = true },
                onSearch: { showingSearch = true },
                onOpen: session.jump(to:)
            )
            .inspectorColumnWidth(min: 280, ideal: 340, max: 420)
        }
        .sheet(isPresented: $showingHighlightComposer) {
            if let selection = session.selection {
                HighlightComposerSheet(document: liveDocument, selection: selection)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showingAsk) {
            AskSheet(
                document: liveDocument,
                selectedText: session.selection?.text,
                onOpenCitation: { locator in
                    session.jump(to: locator)
                    showingAsk = false
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingSearch) {
            ReaderSearchSheet(
                passages: passages,
                documentKind: liveDocument.kind,
                onOpen: { locator in
                    session.jump(to: locator)
                    showingSearch = false
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingReaderSettings) {
            ReaderSettingsSheet(
                fontSize: $fontSize,
                lineSpacing: $lineSpacing,
                horizontalMargin: $horizontalMargin,
                themeRawValue: $themeRawValue,
                showsTypography: liveDocument.kind != .pdf
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingDocumentHighlights) {
            DocumentHighlightsSheet(
                highlights: documentHighlights,
                onOpen: { locator in
                    session.jump(to: locator)
                    showingDocumentHighlights = false
                }
            )
            .presentationDetents([.medium, .large])
        }
        .task(id: liveDocument.indexedPassageCount) {
            passages = await model.passages(for: document.id)
        }
    }

    @ViewBuilder
    private var pdfReader: some View {
        if let url = try? AppPaths.url(for: liveDocument),
           FileManager.default.fileExists(atPath: url.path) {
            PDFKitReaderView(
                url: url,
                initialPage: initialLocator?.pageNumber ?? liveDocument.currentPage ?? 1,
                targetPage: session.targetPage,
                highlights: documentHighlights,
                onPageChange: { page, total in
                    session.currentPage = page
                    session.totalPages = total
                    session.progress = total > 0 ? Double(page) / Double(total) : 0
                    model.scheduleReadingPosition(
                        documentID: liveDocument.id,
                        progress: session.progress,
                        pageNumber: page,
                        characterOffset: nil
                    )
                },
                onSelectionChange: { session.selection = $0 }
            )
        } else {
            MissingDocumentView()
        }
    }

    @ViewBuilder
    private var reflowableReader: some View {
        if fullText.isEmpty {
            if liveDocument.indexState == .failed {
                ContentUnavailableView {
                    Label("Text extraction failed", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("The original file is still in your library.")
                } actions: {
                    Button("Retry indexing") {
                        Task { await model.retryIndexing(liveDocument) }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if liveDocument.indexState == .ready {
                ContentUnavailableView(
                    "No readable text",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("The source file did not contain text Fuzzy could display.")
                )
            } else {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Preparing readable text")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            SelectableTextReaderView(
                text: fullText,
                initialProgress: liveDocument.clampedProgress,
                targetCharacterOffset: session.targetCharacterOffset,
                highlights: documentHighlights,
                preferences: preferences,
                onPositionChange: { progress, offset in
                    session.progress = progress
                    session.characterOffset = offset
                    model.scheduleReadingPosition(
                        documentID: liveDocument.id,
                        progress: progress,
                        pageNumber: nil,
                        characterOffset: offset
                    )
                },
                onSelectionChange: { session.selection = $0 }
            )
        }
    }
}

private struct ReaderBottomBar: View {
    @ObservedObject var session: ReaderSession
    let onHighlights: () -> Void
    let onSearch: () -> Void
    let onHighlight: () -> Void
    let onAsk: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            toolButton("list.bullet.rectangle", label: "Document highlights", action: onHighlights)
            toolButton("magnifyingglass", label: "Search", action: onSearch)
            toolButton("highlighter", label: "Save selected text", action: onHighlight)
                .disabled(session.selection == nil)

            Spacer(minLength: 4)
            Text(progressLabel)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 48)
            Spacer(minLength: 4)

            toolButton("sparkle.magnifyingglass", label: "Ask", action: onAsk)
            toolButton("textformat.size", label: "Reader settings", action: onSettings)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var progressLabel: String {
        if session.totalPages > 0 { return "\(session.currentPage)/\(session.totalPages)" }
        return "\(Int(session.progress * 100))%"
    }

    private func toolButton(_ image: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image)
                .font(.body)
                .frame(width: 40, height: 40)
        }
        .accessibilityLabel(label)
    }
}

private struct ReaderInspectorView: View {
    let document: FuzzyDocument
    @ObservedObject var session: ReaderSession
    let highlights: [FuzzyHighlight]
    let onAsk: () -> Void
    let onSearch: () -> Void
    let onOpen: (SourceLocator) -> Void

    var body: some View {
        List {
            Section("Reading") {
                LabeledContent("Progress", value: "\(Int(session.progress * 100))%")
                LabeledContent("Indexed", value: document.indexState.label)
                Button(action: onSearch) { Label("Search document", systemImage: "magnifyingglass") }
                Button(action: onAsk) { Label("Ask with sources", systemImage: "sparkle.magnifyingglass") }
            }

            if let selection = session.selection {
                Section("Selected passage") {
                    Text(selection.text)
                        .font(.system(.body, design: .serif))
                        .lineLimit(8)
                }
            }

            Section("Highlights") {
                if highlights.isEmpty {
                    Text("Select text to start a memory.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(highlights.prefix(12)) { highlight in
                        Button { onOpen(highlight.locator) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(highlight.text)
                                    .lineLimit(3)
                                Text(highlight.locator.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Reader")
    }
}

private struct MissingDocumentView: View {
    var body: some View {
        ContentUnavailableView(
            "Local file missing",
            systemImage: "doc.badge.ellipsis",
            description: Text("Remove this library entry and import the source file again.")
        )
    }
}

private struct UnsupportedReaderView: View {
    let document: FuzzyDocument

    var body: some View {
        ContentUnavailableView {
            Label("\(document.kind.label) reading is unavailable", systemImage: document.kind.systemImage)
        } description: {
            if document.kind == .mobi {
                Text("Fuzzy does not bypass Kindle or Apple Books DRM. Import a DRM-free EPUB or PDF that you own.")
            } else {
                Text("Export this document as PDF, EPUB, Markdown, or plain text and import that copy.")
            }
        }
    }
}

#Preview {
    NavigationStack {
        ReaderView(document: FuzzyDocument.samples[1])
    }
    .environmentObject(AppModel.preview)
}
