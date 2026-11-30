import SwiftUI
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// The Settings header row: avatar, username, role, host.
struct ProfileHeader: View {
    @Environment(SessionManager.self) private var session
    @State private var user: User?
    // The last avatar from disk, so the header doesn't flash the placeholder after a relaunch.
    @State private var avatar = AvatarCache.load()

    var body: some View {
        HStack(spacing: 16) {
            AvatarView(dataURL: avatar, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(user?.username ?? session.credentials?.username ?? "")
                    .font(.title3.weight(.semibold))
                Text(session.credentials?.server.host() ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let role = user?.role ?? session.credentials?.role {
                    Text(role.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent.opacity(0.15), in: .capsule)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .task { await load() }
    }

    // The header is decoration: on error the session's data stays, the other rows report the network error.
    private func load() async {
        guard let client = session.client else { return }
        user = try? await client.me()
        do {
            avatar = try await client.avatarDataURL()
            AvatarCache.save(avatar)
        } catch {}
    }
}
