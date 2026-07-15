import SwiftUI
import UniformTypeIdentifiers
import UIKit

final class ShareViewController: UIViewController {
    private var hostingController: UIHostingController<ShareImportView>?
    private var isSaving = false

    override func viewDidLoad() {
        super.viewDidLoad()
        let attachmentCount = extensionContext?.inputItems
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] }
            .count ?? 0
        let rootView = ShareImportView(
            attachmentCount: attachmentCount,
            onSave: { [weak self] in self?.save() },
            onCancel: { [weak self] in self?.cancel() }
        )
        let hostingController = UIHostingController(rootView: rootView)
        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hostingController.didMove(toParent: self)
        self.hostingController = hostingController
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        updateView(state: .saving)
        Task {
            do {
                let count = try await importSharedItems()
                await MainActor.run {
                    updateView(state: .saved(count))
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                try? await Task.sleep(for: .milliseconds(450))
                extensionContext?.completeRequest(returningItems: nil)
            } catch {
                await MainActor.run {
                    isSaving = false
                    updateView(state: .failed(error.localizedDescription))
                }
            }
        }
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: CancellationError())
    }

    private func updateView(state: ShareImportState) {
        let attachmentCount = extensionContext?.inputItems
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] }
            .count ?? 0
        hostingController?.rootView = ShareImportView(
            attachmentCount: attachmentCount,
            state: state,
            onSave: { [weak self] in self?.save() },
            onCancel: { [weak self] in self?.cancel() }
        )
    }

    private func importSharedItems() async throws -> Int {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        var importedCount = 0
        for item in items {
            for provider in item.attachments ?? [] {
                if try await importProvider(provider) {
                    importedCount += 1
                }
            }
            if let attributedContentText = item.attributedContentText,
               !attributedContentText.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                _ = try SharedImportInbox.saveText(
                    attributedContentText.string,
                    preferredName: "Shared text.txt"
                )
                importedCount += 1
            }
        }
        guard importedCount > 0 else { throw SharedImportInboxError.noSupportedItems }
        return importedCount
    }

    private func importProvider(_ provider: NSItemProvider) async throws -> Bool {
        let supportedTypes: [UTType] = [
            .pdf,
            UTType(filenameExtension: "epub") ?? .data,
            .plainText,
            UTType(filenameExtension: "md") ?? .plainText,
            .fileURL,
            .url
        ]

        for type in supportedTypes where provider.hasItemConformingToTypeIdentifier(type.identifier) {
            if type == .plainText || type.preferredFilenameExtension == "md" {
                if let text = try await loadText(from: provider, typeIdentifier: type.identifier),
                   !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    _ = try SharedImportInbox.saveText(text, preferredName: provider.suggestedName.map { "\($0).txt" } ?? "Shared text.txt")
                    return true
                }
            }

            if type == .url,
               let url = try await loadURL(from: provider),
               !url.isFileURL {
                let body = "\(url.absoluteString)\n"
                _ = try SharedImportInbox.saveText(body, preferredName: "Shared link.txt")
                return true
            }

            if let copiedURL = try await loadAndCopyFile(from: provider, typeIdentifier: type.identifier) {
                _ = copiedURL
                return true
            }
        }
        return false
    }

    private func loadAndCopyFile(from provider: NSItemProvider, typeIdentifier: String) async throws -> URL? {
        let suggestedName = provider.suggestedName
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL?, Error>) in
            provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(returning: nil)
                    return
                }
                do {
                    let preferredName = suggestedName.flatMap { suggested -> String? in
                        guard !url.pathExtension.isEmpty else { return suggested }
                        return (suggested as NSString).pathExtension.isEmpty
                            ? "\(suggested).\(url.pathExtension)"
                            : suggested
                    }
                    continuation.resume(returning: try SharedImportInbox.copy(url, preferredName: preferredName))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func loadText(from provider: NSItemProvider, typeIdentifier: String) async throws -> String? {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: typeIdentifier) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let text = item as? String {
                    continuation.resume(returning: text)
                } else if let attributed = item as? NSAttributedString {
                    continuation.resume(returning: attributed.string)
                } else if let data = item as? Data {
                    continuation.resume(returning: String(data: data, encoding: .utf8))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func loadURL(from provider: NSItemProvider) async throws -> URL? {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data,
                          let value = String(data: data, encoding: .utf8),
                          let url = URL(string: value) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

private enum ShareImportState: Equatable {
    case ready
    case saving
    case saved(Int)
    case failed(String)
}

private struct ShareImportView: View {
    let attachmentCount: Int
    var state: ShareImportState = .ready
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    Image(systemName: "books.vertical.fill")
                        .font(.title)
                        .foregroundStyle(Color(red: 0.08, green: 0.38, blue: 0.39))
                        .frame(width: 44, height: 44)
                        .background(Color(red: 0.08, green: 0.38, blue: 0.39).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Fuzzy")
                            .font(.title2.weight(.bold))
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Label("Files are copied into Fuzzy's private shared inbox and remain on this device.", systemImage: "lock.shield")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if case .failed(let message) = state {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }

                Spacer()

                Button(action: onSave) {
                    HStack {
                        if state == .saving { ProgressView().tint(.white) }
                        Text(state == .saving ? "Saving" : "Save to Fuzzy")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.08, green: 0.38, blue: 0.39))
                .controlSize(.large)
                .disabled(state == .saving)
            }
            .padding(22)
            .navigationTitle("Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
    }

    private var summary: String {
        switch state {
        case .ready, .saving:
            "\(attachmentCount) item\(attachmentCount == 1 ? "" : "s") ready to import"
        case .saved(let count):
            "Saved \(count) item\(count == 1 ? "" : "s")"
        case .failed:
            "Import needs attention"
        }
    }
}
