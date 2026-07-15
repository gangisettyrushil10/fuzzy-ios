import PDFKit
import SwiftUI

struct PDFKitReaderView: UIViewRepresentable {
    let url: URL
    let initialPage: Int
    let targetPage: Int?
    let highlights: [FuzzyHighlight]
    let onPageChange: (Int, Int) -> Void
    let onSelectionChange: (ReaderSelection?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.pageBreakMargins = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        pdfView.autoScales = true
        pdfView.backgroundColor = UIColor(FuzzyTheme.pageBackground)
        pdfView.document = PDFDocument(url: url)
        context.coordinator.observe(pdfView)
        context.coordinator.renderHighlights(in: pdfView)

        DispatchQueue.main.async {
            context.coordinator.go(to: max(1, initialPage), in: pdfView)
            if let document = pdfView.document {
                onPageChange(max(1, initialPage), document.pageCount)
            }
        }
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.renderHighlightsIfNeeded(in: pdfView)
        if let targetPage, context.coordinator.lastTargetPage != targetPage {
            context.coordinator.lastTargetPage = targetPage
            context.coordinator.go(to: targetPage, in: pdfView)
        }
    }

    static func dismantleUIView(_ uiView: PDFView, coordinator: Coordinator) {
        coordinator.stopObserving()
    }

    final class Coordinator: NSObject {
        var parent: PDFKitReaderView
        var lastTargetPage: Int?
        private weak var pdfView: PDFView?
        private var observers: [NSObjectProtocol] = []
        private var renderedHighlightSignature = ""

        init(parent: PDFKitReaderView) {
            self.parent = parent
        }

        func observe(_ pdfView: PDFView) {
            self.pdfView = pdfView
            observers.append(
                NotificationCenter.default.addObserver(
                    forName: .PDFViewPageChanged,
                    object: pdfView,
                    queue: .main
                ) { [weak self] _ in self?.pageChanged() }
            )
            observers.append(
                NotificationCenter.default.addObserver(
                    forName: .PDFViewSelectionChanged,
                    object: pdfView,
                    queue: .main
                ) { [weak self] _ in self?.selectionChanged() }
            )
        }

        func stopObserving() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers.removeAll()
        }

        func go(to pageNumber: Int, in pdfView: PDFView) {
            guard let document = pdfView.document, document.pageCount > 0 else { return }
            let clamped = min(max(pageNumber, 1), document.pageCount)
            guard let page = document.page(at: clamped - 1) else { return }
            pdfView.go(to: page)
        }

        func renderHighlightsIfNeeded(in pdfView: PDFView) {
            let signature = parent.highlights
                .map { "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970)" }
                .joined(separator: "|")
            guard signature != renderedHighlightSignature else { return }
            renderHighlights(in: pdfView)
        }

        func renderHighlights(in pdfView: PDFView) {
            guard let document = pdfView.document else { return }
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                page.annotations
                    .filter { $0.userName?.hasPrefix("fuzzy:") == true }
                    .forEach(page.removeAnnotation)
            }

            for highlight in parent.highlights {
                guard let pageNumber = highlight.locator.pageNumber,
                      pageNumber > 0,
                      let page = document.page(at: pageNumber - 1)
                else { continue }
                let pageBounds = page.bounds(for: .cropBox)
                for normalized in highlight.locator.rects {
                    let bounds = CGRect(
                        x: pageBounds.minX + normalized.x * pageBounds.width,
                        y: pageBounds.minY + normalized.y * pageBounds.height,
                        width: normalized.width * pageBounds.width,
                        height: normalized.height * pageBounds.height
                    )
                    let annotation = PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil)
                    annotation.color = UIColor(FuzzyTheme.color(for: highlight.color)).withAlphaComponent(0.52)
                    annotation.userName = "fuzzy:\(highlight.id.uuidString)"
                    page.addAnnotation(annotation)
                }
            }
            renderedHighlightSignature = parent.highlights
                .map { "\($0.id.uuidString):\($0.updatedAt.timeIntervalSince1970)" }
                .joined(separator: "|")
        }

        private func pageChanged() {
            guard let pdfView, let document = pdfView.document, let page = pdfView.currentPage else { return }
            parent.onPageChange(document.index(for: page) + 1, document.pageCount)
        }

        private func selectionChanged() {
            guard let pdfView,
                  let document = pdfView.document,
                  let selection = pdfView.currentSelection,
                  let selectedText = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !selectedText.isEmpty,
                  let page = selection.pages.first
            else {
                parent.onSelectionChange(nil)
                return
            }

            let pageNumber = document.index(for: page) + 1
            let pageBounds = page.bounds(for: .cropBox)
            let rects = selection.selectionsByLine().compactMap { line -> NormalizedRect? in
                guard line.pages.contains(page), pageBounds.width > 0, pageBounds.height > 0 else { return nil }
                let bounds = line.bounds(for: page)
                return NormalizedRect(
                    x: (bounds.minX - pageBounds.minX) / pageBounds.width,
                    y: (bounds.minY - pageBounds.minY) / pageBounds.height,
                    width: bounds.width / pageBounds.width,
                    height: bounds.height / pageBounds.height
                )
            }
            parent.onSelectionChange(
                ReaderSelection(text: selectedText, locator: .pdf(page: pageNumber, rects: rects))
            )
        }
    }
}
