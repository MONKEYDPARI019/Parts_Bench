# Parts Bench

A lightweight electronics inventory and project planning web app for makers, students and hardware developers.

**Live app:** https://parts-bench-app.vercel.app/

## Features
- Track components, quantities, locations and low-stock thresholds.
- Plan builds, assign required parts and identify shortages.
- Manage purchase lists, finished builds and stock movements.
- Mobile-friendly progressive web app (PWA).
- Supabase Auth and per-user database access policies.

## Repository status
The hosted application is live separately on Vercel. This repository is being prepared for source import; the complete application source has not yet been recovered and verified. Do not treat this repository as a runnable release or a backup of the production database.

## Privacy and security
Supabase Auth handles password hashing. The hosted service operator can access account metadata and stored inventory through privileged administrative access. Per-user row-level security is not end-to-end encryption. Never commit production credentials, user data, database exports or secret/service-role keys. See [SECURITY.md](SECURITY.md).

## Roadmap
- Complete and review source import; document reproducible self-hosting.
- Privacy notice, account export/deletion and cross-account isolation tests.
- Optional local/self-hosted privacy mode.
- Authenticated MCP integration using per-user OAuth, scoped permissions and explicit confirmation for destructive actions.
- BOM export, stock reservation and audit improvements.

Feedback and suggestions are welcome through GitHub issues. Please do not post credentials, private inventory or security vulnerability details in public issues.

A software license has not yet been selected; public visibility does not grant unrestricted reuse rights.
