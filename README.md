# Parts Bench

A lightweight, mobile-friendly electronics inventory and project planning PWA for makers, students and hardware developers.

**Live app:** https://parts-bench-app.vercel.app/

## Features
- Track components, quantities, locations and low-stock thresholds.
- Plan builds, assign required parts and identify shortages.
- Manage purchase lists, finished builds and stock movements.
- Import component lists, track activity and attach build photos.
- Supabase Auth and per-user database access policies.

## Repository status
This is a sanitized snapshot of the newer live deployment, not a database backup. The uploaded local archive is an earlier version. Original PNG icons are replaced by a repository SVG because the deployment export could not recover the full binary files through its file interface. The live Vercel site has not been changed or linked to this repository. The snapshot has not yet been tested end to end.

## Run locally
1. Create your own Supabase project and provision the database and storage policies described in [docs/database.md](docs/database.md).
2. Copy `src/config.example.js` to `src/config.js`. Use your own Supabase URL and publishable key; never a service-role or secret key.
3. Run `python -m http.server 8080 --directory src` from the repository root, then open http://localhost:8080.
4. For deployment, serve `src/` over HTTPS and supply config.js separately. Do not commit production configuration.

## Privacy
Supabase Auth handles password hashing. The hosted service operator can access account metadata and stored data via administrative privileges. RLS isolates ordinary users but is not end-to-end encryption. See [SECURITY.md](SECURITY.md).

## Roadmap
- Privacy notice, account export/deletion and two-user isolation testing.
- Authenticated multi-user MCP integration with OAuth and scoped permissions.
- KiCad BOM import, CSV export, QR inventory labels and stock reservation.
- Optional local/self-hosted privacy mode.

Feedback and contributions are welcome through GitHub issues. Please do not post private inventory, credentials or vulnerability details publicly. A software license has not yet been selected.
