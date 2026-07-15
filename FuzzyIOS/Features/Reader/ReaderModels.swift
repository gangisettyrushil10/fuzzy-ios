import Foundation
import SwiftUI

enum ReaderTheme: String, CaseIterable, Identifiable {
    case paper
    case white
    case dark

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var background: Color {
        switch self {
        case .paper: FuzzyTheme.pageBackground
        case .white: Color(uiColor: .systemBackground)
        case .dark: Color(red: 0.08, green: 0.085, blue: 0.08)
        }
    }

    var foreground: Color {
        switch self {
        case .paper, .white: FuzzyTheme.ink
        case .dark: Color(red: 0.91, green: 0.91, blue: 0.88)
        }
    }
}

struct ReaderPreferences: Equatable {
    var fontSize: Double
    var lineSpacing: Double
    var horizontalMargin: Double
    var theme: ReaderTheme
}

struct ReaderSelection: Equatable {
    var text: String
    var locator: SourceLocator
}

@MainActor
final class ReaderSession: ObservableObject {
    @Published var selection: ReaderSelection?
    @Published var currentPage: Int
    @Published var totalPages: Int
    @Published var progress: Double
    @Published var characterOffset: Int
    @Published var targetPage: Int?
    @Published var targetCharacterOffset: Int?

    init(document: FuzzyDocument, initialLocator: SourceLocator?) {
        currentPage = initialLocator?.pageNumber ?? document.currentPage ?? 1
        totalPages = document.pageCount ?? 0
        progress = document.clampedProgress
        characterOffset = initialLocator?.characterOffset ?? 0
        targetPage = initialLocator?.pageNumber
        targetCharacterOffset = initialLocator?.characterOffset
    }

    func jump(to locator: SourceLocator) {
        selection = nil
        if let page = locator.pageNumber {
            targetPage = page
        }
        if let offset = locator.characterOffset {
            targetCharacterOffset = offset
        }
    }
}
