import SwiftUI

enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case library
    case highlights
    case review
    case atlas
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library: "Library"
        case .highlights: "Highlights"
        case .review: "Review"
        case .atlas: "Atlas"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .library: "books.vertical"
        case .highlights: "highlighter"
        case .review: "rectangle.stack"
        case .atlas: "point.3.connected.trianglepath.dotted"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTab: AppTab = .library

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                NavigationSplitView {
                    List {
                        ForEach(AppTab.allCases) { tab in
                            Button {
                                selectedTab = tab
                            } label: {
                                Label(tab.title, systemImage: tab.systemImage)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(
                                selectedTab == tab ? FuzzyTheme.accent.opacity(0.12) : Color.clear
                            )
                        }
                    }
                    .navigationTitle("Fuzzy")
                    .safeAreaInset(edge: .bottom) {
                        if model.pendingSyncOperationCount > 0 {
                            Label(
                                "\(model.pendingSyncOperationCount) local changes",
                                systemImage: "internaldrive"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } detail: {
                    tabDestination(selectedTab)
                }
                .navigationSplitViewStyle(.balanced)
            } else {
                TabView(selection: $selectedTab) {
                    ForEach(AppTab.allCases) { tab in
                        tabDestination(tab)
                            .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                            .tag(tab)
                    }
                }
            }
        }
        .tint(FuzzyTheme.accent)
        .overlay(alignment: .bottom) {
            if let activity = model.importActivity {
                ImportActivityView(activity: activity)
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: model.importActivity)
        .alert(item: $model.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }

    @ViewBuilder
    private func tabDestination(_ tab: AppTab) -> some View {
        switch tab {
        case .library: LibraryView()
        case .highlights: HighlightsView()
        case .review: ReviewQueueView()
        case .atlas: AtlasView()
        case .settings: SettingsView()
        }
    }
}

private struct ImportActivityView: View {
    let activity: ImportActivity

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.stage)
                    .font(.subheadline.weight(.semibold))
                Text(activity.fileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text("\(min(activity.completed + 1, activity.total))/\(activity.total)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.12), radius: 18, y: 7)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    RootView()
        .environmentObject(AppModel.preview)
}
