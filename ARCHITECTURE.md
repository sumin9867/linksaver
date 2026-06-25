# LinkSaver — Architecture

## Overview

LinkSaver is a Flutter app with a Supabase backend. The app's own code is
**platform-agnostic**: it never scrapes any social platform. All extraction is
delegated to an external microservice that the Supabase Edge Function proxies to.

```
┌──────────────┐   share    ┌───────────────────────────────────────────┐
│  Other app   │ ─────────► │                LinkSaver (Flutter)         │
│ (browser/IG) │  a link    │                                            │
└──────────────┘            │  ShareService (receive_sharing_intent)     │
                            │            │ URL                           │
                            │            ▼                               │
                            │        ShareBloc  ── orchestrates ──┐      │
                            │            │                        │      │
                            └────────────┼────────────────────────┼──────┘
                                         │ 1. extractLink(url)     │
                                         ▼                         │
                            ┌─────────────────────────┐            │
                            │  Supabase Edge Function  │            │
                            │      `extract-link`      │            │
                            │  • verify JWT            │            │
                            │  • validate URL          │            │
                            │  • proxy ↓               │            │
                            └────────────┬─────────────┘            │
                                         │ POST { url }             │
                                         ▼                          │
                            ┌─────────────────────────┐             │
                            │  External Extractor svc  │  (yours)   │
                            │  EXTRACTOR_SERVICE_URL   │             │
                            │  returns:                │             │
                            │  { video_url, caption }  │             │
                            └────────────┬─────────────┘             │
                                         │ JSON                      │
                                         ▼                           │
                            { video_url, caption } ──────────────────┘
                                         │
        ┌────────────────────────────────┼─────────────────────────────────┐
        │ 2. download video              │ 3. copy caption   4. persist row │
        ▼                                ▼                   ▼
┌──────────────────┐          ┌──────────────────┐   ┌────────────────────┐
│ DownloadService  │          │ ClipboardService │   │ ApiService.save... │
│ http GET video   │          │ Clipboard.setData│   │ insert into        │
│ → saver_gallery  │          │                  │   │ `downloads` (RLS)  │
│ → device gallery │          └──────────────────┘   └────────────────────┘
└──────────────────┘
        │
        ▼
  Toast: "Video saved, caption copied!"  +  history card prepended
```

## Components

### Flutter

- **ShareService** (`services/share_service.dart`)
  Wraps `receive_sharing_intent`. Exposes the initial shared URL (cold start)
  and a stream of subsequently shared URLs (warm start). Extracts the first
  `http(s)` URL out of shared text (apps often share "caption … https://link").

- **ShareBloc** (`blocs/share/`)
  The pipeline orchestrator. On `SharedLinkReceived` it:
  1. `ApiService.extractLink(url)` → calls the Edge Function.
  2. `DownloadService.downloadAndSaveToGallery(video_url)`.
  3. `ClipboardService.copy(caption)`.
  4. `ApiService.saveDownload(...)` → persists history (non-fatal on failure).

  It emits `ShareStatus` transitions (`extracting → downloading → success` /
  `failure`) that the UI renders as a spinner overlay, a success toast, or an
  error dialog.

- **AuthBloc** (`blocs/auth/`)
  Mirrors Supabase's `onAuthStateChange` into an `AuthStatus`
  (`unknown / authenticated / unauthenticated`) and handles sign in/up/out.
  `main.dart`'s `_AuthGate` uses it to gate the home screen.

- **HistoryBloc** (`blocs/history/`)
  Loads the user's `downloads` rows and supports pull-to-refresh and optimistic
  prepend of a freshly-saved item.

- **ApiService** (`services/api_service.dart`)
  The only component that talks to Supabase Postgrest + Functions. Translates
  network/function errors into UI-safe `ExtractionException`s.

### Supabase

- **Edge Function `extract-link`** (`supabase/functions/extract-link/index.ts`)
  A thin, JWT-protected proxy. Validates the request body and URL, forwards
  `POST { url }` to `EXTRACTOR_SERVICE_URL` with a timeout, and normalizes the
  response/errors. It deliberately contains **no** scraping logic.

- **`downloads` table** (`supabase/migrations/0001_create_downloads_table.sql`)
  Columns: `id, user_id, source_url, video_url, caption, created_at`. Row Level
  Security restricts every operation to `auth.uid() = user_id`, so a user can
  only ever see or modify their own history.

## Error handling

| Failure                              | Surfaced as                                  |
| ------------------------------------ | -------------------------------------------- |
| Missing Supabase config (dart-define)| "Supabase is not configured" screen          |
| Not signed in                        | Auth screen (history is gated)               |
| Extractor down / timeout / 5xx       | `ExtractionException` → error dialog          |
| Private/invalid/rate-limited (4xx)   | Upstream message passed through → error dialog|
| Video download/save failure          | `DownloadException` → error dialog            |
| History insert failure               | Silent (user already has video + caption)    |

## Trust & data flow notes

- The anon key + Supabase URL are compile-time `--dart-define` values, never
  committed.
- The extractor URL and any extractor API key live **only** as Edge Function
  secrets; the mobile client never sees them and cannot call the extractor
  directly.
- The Edge Function requires a valid Supabase JWT, so extraction is only
  available to authenticated users.
