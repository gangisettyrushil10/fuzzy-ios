import SwiftUI
import UIKit

struct HighlightComposerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let document: FuzzyDocument
    let selection: ReaderSelection
    @State private var note = ""
    @State private var tags = ""
    @State private var color: HighlightColor = .yellow
    @State private var isFavorite = false
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Selected passage") {
                    Text(selection.text)
                        .font(.system(.body, design: .serif))
                        .textSelection(.enabled)
                    Text(selection.locator.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Remember this") {
                    TextField("Why does this matter?", text: $note, axis: .vertical)
                        .lineLimit(3...7)
                    TextField("Tags separated by commas", text: $tags)
                    Toggle("Favorite", isOn: $isFavorite)
                }
                Section("Color") {
                    HStack(spacing: 20) {
                        ForEach(HighlightColor.allCases) { option in
                            Button { color = option } label: {
                                Circle()
                                    .fill(FuzzyTheme.color(for: option))
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if color == option {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.black.opacity(0.72))
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.rawValue.capitalized)
                        }
                    }
                }
                Section {
                    Label("This highlight will be due in Daily Review now.", systemImage: "rectangle.stack")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        isSaving = true
        Task {
            let created = await model.createHighlight(
                document: document,
                text: selection.text,
                locator: selection.locator,
                note: note,
                tags: tags.split(separator: ",").map(String.init),
                color: color,
                isFavorite: isFavorite
            )
            if created != nil {
                if model.settings.hapticsEnabled {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                dismiss()
            }
            isSaving = false
        }
    }
}

