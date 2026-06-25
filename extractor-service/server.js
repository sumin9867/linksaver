// LinkSaver extractor microservice.
//
// POST /extract  { "url": string }
//   200 -> { "video_url": string, "caption": string }
//   4xx/5xx -> { "error": string }
//
// It shells out to `yt-dlp` to resolve a direct video URL + caption for a given
// post URL. Works without login for public Facebook / YouTube / TikTok / X / etc.
// Instagram (and other login-walled posts) require cookies — set IG_COOKIES_FILE
// to a Netscape-format cookies.txt to enable them (see README).
//
// Auth: if EXTRACTOR_API_KEY is set, callers must send `Authorization: Bearer <key>`.
// The Supabase `extract-link` function forwards exactly that header.

import { spawn } from "node:child_process";
import express from "express";

const app = express();
app.use(express.json({ limit: "16kb" }));

const PORT = process.env.PORT || 8080;
const API_KEY = process.env.EXTRACTOR_API_KEY || "";
const YTDLP = process.env.YTDLP_PATH || "yt-dlp";
const IG_COOKIES_FILE = process.env.IG_COOKIES_FILE || ""; // optional cookies.txt
const TIMEOUT_MS = Number(process.env.EXTRACT_TIMEOUT_MS || 25000);

function isValidHttpUrl(value) {
  try {
    const u = new URL(value);
    return u.protocol === "http:" || u.protocol === "https:";
  } catch {
    return false;
  }
}

function isInstagram(url) {
  return /(^|\.)instagram\.com/i.test(new URL(url).hostname);
}

// Run yt-dlp -J (single JSON dump) and resolve its parsed metadata.
function runYtDlp(url) {
  return new Promise((resolve, reject) => {
    const args = [
      "-J", // dump single JSON, do not download
      "--no-warnings",
      "--no-playlist",
      // Only consider formats that contain BOTH audio and video (progressive /
      // muxed). DASH sources serve video-only + audio-only separately; picking a
      // video-only stream is what caused silent downloads. We can't merge
      // server-side (we only return a URL), so we must hand back a stream that
      // already has sound.
      "-f", "best[acodec!=none][vcodec!=none]/best",
      url,
    ];
    if (IG_COOKIES_FILE && isInstagram(url)) {
      args.unshift("--cookies", IG_COOKIES_FILE);
    }

    const child = spawn(YTDLP, args, { stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    const timer = setTimeout(() => {
      child.kill("SIGKILL");
      reject({ status: 504, message: "Extraction timed out." });
    }, TIMEOUT_MS);

    child.stdout.on("data", (d) => (stdout += d));
    child.stderr.on("data", (d) => (stderr += d));
    child.on("error", (err) => {
      clearTimeout(timer);
      reject({ status: 500, message: `Failed to run yt-dlp: ${err.message}` });
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      if (code === 0 && stdout.trim()) {
        try {
          resolve(JSON.parse(stdout));
        } catch {
          reject({ status: 502, message: "Could not parse extractor output." });
        }
      } else {
        reject({ status: mapErrorStatus(stderr), message: humanizeError(stderr) });
      }
    });
  });
}

// Map common yt-dlp failure strings to a user-facing message + HTTP status.
function humanizeError(stderr) {
  const s = stderr.toLowerCase();
  if (s.includes("login") || s.includes("cookies") || s.includes("empty media response")) {
    return "This post requires login (private or login-walled). It can’t be downloaded.";
  }
  if (s.includes("private")) return "This post is private and can’t be downloaded.";
  if (s.includes("not available") || s.includes("removed") || s.includes("404")) {
    return "This post is unavailable or has been removed.";
  }
  if (s.includes("unsupported url") || s.includes("no video")) {
    return "No downloadable video was found at this link.";
  }
  if (s.includes("rate") || s.includes("429")) {
    return "The source is rate-limiting requests. Try again shortly.";
  }
  return "Could not extract a video from this link.";
}

function mapErrorStatus(stderr) {
  const s = stderr.toLowerCase();
  if (s.includes("login") || s.includes("private") || s.includes("cookies")) return 403;
  if (s.includes("not available") || s.includes("removed") || s.includes("404")) return 404;
  if (s.includes("rate") || s.includes("429")) return 429;
  if (s.includes("unsupported url") || s.includes("no video")) return 422;
  return 502;
}

// Pick the best progressive MP4 (audio+video in one file) so the app can save a
// single playable file. Falls back to the top-level `url` if present.
function hasAudioAndVideo(f) {
  return (
    f &&
    f.vcodec && f.vcodec !== "none" &&
    f.acodec && f.acodec !== "none"
  );
}

// Resolve a SINGLE stream that contains BOTH audio and video, so the saved file
// actually has sound. We deliberately never fall back to a video-only stream.
function pickVideoUrl(info) {
  // 1. Honor the format yt-dlp selected via `-f` (requested_downloads), if it's
  //    a muxed stream.
  const requested = Array.isArray(info.requested_downloads)
    ? info.requested_downloads
    : [];
  for (const f of requested) {
    if (f.url && hasAudioAndVideo(f)) return f.url;
  }

  // 2. Top-level url when yt-dlp already collapsed to one muxed stream.
  if (
    typeof info.url === "string" && info.url &&
    hasAudioAndVideo(info)
  ) {
    return info.url;
  }

  // 3. Otherwise scan all formats and keep only progressive (audio+video).
  const formats = Array.isArray(info.formats) ? info.formats : [];
  const progressive = formats.filter((f) => f.url && hasAudioAndVideo(f));

  // Prefer mp4, then highest resolution/bitrate.
  progressive.sort((a, b) => {
    const mp4 = (f) => (f.ext === "mp4" ? 1 : 0);
    if (mp4(b) !== mp4(a)) return mp4(b) - mp4(a);
    return (b.height || 0) - (a.height || 0) || (b.tbr || 0) - (a.tbr || 0);
  });
  if (progressive.length) return progressive[0].url;

  // 4. Last resort: a top-level url even if codecs are unknown (some
  //    extractors don't report codecs but the stream is muxed, e.g. IG's
  //    progressive format). Better than nothing; still avoids the explicitly
  //    video-only DASH streams filtered out above.
  if (typeof info.url === "string" && info.url) return info.url;
  return null;
}

function pickCaption(info) {
  return (
    info.description ||
    info.title ||
    info.fulltitle ||
    ""
  ).toString();
}

app.get("/health", (_req, res) => res.json({ ok: true }));

app.post("/extract", async (req, res) => {
  // Optional bearer-token auth.
  if (API_KEY) {
    const auth = req.get("authorization") || "";
    if (auth !== `Bearer ${API_KEY}`) {
      return res.status(401).json({ error: "Unauthorized." });
    }
  }

  const url = req.body?.url;
  if (typeof url !== "string" || !url.trim()) {
    return res.status(400).json({ error: "Missing required field: url." });
  }
  if (!isValidHttpUrl(url.trim())) {
    return res.status(400).json({ error: "Invalid http(s) URL." });
  }

  try {
    const info = await runYtDlp(url.trim());
    const videoUrl = pickVideoUrl(info);
    if (!videoUrl) {
      return res.status(422).json({ error: "No downloadable video found at this link." });
    }
    return res.json({ video_url: videoUrl, caption: pickCaption(info) });
  } catch (e) {
    const status = e?.status || 500;
    const message = e?.message || "Extraction failed.";
    return res.status(status).json({ error: message });
  }
});

app.listen(PORT, () => {
  console.log(`LinkSaver extractor listening on :${PORT}`);
});
