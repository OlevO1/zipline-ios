import PhotosUI
import SwiftUI
import ZiplineKit
import ZiplineUI

struct ProfileEditView: View {
    @Environment(SessionManager.self) private var session
    @State private var avatar: String?
    @State private var username = ""
    @State private var savedUsername = ""
    @State private var photo: PhotosPickerItem?
    @State private var error: ZiplineError?
    @State private var isSaving = false
    @State private var saves = 0

    var body: some View {
        Form {
            if let error {
                ErrorBanner(error)
            }
            Section {
                AvatarView(dataURL: avatar, size: 96)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                PhotosPicker("Change Avatar", selection: $photo, matching: .images)
                if avatar != nil {
                    Button("Remove Avatar", role: .destructive) {
                        Task { await save(UserPatch(avatar: .clear)) }
                    }
                }
            }
            Section {
                TextField("Username", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save") {
                    Task { await save(UserPatch(username: trimmedUsername)) }
                }
                .disabled(trimmedUsername.isEmpty || trimmedUsername == savedUsername)
            }
            Section {
                NavigationLink("Change Password", value: SettingsRoute.password)
            }
        }
        .disabled(isSaving)
        .navigationTitle("Profile")
        .sensoryFeedback(.success, trigger: saves)
        .onChange(of: photo) { _, item in
            if let item { Task { await upload(item) } }
        }
        .task { await load() }
    }

    private var trimmedUsername: String { username.trimmingCharacters(in: .whitespaces) }

    private func load() async {
        guard let client = session.client else { return }
        do {
            let user = try await client.me()
            username = user.username
            savedUsername = user.username
            avatar = try await client.avatarDataURL()
            error = nil
        } catch {
            self.error = error.logged()
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        photo = nil
        guard let data = try? await item.loadTransferable(type: Data.self),
              let dataURL = UIImage(data: data)?.avatarDataURL() else {
            error = .file("The selected image can’t be read.")
            return
        }
        await save(UserPatch(avatar: .set(dataURL)))
    }

    private func save(_ patch: UserPatch) async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let user = try await client.updateMe(patch)
            try session.updateUsername(user.username)
            await load()
            saves += 1
        } catch {
            self.error = error.logged()
        }
    }
}
