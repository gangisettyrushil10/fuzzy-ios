import SwiftUI

private enum HighlightFilter: String, CaseIterable, Identifiable {
    case all
    case favorites
    case due

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct HighlightsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var filter: HighlightFilter = .all
    @State private var editingHighlight: FuzzyHighlight?
    @State private var exportURL: URL?

    private var filteredHighlights: [FuzzyHighlight] {
        model.highlights.filter { highlight in
            let matchesFilter: Bool = switch filter {
            case .all: true
            case .favorites: highlight.isFavorite
            case .due: highlight.isDue
            }
            let matchesSearch = searchText.isEmpty
                || highlight.text.localizedCaseInsensitiveContains(searchText)
                || highlight.note.localizedCaseInsensitiveContains(searchText)
                || highlight.documentTitle.localizedCaseInsensitiveContains(searchText)
                || highlight.tags.contains(where: { $0.localizedCaseInsensitiveContains(searchText) })
            return matchesFilter && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.highlights.isEmpty {
                    ContentUnavailableView(
                        "No highlights yet",
                        systemImage: "highlighter",
                        description: Text("Select a passage while reading. It will appear here and enter Daily Review.")
                    )
                } else if filteredHighlights.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List(filteredHighlights) { highlight in
                        if let document = model.documents.first(where: { $0.id == highlight.documentID }) {
                            NavigationLink {
                                ReaderView(document: document, initialLocator: highlight.locator)
                            } label: {
                                HighlightRow(highlight: highlight)
                            }
                            .contextMenu { highlightActions(highlight) }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    var updated = highlight
                                    updated.isFavorite.toggle()
                                    Task { await model.updateHighlight(updated) }
                                } label: {
                                    Label("Favorite", systemImage: highlight.isFavorite ? "star.slash" : "star")
                                }
                                .tint(FuzzyTheme.gold)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Task { await model.deleteHighlight(highlight) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Highlights")
            .searchable(text: $searchText, prompt: "Passages, notes, sources, or tags")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Filter", selection: $filter) {
                            ForEach(HighlightFilter.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filter highlights")

                    Button {
                        exportURL = model.exportHighlights(filteredHighlights)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(filteredHighlights.isEmpty)
                    .accessibilityLabel("Export highlights")
                }
            }
            .sheet(item: $editingHighlight) { highlight in
                HighlightEditor(highlight: highlight)
            }
            .sheet(isPresented: Binding(
                get: { exportURL != nil },
                set: { if !$0 { exportURL = nil } }
            )) {
                if let exportURL { ActivitySheet(items: [exportURL]) }
            }
        }
    }

    @ViewBuilder
    private func highlightActions(_ highlight: FuzzyHighlight) -> some View {
        Button { editingHighlight = highlight } label: {
            Label("Edit", systemImage: "pencil")
        }
        Button {
            var updated = highlight
            updated.isFavorite.toggle()
            Task { await model.updateHighlight(updated) }
        } label: {
            Label(highlight.isFavorite ? "Remove favorite" : "Favorite", systemImage: "star")
        }
        Button(role: .destructive) {
            Task { await model.deleteHighlight(highlight) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private struct HighlightRow: View {
    let highlight: FuzzyHighlight

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(FuzzyTheme.color(for: highlight.color))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 8) {
                Text(highlight.text)
                    .font(.body)
                    .lineLimit(4)
                if !highlight.note.isEmpty {
                    Text(highlight.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 7) {
                    Text(highlight.documentTitle)
                    Text("·")
                    Text(highlight.locator.label)
                    if highlight.isFavorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(FuzzyTheme.gold)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct HighlightEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FuzzyHighlight

    init(highlight: FuzzyHighlight) {
        _draft = State(initialValue: highlight)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Passage") {
                    Text(draft.text)
                        .textSelection(.enabled)
                }
                Section("Memory") {
                    TextField("Note", text: $draft.note, axis: .vertical)
                        .lineLimit(3...8)
                    TextField(
                        "Tags separated by commas",
                        text: Binding(
                            get: { draft.tags.joined(separator: ", ") },
                            set: { draft.tags = [$0] }
                        )
                    )
                    Toggle("Favorite", isOn: $draft.isFavorite)
                }
                Section("Color") {
                    HStack(spacing: 18) {
                        ForEach(HighlightColor.allCases) { color in
                            Button {
                                draft.color = color
                            } label: {
                                Circle()
                                    .fill(FuzzyTheme.color(for: color))
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        if draft.color == color {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.black.opacity(0.7))
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(color.rawValue.capitalized)
                        }
                    }
                }
            }
            .navigationTitle("Edit Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await model.updateHighlight(draft)
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    HighlightsView()
        .environmentObject(AppModel.preview)
}
