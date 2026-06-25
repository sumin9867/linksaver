# LinkSaver Extractor Service

A small Node + `yt-dlp` microservice that resolves a post URL into a direct,
downloadable video URL + caption. The Supabase `extract-link` Edge Function
proxies to this service via `EXTRACTOR_SERVICE_URL`.

```
POST /extract   { "url": "https://www.facebook.com/watch/?v=..." }
  200  { "video_url": "https://...cdn.../video.mp4", "caption": "..." }
  4xx/5xx  { "error": "human readable message" }

GET  /health    { "ok": true }
```

## What works without login

`yt-dlp` resolves **public** posts on many platforms with no credentials:
Facebook, YouTube, TikTok, X/Twitter, Reddit, and more.

**Instagram is login-walled** — logged-out requests get an empty response.
The service returns a clear *"requires login"* error for those. To enable
Instagram you must supply cookies (see below), which carries a higher risk of
Terms-of-Service violation and account suspension — use at your own discretion.

## Run locally

```bash
cd extractor-service
npm install
# yt-dlp must be on PATH, or set YTDLP_PATH to its binary:
YTDLP_PATH=/path/to/yt-dlp npm start
# test:
curl -X POST localhost:8080/extract -H 'content-type: application/json' \
  -d '{"url":"https://www.facebook.com/watch/?v=10153231379946729"}'
```

## Environment variables

| Var | Purpose |
| --- | --- |
| `PORT` | Listen port (default 8080). |
| `EXTRACTOR_API_KEY` | If set, callers must send `Authorization: Bearer <key>`. Set the SAME value as the Supabase `EXTRACTOR_API_KEY` secret so the Edge Function is authorized. |
| `YTDLP_PATH` | Path to the `yt-dlp` binary (default `yt-dlp` on PATH; the Docker image installs it). |
| `IG_COOKIES_FILE` | Optional path to a Netscape-format `cookies.txt`. When set, Instagram URLs are fetched with these cookies. |
| `EXTRACT_TIMEOUT_MS` | Per-request timeout (default 25000). |

## Deploy

The `Dockerfile` bundles Node + Python + `yt-dlp` + `ffmpeg`.

### Render (easiest)
1. Push this repo to GitHub.
2. Render → **New ▸ Blueprint**, pick the repo (uses `render.yaml`).
3. After deploy, your URL is `https://<name>.onrender.com`.
4. In Supabase, set `EXTRACTOR_SERVICE_URL=https://<name>.onrender.com/extract`.

### Fly.io
```bash
cd extractor-service
fly launch --no-deploy        # accept the included fly.toml, pick a unique name
fly secrets set EXTRACTOR_API_KEY=your-shared-secret   # optional
fly deploy
# EXTRACTOR_SERVICE_URL = https://<app>.fly.dev/extract
```

### Any Docker host / VPS
```bash
docker build -t linksaver-extractor .
docker run -p 8080:8080 -e EXTRACTOR_API_KEY=your-secret linksaver-extractor
```

## Wiring it to Supabase

```bash
supabase secrets set EXTRACTOR_SERVICE_URL=https://your-host/extract
# If you set EXTRACTOR_API_KEY here, set the identical value on the service too:
supabase secrets set EXTRACTOR_API_KEY=your-shared-secret
```

No app or Edge Function code changes are needed — the function already forwards
`POST { url }` and the `Authorization` header to `EXTRACTOR_SERVICE_URL`.

## Enabling Instagram (optional, higher risk)

1. Log into Instagram in a browser, export cookies to Netscape `cookies.txt`
   (e.g. a "Get cookies.txt" browser extension).
2. Provide the file to the container and point `IG_COOKIES_FILE` at it
   (mount it as a secret/volume; do **not** bake it into the image).
3. Instagram URLs will then be fetched with those cookies. Expect breakage when
   cookies expire and accept the ToS/ban risk.
