import Foundation

enum ReviewScheduler {
    static func applying(
        _ grade: ReviewGrade,
        to highlight: FuzzyHighlight,
        reviewedAt: Date = .now,
        calendar: Calendar = .current
    ) -> FuzzyHighlight {
        var updated = highlight
        var ease = highlight.ease
        var interval = highlight.intervalDays
        var repetitions = highlight.repetitions

        switch grade {
        case .again:
            ease = max(1.3, ease - 0.2)
            interval = 0.04
            repetitions = 0
        case .hard:
            ease = max(1.3, ease - 0.15)
            interval = max(1, interval == 0 ? 1 : interval * 1.2)
            repetitions += 1
        case .good:
            interval = nextGoodInterval(repetitions: repetitions, interval: interval, ease: ease)
            repetitions += 1
        case .easy:
            ease = min(3.2, ease + 0.15)
            interval = repetitions == 0 ? 4 : max(4, interval * ease * 1.3)
            repetitions += 1
        }

        updated.ease = ease
        updated.intervalDays = interval
        updated.repetitions = repetitions
        updated.lastReviewedAt = reviewedAt
        updated.updatedAt = reviewedAt
        updated.dueAt = calendar.date(
            byAdding: .minute,
            value: max(1, Int((interval * 24 * 60).rounded())),
            to: reviewedAt
        ) ?? reviewedAt.addingTimeInterval(interval * 86_400)
        return updated
    }

    private static func nextGoodInterval(repetitions: Int, interval: Double, ease: Double) -> Double {
        switch repetitions {
        case 0: 1
        case 1: 3
        default: max(3, interval * ease)
        }
    }
}
