# Agentic implementation prompt: Stock Watcher iOS

You are the implementation agent for a native iOS 17+ SwiftUI client named
Stock Watcher. Work in the existing Xcode project in this folder and preserve
the paired web project at `C:\Users\Amanda\OneDrive\Documentos\stock watching app`.

## Mission

Deliver a production-shaped native client with full signed-in workspace parity.
Do not use a WebView and do not create a parallel backend. Reuse the existing
Supabase project, tables, migrations, RLS policies, and web API contracts.

## Required workspace

Implement five native tabs using `TabView` and per-tab `NavigationStack`:

- Dashboard: overview, holdings, charts, quote freshness, benchmark context
- Ledger: transactions, cash, income, and corporate actions
- Monitor: watchlist, alerts, notifications, news, and earnings calendar
- Insights: data health, Copilot chat, and reports
- Settings: profile, security, provider linking, integrations, sharing, import/export

Preserve FIFO, LIFO, HIFO, fees, partial sells, realized and unrealized gains,
FX conversion, benchmark normalization, and time-weighted return behavior using
`Decimal`. Keep loading, empty, stale, offline, and error states explicit.

## Authentication

Use the existing Supabase Swift SDK and the publishable key only. Implement:

1. Email/password sign-up with verification, sign-in, session restoration,
   password recovery, password update, sign-out, and account deletion.
2. Google, Apple, and Facebook through Supabase hosted OAuth and
   `ASWebAuthenticationSession`, using `stockwatcher://auth-callback`.
3. Cancelled/failed OAuth flows must return to the auth screen with a useful
   error and must not create a partial local session.
4. Settings must expose provider linking through Supabase manual identity
   linking. The project owner must enable that Supabase Auth option first.
5. Keep all provider secrets in Supabase. Never ship OAuth client secrets,
   service-role keys, or an OpenAI key in the native app.

The web callback is `app/auth/callback/route.ts`. It exchanges the browser PKCE
code for a secure cookie session. Native API calls send
`Authorization: Bearer <Supabase access token>` to the shared backend.

## Backend contracts

Keep these routes typed and compatible:

- `GET /api/market?symbol=&window=`
- `GET /api/fx?to=&from=`
- `GET /api/search?q=`
- `POST /api/ai/respond` with `{ question, threadId? }`

Protected backend routes must accept both the browser session cookie and a
Supabase bearer token, then rely on the user's RLS identity. Copilot must call
OpenAI only server-side, use `store: false`, ground responses in the signed-in
user's ledger, refuse trade execution/recommendations, and return citations and
freshness/limitation context. Leave Copilot disabled until a usage budget is
explicitly enabled with `ENABLE_PORTFOLIO_COPILOT=true`.

## Native UX requirements

Use the existing forest green, bone background, copper accents, restrained
cards, clear financial labels, Dynamic Type, VoiceOver labels, and native touch
targets. Poll quotes every 30 seconds only while the app is visibly active.
Search must debounce. Show stale/unavailable states instead of fabricating data.
Alerts evaluate only against quotes fetched in the foreground; do not claim
background monitoring or APNs support without a server-side evaluator.

CSV import must provide preview, validation, duplicate detection, confirmation,
and a share-sheet export for CSV and JSON. Transaction and alert editor sheets
must dismiss only after a successful save and must preserve primary keys on
upsert.

## Validation loop

On macOS:

1. Open `StockWatcher.xcodeproj` in Xcode.
2. Create ignored `Config/Local.xcconfig` with the Supabase URL, publishable key,
   and deployed HTTPS backend URL.
3. Resolve Swift Package Manager dependencies.
4. Run the unit tests, then build and launch on an iOS 17+ iPhone and iPad
   simulator.
5. Test OAuth callbacks by adding `stockwatcher://auth-callback` and
   `stockwatcher://auth-callback/reset-password` to Supabase URL Configuration.
6. Verify navigation across all five tabs, Copilot success/disabled/failure
   states, CSV preview/import/export, provider cancellation, and session restore.
7. Test Dynamic Type, VoiceOver, reduced motion, offline/stale quotes, RLS
   isolation, and account deletion.

Do not report the iOS build or simulator result as verified until Xcode has run
these checks on macOS. On Windows, limit verification to source review and web
tests, then provide the Mac handoff clearly.
