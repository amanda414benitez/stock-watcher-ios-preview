# Stock Watcher iOS

Native SwiftUI client for the Stock Watcher portfolio workspace.

## Requirements

- Xcode 15 or newer on macOS
- iOS 17 deployment target
- A Supabase project using the same migrations as the web app
- A deployed HTTPS URL for the Stock Watcher web backend

## Configure

Set the following build settings in the active `.xcconfig` or Xcode scheme.
The repository includes Debug, Staging, and Release configuration templates:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`
- `BACKEND_BASE_URL`

For local secrets, create the ignored `Config/Local.xcconfig`; the included
templates load it as an optional override.

Only the Supabase publishable key belongs in the app. Never add a service-role
key or an OpenAI API key to the native target.

Register these Supabase Auth redirect URLs:

- `stockwatcher://auth-callback`
- `stockwatcher://auth-callback/reset-password`

Enable Google, Apple, and Facebook in the Supabase Auth provider settings. The
native client opens each provider through `ASWebAuthenticationSession`, accepts
the callback on the `stockwatcher` URL scheme, and restores the Supabase session
through the shared auth listener. The same email, OAuth identity, and RLS rules
are therefore used by the web and native clients. If provider linking is needed,
enable Supabase manual identity linking before using Settings → Connected
sign-in methods.

The app uses the same Supabase tables and row-level security policies as the
web app. It calls the existing `/api/market`, `/api/fx`, `/api/search`, and
`/api/ai/respond` endpoints through `BACKEND_BASE_URL`.

Portfolio Copilot is powered by the server-side OpenAI Responses API. The
native app sends only the Supabase bearer token to the backend; it never stores
or sends an OpenAI key. Configure `ENABLE_PORTFOLIO_COPILOT=true`,
`OPENAI_MODEL=gpt-5-mini`, and `OPENAI_API_KEY` on the deployed web backend.

The app provides live market discovery and optional direct Alpaca trading.
Users connect their own Alpaca paper or live account through the server OAuth
flow, then review and explicitly confirm buy or sell orders. The iOS app never
stores Alpaca passwords, access tokens, or brokerage account credentials. An
accepted order may fill later; users should verify the final status in Alpaca
and then record the filled transaction in the ledger. The existing broker-link
setting remains a research-only fallback for other providers.

## Native behavior

- Five tabs preserve the web workspace areas while adapting layout for iPhone
  and iPad.
- Quotes refresh while the app is visible and preserve the web app's 30-second
  polling cadence.
- Alerts are evaluated against currently fetched quotes. Background market
  monitoring and APNs delivery are intentionally not enabled until a server-side
  evaluator is available.
- CSV imports always show a validation preview before records are saved.

## Verification

Run the Swift unit tests and launch the `StockWatcher` scheme on an iOS 17+
simulator. The repository was scaffolded from a Windows workspace, so the
Xcode build must be run on macOS.

## No-Mac, no-cost build path

The repository includes `.github/workflows/ios-build.yml`. Push this folder to
a public GitHub repository and GitHub Actions will use a standard hosted macOS
runner to resolve Supabase, build the unsigned simulator app, run the Swift
tests, launch the app in an iPhone Simulator, and capture native screenshots.
No Supabase or OpenAI secret is needed for this simulator-only workflow; the
xcconfig values remain placeholders.

To see the result without a Mac:

1. Create a public GitHub repository and upload this entire folder, including
   `.github/workflows/ios-build.yml`.
2. Open the repository's **Actions** tab and run **Stock Watcher iOS build**.
3. Open the completed workflow run and download the
   `stock-watcher-ios-previews-<run number>` artifact.
4. Open `stock-watcher-auth.png` for the sign-in screen and
   `stock-watcher-dashboard.png` for the populated native dashboard.

The screenshots are generated from the real SwiftUI app on Apple's hosted
iPhone Simulator. The workflow uses sample data only for the screenshots and
never connects to your Supabase project.

This workflow proves that the native source compiles, tests, and renders, but it
does not publish to TestFlight or the App Store and it does not create an
installable signed iPhone build. Those distribution paths require Apple
Developer Program access and signing credentials. The web project remains the
zero-cost path for real users through its installable PWA.
