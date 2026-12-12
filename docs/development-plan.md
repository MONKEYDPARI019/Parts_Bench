# Personal-first development plan

Develop and test on develop, keep main and production unchanged until reviewed. The initial preview is read-only and uses synthetic data, never production credentials or inventory. For local preview copy preview/config.js to src/config.js in a clean working copy, then serve src. Real authenticated staging is a separate milestone; do not use production data as a test fixture.

## Scope
- Inventory: categories/subcategories, quantities/locations, photos, datasheets, QR labels, low-stock alerts, purchase price/valuation, duplicate detection.
- Projects: folders/subprojects, BOM, owned vs required, reservations, shopping lists, costing, progress, photos/docs.
- Engineering: KiCad BOM, CSV/Excel, PDF, specifications, alternatives and supplier links.
- MCP: search, create projects, bulk additions, requirement generation, availability, purchase lists, usage, reports; per-user authentication and ownership.
- App: responsive dashboard, themes, PWA, offline sync, backup/restore, activity and global search.
- Security: authenticated access, isolation, scoped APIs, credential handling, export and tests.

## Milestones
1. Overview, search, theme, strict quantity handling, duplicate warnings, CSV formula mitigation, metadata export and synthetic preview. Existing app CRUD retained but not exercised in demo.
2. Separate test Supabase project/branch, schema migrations, two-user isolation tests, reliable transactional CRUD, cost/spec/photo fields and project hierarchy.
3. Reservation and shortage transactions, import/export formats, QR labels, backup/restore and offline sync.
4. Personal authenticated MCP with least privilege, test read/write tools; multi-user compatible OAuth before public distribution.
5. Personal usage, bug fixes, account deletion/privacy notice, security review and release. No public announcement until owner approval.

Preview export is metadata only; photo bytes and complete historical movements are excluded. Exact duplicate names are hints only. No reservations, automatic merging or public signup changes yet.
