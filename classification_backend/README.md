# Hardware classification API

This service preserves the admin-only, read-only `/v1/classification` endpoint.
It uses the existing Supabase session RPC and the existing hardware taxonomy.

Set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`, install
`requirements.txt`, then run `python run_api.py` from this directory. Gemini
classification additionally requires `GEMINI_CLASSIFICATION_KEY`.

On Vercel, `main.py` exposes the app as a private service. The public
`classification_gateway` calls it through the `CLASSIFICATION_BACKEND_URL`
service binding. The Flutter web app uses its own `/v1/classification` route;
native builds can still set `CLASSIFICATION_API_URL` to a public API origin.

For browser clients on another origin, set `CLASSIFICATION_CORS_ORIGINS` to a
comma-separated list of allowed origins.
