# Parts Bench

Parts Bench is a lightweight, mobile-friendly electronics inventory and project planning PWA for makers, students and hardware developers.

## Features
- Track components, quantities, locations and low-stock thresholds.
- Plan builds, assign required parts and identify shortages.
- Manage purchase lists, finished builds and stock movement history.
- Import component lists and use the app from a phone or desktop.
- Supabase Auth, Postgres and per-user row-level access policies.

Live hosted app: https://parts-bench-app.vercel.app/

## Run your own instance
This repository contains a recovered, sanitized snapshot of the deployed static app. The production service is not connected to this repository yet.
1. Create your own Supabase project, configure email authentication, and provision the application schema and storage policies (see `docs/database.md`).
2. Copy `src/config.example.js` to `src/config.js` and enter your project URL and **publishable** key only.
3. From the repository root run `python -m http.server 8080 --directory src`, then visit http://localhost:8080.
4. For static hosting, serve the contents of `src/` over HTTPS. Provide your own config.js through your deployment process. Do not commit the configured file.

The original deployment's binary PNG icons were not recoverable in full from the available interface; the repository uses a replacement SVG icon. The recovered snapshot has not yet been tested end to end.

## Privacy and security
Passwords are handled by Supabase Auth, not stored by the app in plaintext. The hosted project's operator has administrative access to account metadata and potentially stored inventory. Row-level policies isolate normal users; they do not prevent privileged administrator access. See SECURITY.md. Never use a secret/service-role key in client code.

## Roadmap
- Public privacy notice, account export/deletion and authenticated two-user isolation tests.
- Optional privacy-first local/self-hosted mode.
- Authenticated MCP integration for inventory and projects, with per-user OAuth and scoped tools.
- BOM export, stock verification, reservation and audit improvements.

Contributions and feedback are welcome through GitHub issues. A software license has not yet been selected; public visibility does not grant unrestricted reuse rights.
