# Reading Log and PupCircle native apps

This workspace now contains new native SwiftUI sources for Reading Log and PupCircle. The existing web projects are not modified.

## Targets

- `ReadingLog` uses the Reading Log mobile bearer-auth contract and `readinglog://auth-callback`.
- `PupCircle` uses Supabase Auth/RLS and `pupcircle://auth-callback`.
- `StockWatcher` remains the existing target.

## Local configuration

Create an untracked `Config/Local.xcconfig` with real staging values when the services are ready. Never add service-role keys, OAuth client secrets, Apple private keys, or OpenAI keys to this workspace.

Reading Log still needs the server-side mobile auth endpoints described in the implementation plan (`/api/auth/mobile/login`, `/api/auth/mobile/signup`, `/api/auth/mobile/exchange`, and `/api/auth/mobile/revoke`).

PupCircle needs its Google, Apple, and Facebook providers enabled in Supabase Auth, with `pupcircle://auth-callback` and `pupcircle://auth-callback/reset-password` in the redirect allowlist.

## macOS verification

Open `StockWatcher.xcodeproj` on macOS with Xcode 15 or newer, select the `ReadingLog` or `PupCircle` scheme, and run on an iOS 17+ Simulator. Windows cannot run `xcodebuild`, Swift, or an iOS Simulator, so the source and project wiring must receive final compiler and UI verification on macOS.

## Run all three apps for a demo

The project exposes three app schemes:

- `StockWatcher` — the existing stock portfolio app
- `ReadingLog` — the new native reading workspace
- `PupCircle` — the new native dog marketplace workspace

They are separate installed apps, so they can coexist on the same simulated iPhone. In Xcode, choose a scheme and press `Command-R`; repeat for the other two schemes. To see them at the same time, use three Simulator device windows (for example, iPhone 15, iPhone 15 Pro, and iPhone SE) or switch between the installed apps using the Simulator app switcher. They are not tabs inside one app.

For the visual-only preview on a clean build, the Debug configurations set `CI_PREVIEW_MODE = YES`. If a scheme needs a specific screen, add the launch argument `-preview-screen dashboard` or `-preview-screen auth` in Product → Scheme → Edit Scheme → Run → Arguments. The production/staging configurations have preview mode disabled and require real service configuration.

Example macOS commands after installing Xcode:

```sh
xcodebuild -project StockWatcher.xcodeproj -scheme StockWatcher -destination 'platform=iOS Simulator,name=iPhone 15,OS=latest' build
xcodebuild -project StockWatcher.xcodeproj -scheme ReadingLog -destination 'platform=iOS Simulator,name=iPhone 15 Pro,OS=latest' build
xcodebuild -project StockWatcher.xcodeproj -scheme PupCircle -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation),OS=latest' build
```

The three commands build the three apps; launch them from Xcode to attach each app to its Simulator window.

## Windows fallback: GitHub Actions previews

Because Windows cannot run Xcode, `.github/workflows/ios-build.yml` builds all three schemes on a hosted macOS runner. It runs each scheme's unit tests, boots an iPhone Simulator, launches both the auth and dashboard preview, and uploads screenshots plus simulator-built app artifacts. Push the project to GitHub, open Actions, run `Native iOS build and simulator previews`, and download the artifacts for `StockWatcher`, `ReadingLog`, and `PupCircle`.
