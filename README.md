# LinkSaver

Mobile app (Flutter + Supabase) that registers itself as a share target.
**Android is wired up; iOS has been removed for now** (re-add later with
`flutter create --platforms=ios .` plus the Share Extension steps the
`receive_sharing_intent` docs describe).

Share a link into LinkSaver and it will:

1. Send the URL to a Supabase Edge Function (`extract-link`).
2. The Edge Function **proxies** the URL to an external extraction microservice
   you host separately (`EXTRACTOR_SERVICE_URL`), which returns
   `{ "video_url", "caption" }`.
3. The app downloads the video to the device gallery, copies the caption to the
   clipboard, and shows **"Video saved, caption copied!"**.
4. The processed link is stored in the `downloads` table (per-user, RLS-enforced)
   and shown in the in-app history.

> **Note on scraping.** This codebase contains **no** platform-specific scraping
> logic. Extraction is treated as a black box behind `EXTRACTOR_SERVICE_URL`;
> the Edge Function only validates and forwards the request. You are responsible
> for the extractor service and for using it in compliance with the relevant
> platforms' Terms of Service.

---

## Tech stack

| Concern            | Choice                                            |
| ------------------ | ------------------------------------------------- |
| UI                 | Flutter (Material 3, indigo seed, light + dark)   |
| State management   | `flutter_bloc` (BLoC)                             |
| Backend / auth     | `supabase_flutter` (email/password)              |
| Share sheet        | `receive_sharing_intent`                          |
| Networking         | `http`                                            |
| Save to gallery    | `path_provider` + `saver_gallery`                 |
| Notifications      | `fluttertoast` + Material `SnackBar`/dialogs      |

---

## Project layout

```
lib/
  blocs/
    auth/        AuthBloc — email/password sign in/up/out
    share/       ShareBloc — the share → extract → download → copy pipeline
    history/     HistoryBloc — loads/refreshes the user's saved links
  models/
    download_item.dart   DownloadItem + ExtractionResult
  screens/
    auth_screen.dart     Sign in / sign up
    home_screen.dart     History + processing overlay + toasts/errors
    history_view.dart    The list of saved-link cards
  services/
    api_service.dart       Calls Edge Function + reads/writes `downloads`
    share_service.dart     Wraps receive_sharing_intent
    download_service.dart  Downloads video + saves to gallery
    clipboard_service.dart Copies caption to clipboard
    supabase_config.dart   --dart-define configuration
  theme.dart
  main.dart
supabase/
  functions/extract-link/index.ts          Deno/TS Edge Function (proxy)
  migrations/0001_create_downloads_table.sql
  config.toml
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for the full data-flow diagram.

---

## 1. Prerequisites

- Flutter (stable) — verify with `flutter doctor`.
- A [Supabase](https://supabase.com) project.
- The [Supabase CLI](https://supabase.com/docs/guides/cli) (`supabase`) for
  migrations + function deploys.
- Your own **extractor microservice** reachable over HTTPS that accepts
  `POST { "url": string }` and returns `{ "video_url": string, "caption": string }`.

---

## 2. Configure Supabase

### a. Apply the database migration

```bash
# Link the CLI to your hosted project (one-time):
supabase link --project-ref YOUR_PROJECT_REF

# Push the migration (creates `downloads` + RLS policies):
supabase db push
```

Or paste `supabase/migrations/0001_create_downloads_table.sql` into the SQL
editor in the Supabase dashboard.

### b. Enable email/password auth

Dashboard → **Authentication → Providers → Email**: enable it. For quick local
testing you may disable "Confirm email" so sign-up logs you straight in.

### c. Deploy the Edge Function

```bash
# Set the extractor URL (and optional API key) as function secrets:
supabase secrets set EXTRACTOR_SERVICE_URL=https://your-extractor.example.com/extract
# Optional:
supabase secrets set EXTRACTOR_API_KEY=your-shared-secret

# Deploy:
supabase functions deploy extract-link
```

The function verifies the caller's JWT (`verify_jwt = true` in
`supabase/config.toml`), so it can only be invoked by a signed-in user.

---

## 3. Configure & run the Flutter app

The Supabase URL and anon key are injected at build time via `--dart-define`
(kept out of source control). Copy `.env.example` to `.env` for reference, then:

```bash
flutter pub get

flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

If the defines are missing the app shows a "Supabase is not configured" screen
instead of crashing.

> Tip: put the defines in a file and use `--dart-define-from-file=env.json` to
> avoid retyping them.

---

## 4. Android: testing the share intent

The manifest already declares `ACTION_SEND` / `ACTION_SEND_MULTIPLE` for
`text/plain`, so LinkSaver appears in the system share sheet for any shared link.

**From another app:** share any link → choose **LinkSaver**.

**Via adb (simulate a share):**

```bash
adb shell am start \
  -a android.intent.action.SEND \
  -t text/plain \
  --es android.intent.extra.TEXT "https://example.com/some/video" \
  -n com.example.instgaram_buffer/.MainActivity
```

The app launches (or comes to foreground), runs the pipeline, and you should see
the processing spinner followed by the success toast. The video lands in
`Movies/LinkSaver` in the gallery and the caption is on the clipboard.

> On Android 13+ the app requests the granular media permission the first time it
> saves; accept it.

---

## 5. iOS (removed for now)

The iOS platform folder has been removed to keep the focus on Android. To add it
back later:

```bash
flutter create --platforms=ios .
```

Then set up the Share Extension in Xcode following the
[`receive_sharing_intent` iOS docs](https://pub.dev/packages/receive_sharing_intent#ios):
create a Share Extension target whose `ShareViewController` subclasses
`RSIShareViewController`, add a shared App Group to both the `Runner` and
extension targets, and declare a URL/text activation rule in the extension's
`Info.plist`. Also add `NSPhotoLibraryAddUsageDescription` to
`ios/Runner/Info.plist` so `saver_gallery` can write videos.

---

## 6. End-to-end test checklist

- [ ] Sign up / sign in works; the history screen is gated behind auth.
- [ ] Sharing a link (adb on Android) shows the processing spinner.
- [ ] On success: video appears in the gallery, caption is on the clipboard,
      "Video saved, caption copied!" toast shows, and a card appears in history.
- [ ] Extractor failure (private/invalid/rate-limited) shows a clear error dialog.
- [ ] "Copy caption again" on a history card re-copies and toasts.
- [ ] Sign out returns to the auth screen.

---

## The extractor service (real video + caption)

Extraction is handled by **our own** service in [`extractor-service/`](extractor-service/)
— a small Node + `yt-dlp` server. It resolves a shared post URL into a real
`{ video_url, caption }` with no dependency on any third-party download website.

- **Works:** public Facebook, YouTube, TikTok, X/Twitter, and more. Instagram
  works for many public reels too (yt-dlp is intermittent for logged-out IG;
  supply cookies via `IG_COOKIES_FILE` to make it reliable — see that folder's
  README, and note the ToS/account-ban tradeoff).
- **Deploy it** (Render / Fly / any Docker host), then set
  `EXTRACTOR_SERVICE_URL` (Supabase secret) to `https://<your-host>/extract`.
  Full instructions: [`extractor-service/README.md`](extractor-service/README.md).

The Supabase `extract-link` function is a thin, JWT-protected proxy to that
service; no app or function code changes are needed when you deploy/replace it.

### Paste-link fallback

Some apps (notably Instagram) don't list third-party apps in their share sheet.
For those, use the **"Paste link"** button on the home screen: copy the post link,
tap the button (it pre-fills from your clipboard), and the same
extract → download → save → clipboard pipeline runs.
