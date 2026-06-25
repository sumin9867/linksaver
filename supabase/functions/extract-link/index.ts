// Supabase Edge Function: extract-link
//
// Accepts:  POST { "url": string }
// Returns:  200 { "video_url": string, "caption": string }
//           4xx/5xx { "error": string }
//
// This function is a *thin proxy*. It does NOT scrape any platform. It forwards
// the URL to an external extraction microservice (EXTRACTOR_SERVICE_URL) that
// you build and host separately, and returns that service's JSON response.
//
// Deploy:  supabase functions deploy extract-link
// Secrets: supabase secrets set EXTRACTOR_SERVICE_URL=https://your-extractor.example.com/extract

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const EXTRACTOR_SERVICE_URL = Deno.env.get("EXTRACTOR_SERVICE_URL") ?? "";
// Optional shared secret forwarded to the extractor (if it requires auth).
const EXTRACTOR_API_KEY = Deno.env.get("EXTRACTOR_API_KEY") ?? "";

const REQUEST_TIMEOUT_MS = 25_000;

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function isValidHttpUrl(value: string): boolean {
  try {
    const u = new URL(value);
    return u.protocol === "http:" || u.protocol === "https:";
  } catch {
    return false;
  }
}

serve(async (req: Request): Promise<Response> => {
  // CORS preflight.
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed. Use POST." }, 405);
  }

  if (!EXTRACTOR_SERVICE_URL) {
    return json(
      { error: "Extractor service is not configured on the server." },
      500,
    );
  }

  // Parse + validate the request body.
  let url: unknown;
  try {
    const body = await req.json();
    url = body?.url;
  } catch {
    return json({ error: "Request body must be valid JSON." }, 400);
  }

  if (typeof url !== "string" || url.trim() === "") {
    return json({ error: "Missing required field: url." }, 400);
  }
  if (!isValidHttpUrl(url.trim())) {
    return json({ error: "The provided url is not a valid http(s) URL." }, 400);
  }

  // Forward to the external extractor with a timeout.
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);

  try {
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (EXTRACTOR_API_KEY) headers["Authorization"] = `Bearer ${EXTRACTOR_API_KEY}`;

    const upstream = await fetch(EXTRACTOR_SERVICE_URL, {
      method: "POST",
      headers,
      body: JSON.stringify({ url: url.trim() }),
      signal: controller.signal,
    });

    const text = await upstream.text();
    let data: unknown = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch {
      return json(
        { error: "Extractor returned a non-JSON response." },
        502,
      );
    }

    if (!upstream.ok) {
      const message =
        (data && typeof data === "object" && "error" in data &&
          typeof (data as Record<string, unknown>).error === "string")
          ? (data as Record<string, string>).error
          : `Extractor failed (HTTP ${upstream.status}).`;
      // Map common upstream failures (private/invalid/rate-limited) through.
      const status = upstream.status >= 400 && upstream.status < 500
        ? upstream.status
        : 502;
      return json({ error: message }, status);
    }

    // Validate the shape we promise to the app.
    const videoUrl = (data as Record<string, unknown>)?.["video_url"];
    const caption = (data as Record<string, unknown>)?.["caption"];
    if (typeof videoUrl !== "string" || videoUrl === "") {
      return json(
        { error: "Extractor response did not include a video_url." },
        502,
      );
    }

    return json({
      video_url: videoUrl,
      caption: typeof caption === "string" ? caption : "",
    });
  } catch (err) {
    const aborted = err instanceof DOMException && err.name === "AbortError";
    return json(
      {
        error: aborted
          ? "The extraction service timed out. Please try again."
          : "Could not reach the extraction service.",
      },
      504,
    );
  } finally {
    clearTimeout(timer);
  }
});
