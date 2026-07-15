import SwiftUI

enum FuzzyTheme {
    static let pageBackground = Color(red: 0.975, green: 0.968, blue: 0.945)
    static let ink = Color(red: 0.105, green: 0.11, blue: 0.105)
    static let accent = Color(red: 0.08, green: 0.38, blue: 0.39)
    static let review = Color(red: 0.68, green: 0.24, blue: 0.18)
    static let atlas = Color(red: 0.24, green: 0.31, blue: 0.56)
    static let gold = Color(red: 0.82, green: 0.58, blue: 0.12)
    static let mutedSurface = Color(uiColor: .secondarySystemGroupedBackground)

    static func color(for highlight: HighlightColor) -> Color {
        switch highlight {
        case .yellow: Color(red: 0.96, green: 0.76, blue: 0.22)
        case .mint: Color(red: 0.24, green: 0.68, blue: 0.55)
        case .blue: Color(red: 0.28, green: 0.52, blue: 0.82)
        case .coral: Color(red: 0.88, green: 0.39, blue: 0.29)
        case .violet: Color(red: 0.50, green: 0.39, blue: 0.72)
        }
    }

    static func tint(for kind: FuzzyDocumentKind) -> Color {
        switch kind {
        case .pdf: review
        case .epub: accent
        case .text: atlas
        case .markdown: Color(red: 0.22, green: 0.48, blue: 0.30)
        case .docx: Color(red: 0.18, green: 0.42, blue: 0.70)
        case .mobi: gold
        }
    }
}
