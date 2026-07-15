import SwiftUI
import UIKit

struct SelectableTextReaderView: UIViewRepresentable {
    let text: String
    let initialProgress: Double
    let targetCharacterOffset: Int?
    let highlights: [FuzzyHighlight]
    let preferences: ReaderPreferences
    let onPositionChange: (Double, Int) -> Void
    let onSelectionChange: (ReaderSelection?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.isEditable = false
        textView.isSelectable = true
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.adjustsFontForContentSizeCategory = true
        textView.showsVerticalScrollIndicator = true
        textView.accessibilityLabel = "Document text"
        context.coordinator.configure(textView)
        DispatchQueue.main.async {
            context.coordinator.restoreInitialPosition(in: textView)
        }
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.configureIfNeeded(textView)
        if let targetCharacterOffset,
           context.coordinator.lastTargetOffset != targetCharacterOffset {
            context.coordinator.lastTargetOffset = targetCharacterOffset
            context.coordinator.scroll(to: targetCharacterOffset, in: textView)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SelectableTextReaderView
        var lastTargetOffset: Int?
        private var signature = ""
        private var isRestoringPosition = false

        init(parent: SelectableTextReaderView) {
            self.parent = parent
        }

        func configureIfNeeded(_ textView: UITextView) {
            let highlightSignature = parent.highlights
                .map { "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970)" }
                .joined(separator: "|")
            let nextSignature = "\(parent.text.hashValue)|\(parent.preferences)|\(highlightSignature)"
            guard nextSignature != signature else { return }
            let oldProgress = scrollProgress(in: textView)
            configure(textView)
            restore(progress: oldProgress, in: textView)
        }

        func configure(_ textView: UITextView) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = parent.preferences.lineSpacing
            paragraph.paragraphSpacing = parent.preferences.lineSpacing * 0.65

            let baseFont = UIFont(name: "NewYork-Regular", size: parent.preferences.fontSize)
                ?? UIFont.systemFont(ofSize: parent.preferences.fontSize)
            let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: baseFont)
            let foreground = UIColor(parent.preferences.theme.foreground)
            let attributed = NSMutableAttributedString(
                string: parent.text,
                attributes: [
                    .font: font,
                    .foregroundColor: foreground,
                    .paragraphStyle: paragraph
                ]
            )

            for highlight in parent.highlights where highlight.locator.kind != .pdfPage {
                guard let offset = highlight.locator.characterOffset,
                      let length = highlight.locator.characterLength,
                      offset >= 0,
                      length > 0,
                      offset + length <= attributed.length
                else { continue }
                attributed.addAttribute(
                    .backgroundColor,
                    value: UIColor(FuzzyTheme.color(for: highlight.color)).withAlphaComponent(0.42),
                    range: NSRange(location: offset, length: length)
                )
            }

            textView.attributedText = attributed
            textView.backgroundColor = UIColor(parent.preferences.theme.background)
            textView.tintColor = UIColor(FuzzyTheme.accent)
            textView.textContainerInset = UIEdgeInsets(
                top: 34,
                left: parent.preferences.horizontalMargin,
                bottom: 64,
                right: parent.preferences.horizontalMargin
            )
            textView.textContainer.lineFragmentPadding = 0
            signature = "\(parent.text.hashValue)|\(parent.preferences)|" + parent.highlights
                .map { "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970)" }
                .joined(separator: "|")
        }

        func restoreInitialPosition(in textView: UITextView) {
            restore(progress: parent.initialProgress, in: textView)
            if let target = parent.targetCharacterOffset { scroll(to: target, in: textView) }
        }

        func restore(progress: Double, in textView: UITextView) {
            isRestoringPosition = true
            textView.layoutIfNeeded()
            let maximumOffset = max(0, textView.contentSize.height - textView.bounds.height)
            textView.setContentOffset(
                CGPoint(x: 0, y: maximumOffset * min(max(progress, 0), 1)),
                animated: false
            )
            isRestoringPosition = false
        }

        func scroll(to offset: Int, in textView: UITextView) {
            guard textView.textStorage.length > 0 else { return }
            let clamped = min(max(offset, 0), textView.textStorage.length - 1)
            textView.scrollRangeToVisible(NSRange(location: clamped, length: 1))
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let range = textView.selectedRange
            guard range.length > 0,
                  range.location != NSNotFound,
                  range.location + range.length <= textView.textStorage.length
            else {
                parent.onSelectionChange(nil)
                return
            }
            let selected = (textView.text as NSString).substring(with: range)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !selected.isEmpty else {
                parent.onSelectionChange(nil)
                return
            }
            let progress = Double(range.location) / Double(max(1, textView.textStorage.length))
            parent.onSelectionChange(
                ReaderSelection(
                    text: selected,
                    locator: .text(offset: range.location, length: range.length, progress: progress)
                )
            )
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !isRestoringPosition, let textView = scrollView as? UITextView else { return }
            let progress = scrollProgress(in: textView)
            let visiblePoint = CGPoint(
                x: textView.textContainerInset.left + 2,
                y: textView.contentOffset.y + textView.textContainerInset.top + 2
            )
            let offset: Int
            if let position = textView.closestPosition(to: visiblePoint) {
                offset = textView.offset(from: textView.beginningOfDocument, to: position)
            } else {
                offset = Int(Double(textView.textStorage.length) * progress)
            }
            parent.onPositionChange(progress, max(0, offset))
        }

        private func scrollProgress(in textView: UITextView) -> Double {
            let maximumOffset = max(0, textView.contentSize.height - textView.bounds.height)
            guard maximumOffset > 0 else { return 0 }
            return min(max(textView.contentOffset.y / maximumOffset, 0), 1)
        }
    }
}
