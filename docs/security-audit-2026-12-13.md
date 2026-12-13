# Private preview security review — 2026-12-13

Scope: develop, parts-bench-dev, protected Vercel preview; original production untouched.
- Live session RLS, explicit approved OAuth read/write access, numeric/ID/referential/reservation checks in DB, strict payload validation at RPC and MCP boundary.
- Keep memory-free browser login persistence with verified server identity. Guard background refresh against editing/session races; hide account email from toolbar. Never copy tokens across origins. Explicit signout and revoked sessions still require login.
- Restrictive CSP, no-store, no-referrer, framing and MIME protections, robots exclusion. CDN SDK pinned, not yet independently integrity-pinned.
- Existing auth consent wording now explains scoped writes and grant requirement.
- CSV formula-prefix, KiCad quantity and XLSX malformed cell checks.
- Large workspace performance, private test signup restrictions, MFA, leaked-password protection, independent penetration testing, browser/Windows integration, and production migration remain open.
- Source-level tests: [["tests/bench-core.test.cjs","34 domain assertions passed"],["tests/bench-fuzz.test.cjs","{\n  \"operations\": 1000,\n  \"accepted\": 904,\n  \"rejected\": 96,\n  \"stockInvariantChecks\": 10848\n}"],["tests/engineering.test.cjs","Engineering tests passed"],["tests/verification-purchases.test.cjs","Verification and purchasing regression tests passed"],["tests/project-consumption.test.cjs","9 project consumption compatibility checks passed"]]. Database tests executed in rollback transactions; existing workspace hash preserved to be checked after deployment.

## Final verification

- Purchase shortage reconciliation now tracks generated entries separately, preserves manual/legacy purchases, and adjusts or clears generated shortages. SQL rollback test and JS regression passed. Inventory search supports optional pagination; potential LED color-name duplicates are flagged only, not merged.
- 34 core assertions, 1,000 fuzz operations (10,848 stock invariant checks), engineering, verification, purchase provenance, 9 project-consumption checks, 6 consent checks, session refresh/race/stale-save/logout simulation, 16 simulated UI actions across seven screens, 9 legacy metric assertions, QR SVG and XLSX archive checks passed.
- Actual MCP inventory, project, BOM and stock movement reads passed after the final edge deployment (version 5). Database revision and state hash match the start of the audit; no retained test writes. Credential pattern scan of 13 selected current files found no high-risk matches; not a complete history or supply-chain scan.
- Protected preview deployment is READY, source build 9620cfca5a181bc8cfecf4456ce33a5919733d82. Stable preview alias https://parts-bench-private-test-optimus-6c49.vercel.app/ mapped to that deployment; original production deployment untouched. Vercel Authentication remains enabled at project scope; no new share/bypass links were created in this audit. Anonymous alias access and effective HTTP headers require independent browser/network verification.
- The current browser-only app stores Supabase access/refresh tokens in local storage for persistence; CSP is configured, SDK is pinned but not independently SRI-verified. Full browser and installed Windows testing, native Excel import compatibility, account invitation/registration controls, MFA, password protection warning, full history secret scan, backups/recovery and performance testing remain pre-release gates.
