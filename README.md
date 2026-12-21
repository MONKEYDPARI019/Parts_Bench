# Parts Bench

AI-integrated electronics inventory and project management for hardware developers, students and laboratories.

## Application links

- [Latest private testing build](https://parts-bench-private-test-optimus-6c49.vercel.app/) — v0.9.2 development preview, not a commercial release.
- [Original production app](https://parts-bench-app.vercel.app/) — separate legacy deployment.

The latest preview was built from source commit `56b517e9a505c793c6333437a809d4aebf80344b`. The main and develop branches include the updated source; documentation-only changes do not require a deployment.

## Features

- Inventory, stock verification, duplicate detection, QR labels and stock movement history.
- Projects, BOMs, reservations, consumption and shortage detection.
- Purchase lists, including new components with zero stock until receipt.
- KiCad BOM import, CSV, Excel, JSON and reporting.
- Cloud workspace with Supabase Auth, revision-checked saves and synchronization.
- Custom remote MCP server with OAuth, scoped write grants and transactional operations.
- Installable web application.

## Source layout

- `src/`: frontend and domain logic; `cloud.html` is the updated cloud entry point.
- `supabase/`: database schemas and remote MCP function.
- `mcp/`: local MCP implementation (not feature-identical to the remote server).
- `tests/`: regression and domain tests.
- `docs/`: architecture, development and security notes.
- `preview/`: preview configuration.

## Local development

Serve `src/` with `python -m http.server 8080 --directory src` and open `http://localhost:8080/lab.html` for local testing. For cloud development, use a separate Supabase project, review the schema and configuration documentation, and provide a local config.js using the cloud configuration example. Never commit service-role keys, secrets or personal workspace data.

## Release status

Private alpha. Phase 3 security and reliability work remains in progress. Real cross-account isolation, browser acceptance, backup/restore and independent security testing are pending. See [security audit](docs/security-audit-2026-12-13.md) and [new-component purchasing](docs/new-component-purchase.md).

Supabase RLS isolates ordinary users but is not end-to-end encryption. See [SECURITY.md](SECURITY.md). No software license has been selected.
