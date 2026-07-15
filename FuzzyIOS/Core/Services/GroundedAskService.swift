import Foundation

struct GroundedAskService: Sendable {
    func answer(
        question: String,
        document: FuzzyDocument,
        passages: [Passage],
        mode: AIMode = .mock
    ) -> GroundedAnswer {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let ranked = rank(passages: passages, for: trimmedQuestion)
        let citations = ranked.prefix(3).map { passage in
            SourceCitation(
                id: UUID(),
                documentID: document.id,
                passageID: passage.id,
                documentTitle: document.title,
                locatorLabel: passage.citationLabel,
                pageNumber: passage.pageNumber,
                characterOffset: passage.characterOffset,
                text: excerpt(passage.text, limit: 520)
            )
        }

        let answerText: String
        if citations.isEmpty {
            answerText = "I could not find enough matching text in the indexed parts of this document. Try a more specific term, or wait for indexing to finish."
        } else if citations.count == 1 {
            answerText = "The strongest matching passage says: \(excerpt(citations[0].text, limit: 300))"
        } else {
            answerText = "The indexed text points to two useful pieces of evidence. First: \(excerpt(citations[0].text, limit: 230)) Second: \(excerpt(citations[1].text, limit: 230))"
        }

        return GroundedAnswer(
            id: UUID(),
            documentID: document.id,
            question: trimmedQuestion,
            answer: answerText,
            citations: citations,
            mode: mode,
            createdAt: .now,
            isIndexPartial: !document.isFullyIndexed
        )
    }

    private func rank(passages: [Passage], for question: String) -> [Passage] {
        let terms = question.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 2 && !Self.stopWords.contains($0) }
        guard !terms.isEmpty else {
            return passages.filter { !$0.text.isEmpty }.prefix(3).map { $0 }
        }
        var scored: [(passage: Passage, score: Int)] = []
        scored.reserveCapacity(passages.count)
        for passage in passages where !passage.text.isEmpty {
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
        return scored.map(\.passage)
    }

    private func excerpt(_ text: String, limit: Int) -> String {
        let compact = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard compact.count > limit else { return compact }
        return String(compact.prefix(limit)).trimmingCharacters(in: .whitespaces) + "..."
    }

    private static let stopWords: Set<String> = [
        "about", "after", "again", "also", "and", "are", "because", "been", "before",
        "between", "could", "does", "from", "have", "into", "just", "more", "most",
        "other", "should", "than", "that", "their", "them", "then", "there", "these",
        "they", "this", "through", "what", "when", "where", "which", "with", "would"
    ]
}
