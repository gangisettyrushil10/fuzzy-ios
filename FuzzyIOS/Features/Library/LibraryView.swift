import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var showingImporter = false
    @State private var documentToDelete: FuzzyDocument?

    private var filteredDocuments: [FuzzyDocument] {
        guard !searchText.isEmpty else { return model.documents }
        return model.documents.filter { document in
            document.title.localizedCaseInsensitiveContains(searchText)
                || (document.author?.localizedCaseInsensitiveContains(searchText) ?? false)
                || document.kind.label.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.documents.isEmpty && !model.isLoading {
                    emptyLibrary
                } else {
                    List(filteredDocuments) { document in
                        NavigationLink(value: document) {
                            DocumentRow(document: document)
                        }
                        .contextMenu {
                            if document.indexState == .failed {
                                Button {
                                    Task { await model.retryIndexing(document) }
                                } label: {
                                    Label("Retry indexing", systemImage: "arrow.clockwise")
                                }
                            }
                            Button(role: .destructive) {
                                documentToDelete = document
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { documentToDelete = document } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Library")
            .navigationDestination(for: FuzzyDocument.self) { document in
                ReaderView(document: document)
            }
            .searchable(text: $searchText, prompt: "Titles, authors, or formats")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingImporter = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Import documents")
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: FileTypeDetector.importContentTypes,
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    Task { await model.importFiles(urls) }
                } else if case .failure(let error) = result {
                    model.notice = AppNotice(title: "Could not open Files", message: error.localizedDescription)
                }
            }
            .confirmationDialog(
                "Remove this document?",
                isPresented: Binding(
                    get: { documentToDelete != nil },
                    set: { if !$0 { documentToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: documentToDelete
            ) { document in
                Button("Remove \(document.title)", role: .destructive) {
                    Task { await model.deleteDocument(document) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The local file, reading position, and its highlights will be removed from this device.")
            }
        }
    }

    private var emptyLibrary: some View {
        ContentUnavailableView {
            Label("Your reading space", systemImage: "books.vertical")
        } description: {
            Text("Import a PDF, DRM-free EPUB, Markdown file, or text document. Files stay on this device.")
        } actions: {
            VStack(spacing: 12) {
                Button("Import from Files") { showingImporter = true }
                    .buttonStyle(.borderedProminent)
                Button("Open the Fuzzy sample") {
                    Task { await model.createWelcomeDocument() }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

private struct DocumentRow: View {
    let document: FuzzyDocument

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(FuzzyTheme.tint(for: document.kind).opacity(0.14))
                Image(systemName: document.kind.systemImage)
                    .font(.title3)
                    .foregroundStyle(FuzzyTheme.tint(for: document.kind))
            }
            .frame(width: 46, height: 58)

            VStack(alignment: .leading, spacing: 6) {
                Text(document.title)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if let author = document.author, !author.isEmpty {
                        Text(author)
                            .lineLimit(1)
                        Text("·")
                    }
                    Text(document.kind.label)
                    if let pageCount = document.pageCount {
                        Text("·")
                        Text("\(pageCount) pages")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if document.indexState == .indexing || document.indexState == .queued {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                        Text(document.indexState.label)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else if document.indexState == .failed {
                    Label(document.indexState.label, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    ProgressView(value: document.clampedProgress)
                        .tint(FuzzyTheme.tint(for: document.kind))
                }
            }
            Spacer(minLength: 0)
            if document.readingProgress > 0 {
                Text("\(Int(document.clampedProgress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LibraryView()
        .environmentObject(AppModel.preview)
}
