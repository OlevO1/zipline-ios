import Charts
import SwiftUI
import ZiplineKit
import ZiplineUI

struct StatsView: View {
    @Environment(SessionManager.self) private var session
    @State private var stats: UserStats?
    @State private var activity: [ActivityDay] = []
    @State private var error: ZiplineError?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error {
                    ErrorBanner(error) { Task { await load() } }
                }
                if let stats {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        StatCard(title: "Files", value: (stats.filesUploaded ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))))
                        StatCard(title: "Favorites", value: (stats.favoriteFiles ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))))
                        StatCard(title: "Views", value: (stats.views ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))))
                        StatCard(title: "Storage", value: Formatters.size(stats.storageUsed ?? 0))
                        StatCard(title: "Links", value: (stats.urlsCreated ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))))
                        StatCard(title: "Link Views", value: (stats.urlViews ?? 0).formatted(.number.locale(Locale(identifier: "en_US"))))
                    }
                } else if error == nil {
                    ProgressView()
                }
                if !activity.isEmpty {
                    Card {
                        Chart(activity, id: \.date) { day in
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Uploads", day.uploads))
                        }
                        .frame(height: 220)
                        .accessibilityLabel("Daily uploads")
                    }
                }
            }
            .padding()
        }
        .background(Theme.groupedBackground)
        .navigationTitle("Statistics")
        .motion(Motion.smooth, value: stats == nil)
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            stats = try await client.userStats()
            activity = try await client.activity()
            error = nil
        } catch {
            self.error = error.logged()
        }
    }
}
