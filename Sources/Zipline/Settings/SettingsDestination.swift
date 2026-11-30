import SwiftUI
import ZiplineKit
import ZiplineUI

struct SettingsDestination: View {
    @Environment(SessionManager.self) private var session
    let route: SettingsRoute

    var body: some View {
        switch route {
        case .profile: ProfileEditView()
        case .password: PasswordChangeView()
        case .stats: StatsView()
        case .tags: TagsView()
        case .uploadDefaults: UploadDefaultsView()
        case .security: SecurityView()
        case .exports: ExportsView()
        case .admin: AdminView()
        case .server: ServerInfoView()
        case .diagnostics: DiagnosticsView(session: session)
        case .passkeys: PasskeysView()
        case .sessions: SessionsView()
        case .linkedAccounts: LinkedAccountsView()
        case .apiToken: APITokenView()
        case .users: UsersView()
        case .user(let user): UserDetailView(user: user)
        case .invites: InvitesView()
        case .serverStats: ServerStatsView()
        case .maintenance: MaintenanceView()
        case .serverSettings: ServerSettingsView()
        }
    }
}
