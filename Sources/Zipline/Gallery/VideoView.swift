import AVFoundation
import AVKit
import SwiftUI
import ZiplineKit
import ZiplineUI

/// Video and audio playback from the authenticated `raw` endpoint (with the unlock token for password-protected files).
/// Only the current page holds a player; it stops when paged away. No fallback to the public link: that
/// would consume the view counter (and delete the file with `deleteOnMaxViews`).
struct VideoView: View {
    let file: ZiplineFile
    let client: ZiplineClient
    let accessToken: String?
    let isActive: Bool
    /// The server signalled with 3018 that a password is required (search results carry no password flag).
    var onLocked: () -> Void = {}

    @State private var player: AVPlayer?
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            if let player {
                VideoPlayer(player: player)
            } else if let errorMessage {
                ErrorPage(message: errorMessage, retry: { Task { await prepare() } })
            } else {
                ProgressView()
            }
        }
        .motion(Motion.smooth, value: player == nil)
        .motion(Motion.smooth, value: errorMessage)
        .task(id: isActive) {
            if isActive {
                await prepare()
            } else {
                player?.pause()
            }
        }
        .onDisappear { player?.pause() }
    }

    private func prepare() async {
        guard player == nil else { return }
        errorMessage = nil
        var raw = client.rawRequest(fileID: file.id, accessToken: accessToken)
        // First one byte over the protected (redirect-refusing) connection: this reveals 3018 and 3xx too,
        // before AVFoundation would request it with its own session, token included.
        raw.headers["Range"] = "bytes=0-0"
        do throws(ZiplineError) {
            _ = try await client.send(raw)
        } catch {
            if Task.isCancelled { return }
            if case .api(_, 3018?, _) = error { onLocked(); return }
            errorMessage = (error.logged() ?? error).userMessage
            return
        }

        let request = client.urlRequest(client.rawRequest(fileID: file.id, accessToken: accessToken))
        guard let url = request.url else { return }
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": request.allHTTPHeaderFields ?? [:]])
        let playable = (try? await asset.load(.isPlayable)) == true
        if Task.isCancelled { return }
        guard playable else {
            errorMessage = "This format can't be played here."
            return
        }
        // The silent switch shouldn't mute the video (playback here is always at the user's request).
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
    }
}
