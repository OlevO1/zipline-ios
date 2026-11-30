# AGENTS.md

Guidance for AI coding agents (and humans) working on Zipline for iOS. Read `README.md` first for what the app does.

## Build and test

- **Toolchain:** Swift 6.4, xtool 1.24.0 (not the 2.0 beta), iOS SDK from Xcode 27. Build on Linux or WSL; there is no Xcode project, simulator or SwiftUI preview.
- **Core tests** (Linux): `cd Core && swift test`. These must be green before you land anything.
- **iOS build:** `xtool dev build` in the repo root. Expect "Build complete" with no new warnings.
- **IPA:** `scripts/ship.sh [--bump]`. It fails if the share extension binary lost its principal class, if the SDK version in a binary is below 27, or if the app and extension versions differ. Only bump `VERSION` when you are asked to ship.
- **Live tests:** `Core/Tests/ZiplineIntegrationTests` skip unless `ZIPLINE_IT_URL`, `ZIPLINE_IT_USER` and `ZIPLINE_IT_PASS` are set. Against a real account, create only `zl-ios-test-…` objects, upload with `x-zipline-deletes-at: 1h`, and delete exactly what you created. Never change server settings, users, tokens, 2FA or sessions from a test.

UI can only be checked on a physical device. Put logic in `Core` where it can be tested, and end UI work with a short phone checklist.

## Architecture

| Module | Rules |
|---|---|
| `Core` / `ZiplineKit` | May import only Foundation, Observation and Synchronization, because it builds and tests on Linux. Holds the API client (`ZiplineClient`, endpoints, models), `AuthService`, `WebAuthn`, `SessionManager`, the upload engine (`UploadOptions`, `Multipart`, `ChunkPlan`, `Uploader`, `UploadQueue`) and view models. |
| `ZiplinePlatform` | iOS-only glue, linked into both the app and the share extension: `URLSessionTransport`, `RedirectGuard`, `DownloadSizeLimit`, `ImageLoader`, `KeychainStore`/`CredentialStore`, `PasskeyAuthenticator`, `WebLoginView`, `SharedItemLoader`, `UploadStaging`, `Logger` categories. |
| `ZiplineUI` | Shared SwiftUI: `Theme`, `Motion`, components (`FileGrid`, `RemoteImage`, `ErrorBanner`, toasts…), sign-in flow, upload UI, share-extension UI. Also linked into the extension. |
| `Zipline` | The app's screens. |
| `ZiplineShare` | `ShareViewController` only. Its linker flag (`-u _OBJC_CLASS_$_ShareViewController`) keeps the class from being dead-stripped. Don't remove it, or the extension disappears from the share sheet. |
| `SwiftPieces` | Vendored third-party components in Swift 5 mode. Don't edit them beyond the marked Zipline tweaks (no glass necks; `SecureEntry` has a leading icon and an inline reveal button, like `FormField`); keep their `LICENSE`. |

## Conventions

- **Swift 6** language mode with strict concurrency, except the `SwiftPieces` target. Network calls are `async throws(ZiplineError)`, and every error shown to the user goes through `ZiplineError.userMessage`.
- **Not available with xtool on Linux:** `#Preview`, SwiftData `@Model`, asset catalogs, `.xcstrings`, storyboards and App Intents. Resources go through `xtool.yml`.
- **Extension-safe code:** `ZiplineUI` and `ZiplinePlatform` run in the share extension, so don't use `UIApplication.shared` there; use `@Environment(\.openURL)` instead. The extension has a memory limit of about 120 MB, so never load a whole file into `Data`; stream it from disk.
- **Language:** English only, with Apple HIG casing (Title Case for buttons, titles and menu items; sentence case with a full stop for messages). Use `n.counted("file")` for plurals and `en_US` formatting.
- **Design:** clean and readable. Liquid Glass belongs only on the main chrome: the tab bar, navigation bars and toolbars, the gallery's "+" upload button, and the file viewer's floating controls. Everything else uses solid system styles. The SwiftPieces fields and button on the sign-in screens are the one accepted exception. Colors come from `Theme`: `accent` for tinted text and glyphs, `accentFill` under white text (prominent buttons). Never put `.tint` above a `.toolbar`: an explicit tint also colors the navigation and toolbar buttons, which stay white. The accent goes only on the tab bar (`MainTabView`, the tabs reset it) and on the Settings and Admin row icons.
- **Motion:** use the tokens in `ZiplineUI/Design/Motion.swift` (`snappy`, `smooth`, `fade`, `.motion(_:value:)`, `.pressable`). Respect Reduce Motion, which falls back to a fade. Don't animate on every scroll frame, and don't attach implicit animations to whole lists bound to fast-changing values.
- **Haptics:** a normal amount. Use them for meaningful outcomes (success, error, destructive confirmation), selection changes in pickers, multi-select toggles and zoom limits. Skip them for routine navigation and plain button presses.
- **One main type per file**, folders by feature. Don't add abstractions "for later".

## Security rules

- The API token, passwords, cookies, TOTP codes and secrets never appear in logs, UserDefaults, files or crash text. Log usernames and file names only with `privacy: .private`. Never log query strings, because they can carry file access tokens.
- Authenticated requests go through `RedirectGuard.makeSession()`: an ephemeral session with no cookies, no cache and no cross-origin redirects. Don't use `URLSession.shared` for anything that carries `Authorization`.
- Keychain items are `AfterFirstUnlockThisDeviceOnly`.
- Secrets go to the pasteboard only through `UIPasteboard.copySecret` (local-only, expires after 60 s).
- Respect the response size caps in `DownloadSizeLimit`.
- Signing out must purge the stored login, the image cache, `URLCache`, downloads and staged uploads.

## Zipline API quirks

These were verified against a live v4.8.4 server.

- `Authorization` carries the raw token, with no `Bearer` prefix. Sign in with the session cookie, exchange it via `GET /api/user/token`, then log the temporary session out.
- File URLs from the server are relative (`/u/…`), and the route is configurable (`/api/server/settings/web`). Never hard-code `/u` or `/go`.
- `password` (whether a file is protected) only appears in the unsearched file list and in `recent`. Elsewhere, a `3018` response means the file needs a password.
- The single upload endpoint mangles non-ASCII original names. `/api/upload/partial` keeps them, because the name travels URL-encoded in `x-zipline-p-filename`.
- In a chunked upload, `partialToken` is single-use. A failed chunk makes the server drop the whole partial, so restart the file from the first chunk.
- Responses come with `Cache-Control: no-store`, which is why `ImageLoader` keeps its own disk cache of downsampled images.
- `/api/user/sessions` returns `{current, other}`. `/api/server/settings` returns `{settings, tampered}`, where `settings` has flat keys.

## Working in parallel

When several agents work at once, each uses its own `git worktree` and branch, stages files by path (never `git add -A`), runs `swift test` and `xtool dev build`, rebases onto `main`, and lands with `git merge --ff-only`. Never push, force, stash or `reset --hard` unless the user asks.
