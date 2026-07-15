import Foundation
import NaturalLanguage

struct AtlasBuilder: Sendable {
    func build(document: FuzzyDocument, passages: [Passage], limit: Int = 18) -> [AtlasNode] {
        let usable = passages.filter { !$0.text.isEmpty }
        var counts: [String: Int] = [:]
        var sources: [String: [Passage]] = [:]

        for passage in usable {
            let sample = String(passage.text.prefix(12_000))
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = sample
            var seenInPassage: Set<String> = []
            tokenizer.enumerateTokens(in: sample.startIndex..<sample.endIndex) { range, _ in
                let token = sample[range].lowercased()
                guard token.count >= 5,
                      token.unicodeScalars.allSatisfy(CharacterSet.letters.contains),
                      !Self.stopWords.contains(token)
                else { return true }
                counts[token, default: 0] += 1
                if seenInPassage.insert(token).inserted, sources[token, default: []].count < 3 {
                    sources[token, default: []].append(passage)
                }
                return true
            }
        }

        return counts
            .filter { $0.value >= 2 && !(sources[$0.key] ?? []).isEmpty }
            .sorted { lhs, rhs in
                lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
            }
            .prefix(limit)
            .map { term, count in
                let matchingSources = sources[term] ?? []
                return AtlasNode(
                    id: stableUUID(documentID: document.id, term: term),
                    documentID: document.id,
                    label: term.capitalized,
                    kind: .concept,
                    summary: "Found \(count) times across \(matchingSources.count) cited passage\(matchingSources.count == 1 ? "" : "s").",
                    citations: matchingSources.map { passage in
                        SourceCitation(
                            id: UUID(),
                            documentID: document.id,
                            passageID: passage.id,
                            documentTitle: document.title,
                            locatorLabel: passage.citationLabel,
                            pageNumber: passage.pageNumber,
                            characterOffset: passage.characterOffset,
                            text: excerptAround(term: term, in: passage.text)
                        )
                    }
                )
            }
    }

    private func stableUUID(documentID: UUID, term: String) -> UUID {
        var bytes = Array(documentID.uuidString.utf8) + Array(term.utf8)
        while bytes.count < 16 { bytes.append(0) }
        let digest = bytes.enumerated().reduce(into: [UInt8](repeating: 0, count: 16)) { result, pair in
            result[pair.offset % 16] &+= pair.element &+ UInt8(pair.offset % 251)
        }
        return UUID(uuid: (
            digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]
        ))
    }

    private func excerptAround(term: String, in text: String) -> String {
        let lowered = text.lowercased() as NSString
        let range = lowered.range(of: term)
        guard range.location != NSNotFound else { return String(text.prefix(420)) }
        let nsText = text as NSString
        let start = max(0, range.location - 140)
        let length = min(420, nsText.length - start)
        return nsText.substring(with: NSRange(location: start, length: length))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static let stopWords: Set<String> = [
        "about", "above", "after", "again", "against", "almost", "along", "already", "also",
        "although", "always", "among", "another", "around", "because", "before", "being",
        "below", "between", "could", "during", "every", "first", "found", "from", "further",
        "great", "having", "however", "itself", "might", "other", "perhaps", "should", "since",
        "some", "still", "such", "their", "there", "these", "those", "through", "under",
        "until", "using", "very", "where", "which", "while", "within", "without", "would"
    ]
}
