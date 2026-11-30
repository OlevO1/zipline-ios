<p align="center">
  <img src="https://raw.githubusercontent.com/OlevO1/zipline-ios/main/assets/icon.png" width="96" height="96" alt="Zipline for iOS">
</p>

<h1 align="center">Zipline for iOS</h1>

<p align="center">A native SwiftUI iPhone client for <a href="https://github.com/diced/zipline">Zipline</a> v4, the self-hosted file, image and link sharing server.</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/OlevO1/zipline-ios/main/screenshots/gallery.png" width="260" alt="Gallery">
  <img src="https://raw.githubusercontent.com/OlevO1/zipline-ios/main/screenshots/upload.png" width="260" alt="Upload">
  <img src="https://raw.githubusercontent.com/OlevO1/zipline-ios/main/screenshots/settings.png" width="260" alt="Settings">
</p>

> **Built by AI.** Designed, written and reviewed by AI agents running Claude Opus 5.5 and Claude Fable 5.2. A human set the requirements and tested every build on a real iPhone.

## Features

- Gallery of your uploads, newest first
- Upload photos, videos, files and clipboard content
- Share to Zipline from any app, with a confirmation first
- Shorten links
- Manage files, folders and tags
- Admin: users, invites and server settings

## Requirements

- iPhone on iOS 27 or later
- A Zipline v4 server

## Install

The app is not on the App Store. Download the unsigned IPA from [Releases](../../releases) and sign it with one of these:

| Tool | You need |
|---|---|
| [Feather](https://github.com/khcrysalis/Feather) | A signing certificate |
| [AltStore](https://faq.altstore.io/) | A free Apple ID and a computer |
| [SideStore](https://docs.sidestore.io/) | A free Apple ID |
| [Sideloadly](https://sideloadly.io/) | A free Apple ID and a computer |

With a free Apple ID the app expires after 7 days. The share extension was tested with Feather.

## Build

Built with [xtool](https://github.com/xtool-org/xtool), no Xcode needed (Linux or WSL).

```sh
cd Core && swift test   # tests
xtool dev build         # app and share extension
scripts/ship.sh         # unsigned IPA in build/ipa/
```

Needs Swift 6.4, xtool 1.24.0 and the iOS SDK from Xcode 27 (`xtool sdk install Xcode_27.xip`). See [AGENTS.md](AGENTS.md) for the code layout and conventions.

## Notes

- Without the Associated Domains entitlement (not available with sideloading certificates), passkey and Google sign-in open in the browser.
- The API token is stored only in the Keychain and never logged.

## Credits

- [Zipline](https://github.com/diced/zipline) by diced. This is an independent client, not affiliated with the Zipline project.
- [SwiftPieces](https://github.com/Saivion/SwiftPieces) components (MIT + Commons Clause, see `Sources/SwiftPieces/LICENSE`).

## License

[MIT](LICENSE)
