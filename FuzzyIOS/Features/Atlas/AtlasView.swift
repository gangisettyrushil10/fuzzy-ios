import SwiftUI

struct AtlasView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedDocumentID: UUID?
    @State private var selectedNode: AtlasNode?
    @State private var isBuilding = false

    private var selectedDocument: FuzzyDocument? {
        model.documents.first(where: { $0.id == selectedDocumentID }) ?? model.documents.first
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.documents.isEmpty {
                    ContentUnavailableView(
                        "Atlas needs a document",
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text("Import and index a document to build a source-backed concept list.")
                    )
                } else {
                    List {
                        if let document = selectedDocument {
                            Section {
                                CoverageView(document: document, isBuilding: isBuilding)
                            }

                            Section("Concepts") {
                                if isBuilding {
                                    HStack(spacing: 10) {
                                        ProgressView()
                                        Text("Reading indexed passages")
                                            .foregroundStyle(.secondary)
                                    }
                                } else if model.atlasNodes.isEmpty {
                                    Text("No recurring concepts were found in the indexed text yet.")
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(model.atlasNodes) { node in
                                        Button { selectedNode = node } label: {
                                            AtlasNodeRow(node: node)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Atlas")
            .toolbar {
                if !model.documents.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Picker("Document", selection: $selectedDocumentID) {
                                ForEach(model.documents) { document in
                                    Text(document.title).tag(Optional(document.id))
                                }
                            }
                        } label: {
                            Image(systemName: "doc.text.magnifyingglass")
                        }
                        .accessibilityLabel("Choose Atlas document")
                    }
                }
            }
            .task(id: selectedDocument?.id) {
                guard let document = selectedDocument else { return }
                selectedDocumentID = document.id
                isBuilding = true
                await model.buildAtlas(for: document)
                isBuilding = false
            }
            .sheet(item: $selectedNode) { node in
                AtlasNodeDetail(node: node)
            }
        }
    }
}

private struct CoverageView: View {
    let document: FuzzyDocument
    let isBuilding: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(document.title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(document.indexState.label)
                        .font(.caption)
                        .foregroundStyle(document.isFullyIndexed ? FuzzyTheme.accent : .orange)
                }
                Spacer()
                Image(systemName: document.isFullyIndexed ? "checkmark.circle.fill" : "circle.dotted")
                    .font(.title2)
                    .foregroundStyle(document.isFullyIndexed ? FuzzyTheme.accent : .orange)
            }
            if let expected = document.expectedPassageCount, expected > 0 {
                ProgressView(value: Double(document.indexedPassageCount), total: Double(expected))
                    .tint(FuzzyTheme.atlas)
                Text("\(document.indexedPassageCount) of \(expected) passages processed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !document.isFullyIndexed && !isBuilding {
                Text("Concepts only reflect indexed passages. Fuzzy will not present this as full-book coverage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AtlasNodeRow: View {
    let node: AtlasNode

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "circle.hexagongrid.fill")
                .foregroundStyle(FuzzyTheme.atlas)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(node.label)
                    .font(.headline)
                Text(node.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Label("\(node.sourceCount) cited sources", systemImage: "quote.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
    }
}

private struct AtlasNodeDetail: View {
    @Environment(\.dismiss) private var dismiss
    let node: AtlasNode

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(node.summary)
                        .foregroundStyle(.secondary)
                }
                Section("Source passages") {
                    ForEach(node.citations) { citation in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(citation.locatorLabel)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FuzzyTheme.atlas)
                            Text(citation.text)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
            .navigationTitle(node.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    AtlasView()
        .environmentObject(AppModel.preview)
}