struct AskSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let document: FuzzyDocument
    let selectedText: String?
    let onOpenCitation: (SourceLocator) -> Void
    @State private var question = ""
    @State private var answer: GroundedAnswer?
    @State private var isAnswering = false

    private var suggestions: [String] {
        if selectedText != nil {
            return ["Explain this passage", "What claim is being made?", "Find supporting evidence"]
        }
        return ["Summarize the relevant section", "What are the key claims?", "Find evidence for an idea"]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Label("Offline mock", systemImage: "lock.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FuzzyTheme.accent)
                            Spacer()
                            Text(document.indexState.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let selectedText {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Selected context")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(selectedText)
                                    .font(.system(.body, design: .serif))
                                    .lineLimit(5)
                            }
                            .padding(14)
                            .background(FuzzyTheme.mutedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        if answer == nil {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Try asking")
                                    .font(.subheadline.weight(.semibold))
                                ForEach(suggestions, id: \.self) { suggestion in
                                    Button {
                                        question = suggestion
                                        ask()
                                    } label: {
                                        HStack {
                                            Text(suggestion)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                            Image(systemName: "arrow.up.right")
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 5)
                                    }
                                    .buttonStyle(.plain)
                                    Divider()
                                }
                            }
                        }

                        if isAnswering {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Retrieving local passages")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let answer {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Answer")
                                    .font(.headline)
                                Text(answer.answer)
                                    .font(.system(.body, design: .serif))
                                    .lineSpacing(5)
                            }

                            if answer.isIndexPartial {
                                Label(
                                    "This answer only covers indexed passages.",
                                    systemImage: "exclamationmark.triangle"
                                )
                                .font(.caption)
                                .foregroundStyle(.orange)
                            }

                            VStack(alignment: .leading, spacing: 10) {
                                Text("Cited passages")
                                    .font(.headline)
                                if answer.citations.isEmpty {
                                    Text("No matching citation was found.")
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(answer.citations) { citation in
                                    Button {
                                        let locator: SourceLocator
                                        if let page = citation.pageNumber {
                                            locator = .pdf(page: page)
                                        } else {
                                            locator = .text(
                                                offset: citation.characterOffset ?? 0,
                                                length: 0,
                                                progress: 0
                                            )
                                        }
                                        onOpenCitation(locator)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 7) {
                                            HStack {
                                                Text(citation.locatorLabel)
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(FuzzyTheme.accent)
                                                Spacer()
                                                Image(systemName: "arrow.turn.down.right")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text(citation.text)
                                                .font(.subheadline)
                                                .foregroundStyle(.primary)
                                                .multilineTextAlignment(.leading)
                                        }
                                        .padding(14)
                                        .background(FuzzyTheme.mutedSurface)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }

                HStack(spacing: 10) {
                    TextField("Ask about this document", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(ask)
                    Button(action: ask) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAnswering)
                    .accessibilityLabel("Ask question")
                }
                .padding()
                .background(.bar)
            }
            .navigationTitle("Ask Fuzzy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func ask() {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isAnswering = true
        let retrievalQuestion: String
        if let selectedText, !selectedText.isEmpty {
            retrievalQuestion = trimmed + " " + String(selectedText.prefix(700))
        } else {
            retrievalQuestion = trimmed
        }
        Task {
            var response = await model.ask(document: document, question: retrievalQuestion)
            response.question = trimmed
            answer = response
            isAnswering = false
        }
    }
}

struct ReaderSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    let passages: [Passage]
    let documentKind: FuzzyDocumentKind
    let onOpen: (SourceLocator) -> Void
    @State private var searchText = ""

    private var results: [Passage] {
        guard !searchText.isEmpty else { return [] }
        let terms = searchText.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        var scored: [(passage: Passage, score: Int)] = []
        for passage in passages {
            let body = passage.text.lowercased()
            var score = 0
            for term in terms {
                score += max(0, body.components(separatedBy: term).count - 1)
            }
            if score > 0 { scored.append((passage, score)) }
        }
        scored.sort { lhs, rhs in
            lhs.score == rhs.score
                ? lhs.passage.ordinal < rhs.passage.ordinal
                : lhs.score > rhs.score
        }
        return scored.prefix(50).map(\.passage)
    }

    var body: some View {
        NavigationStack {
            List {
                if searchText.isEmpty {
                    ContentUnavailableView(
                        "Search this document",
                        systemImage: "magnifyingglass",
                        description: Text("Search runs entirely on indexed text on this device.")
                    )
                    .listRowBackground(Color.clear)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(results) { passage in
                        Button {
                            let locator: SourceLocator = if let page = passage.pageNumber {
                                .pdf(page: page)
                            } else {
                                .text(offset: passage.characterOffset ?? 0, length: 0, progress: 0)
                            }
                            onOpen(locator)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(passage.citationLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(FuzzyTheme.accent)
                                Text(snippet(for: passage))
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(4)
                            }
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Find in Document")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Words or phrases")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func snippet(for passage: Passage) -> String {
        let compact = passage.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let range = compact.lowercased().range(of: searchText.lowercased()) else {
            return String(compact.prefix(300))
        }
        let start = compact.index(range.lowerBound, offsetBy: -min(90, compact.distance(from: compact.startIndex, to: range.lowerBound)))
        return String(compact[start...].prefix(320))
    }
}

struct ReaderSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var fontSize: Double
    @Binding var lineSpacing: Double
    @Binding var horizontalMargin: Double
    @Binding var themeRawValue: String
    let showsTypography: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Theme") {
                    Picker("Theme", selection: $themeRawValue) {
                        ForEach(ReaderTheme.allCases) { theme in
                            Text(theme.label).tag(theme.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if showsTypography {
                    Section("Typography") {
                        LabeledContent("Text size", value: "\(Int(fontSize))")
                        Slider(value: $fontSize, in: 15...32, step: 1)
                        LabeledContent("Line spacing", value: "\(Int(lineSpacing))")
                        Slider(value: $lineSpacing, in: 2...16, step: 1)
                        LabeledContent("Margins", value: "\(Int(horizontalMargin))")
                        Slider(value: $horizontalMargin, in: 16...64, step: 4)
                    }
                } else {
                    Section {
                        Text("Use pinch to zoom PDF pages. Typography controls apply to EPUB, Markdown, and text documents.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Reader Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct DocumentHighlightsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let highlights: [FuzzyHighlight]
    let onOpen: (SourceLocator) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if highlights.isEmpty {
                    ContentUnavailableView(
                        "No highlights in this document",
                        systemImage: "highlighter",
                        description: Text("Select text in the reader, then tap the highlighter button.")
                    )
                } else {
                    List(highlights) { highlight in
                        Button { onOpen(highlight.locator) } label: {
                            HStack(alignment: .top, spacing: 10) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(FuzzyTheme.color(for: highlight.color))
                                    .frame(width: 4)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(highlight.text)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(4)
                                    Text(highlight.locator.label)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Document Highlights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
