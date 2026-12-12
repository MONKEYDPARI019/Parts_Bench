# QA report — interactive local development preview

Scope: local-only workbench, not a v0.9 release. Production remains unchanged. Source is on develop; deployed preview: https://parts-bench-2xsn7armv-optimus-6c49.vercel.app/ (Vercel access protection may apply).

## Executed checks
- 34 deterministic domain assertions: quantity and price limits, reservations, cross-project availability, invalid hierarchy, duplicate identifiers, purchase receipt idempotency, CSV parsing/formula protection, transactional import and backup validation.
- Seeded randomized test: 1000 operations, 904 accepted, 96 rejected, 10848 stock invariant checks. Input remained unchanged on success and failure; rejected operations did not mutate state.
- JavaScript syntax checks.
- Simulated DOM smoke checks: all seven sections, component modal, project BOM, shortage generation, repeated shortage generation, purchase receipt, rejection of duplicate receipt. These are not real-browser tests.
- Vercel preview status READY, HTML HTTP 200; production HTTP 200 and original source marker unchanged.

## Reproduction
From a fresh checkout of develop run:

    node tests/bench-core.test.cjs
    node tests/bench-fuzz.test.cjs
    node --test tests/metrics.test.cjs

Serve src locally and open /lab.html. Use sample data only. Test each browser workflow below before accepting a release.

## Remaining real-browser and integration acceptance tests
- Desktop/mobile keyboard navigation, form constraints, dialogs, reload, multiple tabs, persistence/quota errors, restore/reset confirmation, photo/PDF download and print output.
- Authenticated test accounts, two-user RLS/Storage tests, cross-user reference tests, rate limits, migrations, simultaneous writes, account export/deletion, data sync and restore.
- Native XLSX, QR labels, genuine offline PWA and synchronization, alternative suggestions, remote authenticated MCP, and full migration from existing inventory are not finished. Supabase OAuth authorization must be tested before exposing MCP tools.
- User acceptance: owner and trusted friend using dummy accounts, with a documented bug list and fixes. No public deployment or claim of zero bugs until these gates are met.

## Security
No production credentials or inventory copied into preview; no production database changes. The local browser workspace is not encrypted or account-authenticated and is not suitable for confidential data. Backup is local only.
