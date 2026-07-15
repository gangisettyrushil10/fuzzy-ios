import SwiftUI
import UIKit

struct ReviewQueueView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isRevealed = false
    @State private var reviewedCount = 0

    var body: some View {
        NavigationStack {
            Group {
                if let card = model.reviewCards.first {
                    ScrollView {
                        VStack(spacing: 24) {
                            reviewHeader
                            ReviewMemoryCard(card: card, isRevealed: $isRevealed)
                            if isRevealed {
                                gradeControls(card)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            } else {
                                Button("Reveal passage") {
                                    withAnimation(.snappy) { isRevealed = true }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                            }
                        }
                        .frame(maxWidth: 680)
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else {
                    ContentUnavailableView {
                        Label("Review complete", systemImage: "checkmark.seal")
                    } description: {
                        Text(reviewedCount == 0
                            ? "Highlights will return here when they are due."
                            : "You reviewed \(reviewedCount) memor\(reviewedCount == 1 ? "y" : "ies") today.")
                    }
                }
            }
            .navigationTitle("Daily Review")
        }
    }

    private var reviewHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(model.reviewCards.count) due")
                    .font(.title2.weight(.semibold))
                Text("Favorites surface first. Review works offline.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "rectangle.stack.fill")
                .font(.title)
                .foregroundStyle(FuzzyTheme.review)
        }
    }

    private func gradeControls(_ card: ReviewCard) -> some View {
        VStack(spacing: 12) {
            Text("How well did you remember it?")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(ReviewGrade.allCases) { grade in
                    Button {
                        submitGrade(card, as: grade)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: grade.systemImage)
                            Text(grade.label)
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                    }
                    .buttonStyle(.bordered)
                    .tint(grade == .again ? FuzzyTheme.review : FuzzyTheme.accent)
                }
            }
        }
    }

    private func submitGrade(_ card: ReviewCard, as grade: ReviewGrade) {
        if model.settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        Task {
            await model.grade(card, as: grade)
            reviewedCount += 1
            isRevealed = false
        }
    }
}

private struct ReviewMemoryCard: View {
    let card: ReviewCard
    @Binding var isRevealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label(card.sourceTitle, systemImage: "book.closed")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if card.highlight.isFavorite {
                    Image(systemName: "star.fill")
                        .foregroundStyle(FuzzyTheme.gold)
                }
            }
            .foregroundStyle(.secondary)

            Text(isRevealed ? card.answer : card.prompt)
                .font(isRevealed ? .system(.title2, design: .serif) : .title2.weight(.semibold))
                .lineSpacing(7)
                .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)

            if isRevealed {
                VStack(alignment: .leading, spacing: 8) {
                    Text(card.highlight.locator.label)
                        .font(.caption.weight(.semibold))
                    if !card.highlight.note.isEmpty {
                        Text(card.highlight.note)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(24)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(FuzzyTheme.color(for: card.highlight.color).opacity(0.5), lineWidth: 2)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !isRevealed { withAnimation(.snappy) { isRevealed = true } }
        }
    }
}

#Preview {
    ReviewQueueView()
        .environmentObject(AppModel.preview)
}
