# Private preview security review — 2026-12-13

Scope: develop, parts-bench-dev, protected Vercel preview; original production untouched.
- Live session RLS, explicit approved OAuth read/write access, numeric/ID/referential/reservation checks in DB, strict payload validation at RPC and MCP boundary.
- Keep memory-free browser login persistence with verified server identity. Guard background refresh against editing/session races; hide account email from toolbar. Never copy tokens across origins. Explicit signout and revoked sessions still require login.
- Restrictive CSP, no-store, no-referrer, framing and MIME protections, robots exclusion. CDN SDK pinned, not yet independently integrity-pinned.
- Existing auth consent wording now explains scoped writes and grant requirement.
- CSV formula-prefix, KiCad quantity and XLSX malformed cell checks.
- Existing pending-purchase provenance, large workspace performance, private test signup restrictions, MFA, leaked-password protection, independent penetration testing, browser/Windows integration, and production migration remain open.
- Source-level tests: [["tests/bench-core.test.cjs","34 domain assertions passed"],["tests/bench-fuzz.test.cjs","{\n  \"operations\": 1000,\n  \"accepted\": 904,\n  \"rejected\": 96,\n  \"stockInvariantChecks\": 10848\n}"],["tests/engineering.test.cjs","Engineering tests passed"],["tests/verification-purchases.test.cjs","Verification and purchasing regression tests passed"],["tests/project-consumption.test.cjs","9 project consumption compatibility checks passed"]]. Database tests executed in rollback transactions; existing workspace hash preserved to be checked after deployment.
