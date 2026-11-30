import SwiftUI
import ZiplineUI

struct AdminView: View {
    var body: some View {
        List {
            Group {
                NavigationLink(value: SettingsRoute.users) { Label("Users", systemImage: "person.2") }
                NavigationLink(value: SettingsRoute.invites) { Label("Invites", systemImage: "envelope") }
                NavigationLink(value: SettingsRoute.serverStats) { Label("Server Statistics", systemImage: "chart.xyaxis.line") }
                NavigationLink(value: SettingsRoute.maintenance) { Label("Maintenance", systemImage: "wrench.adjustable") }
                NavigationLink(value: SettingsRoute.serverSettings) { Label("Server Settings", systemImage: "slider.horizontal.3") }
            }
            .tint(Theme.accent)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Admin")
    }
}
