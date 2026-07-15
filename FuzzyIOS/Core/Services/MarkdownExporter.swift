import Foundation

enum MarkdownExporter {
    static func makeFile(highlights: [FuzzyHighlight], includePassageText: Bool) throws -> URL {
        let sorted = highlights.sorted { lhs, rhs in
            if lhs.documentTitle == rhs.documentTitle { return lhs.createdAt < rhs.createdAt }
            return lhs.documentTitle.localizedCaseInsensitiveCompare(rhs.documentTitle) == .orderedAscending
        }
        var output = "# Fuzzy Highlights\n\n"
        var currentTitle: String?
        for highlight in sorted {
            if currentTitle != highlight.documentTitle {
                currentTitle = highlight.documentTitle
                output += "## \(highlight.documentTitle)\n\n"
            }
            if includePassageText {
                output += "> \(highlight.text.replacingOccurrences(of: "\n", with: "\n> "))\n\n"
            } else {
                output += "Passage text omitted by export privacy setting.\n\n"
            }
            output += "Source: \(highlight.locator.label)"
            if highlight.isFavorite { output += " | Favorite" }
            output += "\n\n"
            if !highlight.note.isEmpty { output += "Note: \(highlight.note)\n\n" }
            if !highlight.tags.isEmpty { output += "Tags: \(highlight.tags.map { "#\($0)" }.joined(separator: " "))\n\n" }
            output += "---\n\n"
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("Fuzzy Highlights.md")
        try output.write(to: destination, atomically: true, encoding: .utf8)
        return destination
    }
}
