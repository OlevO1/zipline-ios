import SwiftUI
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// Upload defaults; the share extension reads these too (`CredentialStore`).
struct UploadDefaultsView: View {
    @Environment(SessionManager.self) private var session
    @State private var defaults = UploadOptions()

    var body: some View {
        Group {
            if let client = session.client, let config = session.serverConfig {
                Form {
                    UploadOptionsForm(options: $defaults, config: config, client: client, showsFilename: false,
                                      offersCustomDate: false)
                }
                .onAppear { load(maxExpiration: config.files.maxExpiration) }
            } else {
                ErrorBanner(.network("")) { Task { await session.reloadServerConfig() } }
            }
        }
        .navigationTitle("Default Options")
        .onChange(of: defaults) { _, new in
            // an invalid password (shown under the field) isn't saved to the defaults, because it would break every upload
            guard UploadOptions.isValidPassword(new.password) else { return }
            CredentialStore.shared.saveUploadDefaults(new)
        }
    }

    /// Adjusts the saved expiry to the server's limit; `onChange` also saves the corrected value.
    private func load(maxExpiration: String?) {
        var stored = CredentialStore.shared.uploadDefaults()
        stored.expiry = stored.expiry.clamped(maxExpiration: maxExpiration)
        defaults = stored
    }
}
