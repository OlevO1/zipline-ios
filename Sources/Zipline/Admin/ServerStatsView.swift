import Charts
import SwiftUI
import ZiplineKit
import ZiplineUI

struct ServerStatsView: View {
    @Environment(SessionManager.self) private var session
    @State private var leaves: [JSONLeaves.Leaf] = []
    @State private var statusLeaves: [JSONLeaves.Leaf] = []
    @State private var series: [JSONLeaves.Point] = []
    @State private var metric = ""
    @State private var error: ZiplineError?
    @State private var isLoading = true

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            if !series.isEmpty {
                Section {
                    Picker("Metric", selection: $metric) {
                        ForEach(metrics, id: \.self) { Text(JSONLeaves.title(forKey: $0)).tag($0) }
                    }
                    Chart(series) { point in
                        LineMark(x: .value("Time", point.date), y: .value(JSONLeaves.title(forKey: metric), point.values[metric] ?? 0))
                    }
                    .chartYAxis {
                        AxisMarks { mark in
                            AxisGridLine()
                            AxisValueLabel {
                                if let number = mark.as(Double.self) { Text(text(number, isBytes: JSONLeaves.isByteCount(key: metric))) }
                            }
                        }
                    }
                    .frame(height: 220)
                    .accessibilityLabel("\(JSONLeaves.title(forKey: metric)) over time")
                }
            }
            if !leaves.isEmpty {
                Section("Overview") { rows(leaves) }
            }
            if !statusLeaves.isEmpty {
                Section("Disk") { rows(statusLeaves) }
            }
        }
        .listStyle(.insetGrouped)
        .monospacedDigit()
        .overlay {
            if leaves.isEmpty, statusLeaves.isEmpty, error == nil, isLoading {
                ProgressView()
            }
        }
        .navigationTitle("Server Statistics")
        .motion(Motion.smooth, value: isLoading)
        .sensoryFeedback(.selection, trigger: metric) { old, _ in !old.isEmpty }
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func rows(_ leaves: [JSONLeaves.Leaf]) -> some View {
        ForEach(leaves) { leaf in
            LabeledContent(leaf.title, value: text(leaf.value, isBytes: leaf.isByteCount))
        }
    }

    private func text(_ value: Double, isBytes: Bool) -> String {
        // Int64(_:) would trap on a huge (or NaN) server value.
        isBytes ? ByteSize.format(Int64(exactly: value.rounded()) ?? (value > 0 ? .max : 0)) : value.formatted(.number.locale(Locale(identifier: "en_US")))
    }

    private var metrics: [String] {
        Set(series.flatMap(\.values.keys)).sorted()
    }

    private func load() async {
        guard let client = session.client else { return }
        // Disk status loads even if metrics are disabled on the server (3001).
        if let status = try? await client.serverStatus() {
            statusLeaves = JSONLeaves.numbers(in: status)
        }
        do {
            let stats = try await client.serverStats(from: nil, to: nil, all: false)
            leaves = JSONLeaves.numbers(in: stats)
            series = JSONLeaves.series(in: stats)
            if !metrics.contains(metric) { metric = metrics.first ?? "" }
            error = nil
        } catch {
            self.error = error.logged()
        }
        isLoading = false
    }
}
