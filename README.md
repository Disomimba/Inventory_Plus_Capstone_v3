# inventory_plus

A new Flutter project.

## Vercel services

The root `vercel.json` builds the Flutter web app, a public classification
gateway, and a private FastAPI classification backend in one project. Public
`/v1/classification` requests reach the gateway; all other paths reach the
Flutter app. The gateway obtains the backend URL from Vercel's runtime service
binding. Do not set `CLASSIFICATION_BACKEND_URL` manually.

Set `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_PUBLISHABLE_KEY` in the
Vercel project environment. The existing Flutter build script also writes its
GROQ and Gemini key variables into the public Flutter web asset `lib/.env`;
those values are visible to browser users and must not be treated as secrets.
`GEMINI_CLASSIFICATION_KEY` is required only for Gemini classification and is
used by the Python backend. For local multi-service development, run
`vercel dev --local` from the repository root with the project variables
available locally. The receipt and separate order-queue pages continue to use
their existing deployments.
