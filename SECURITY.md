# Security and privacy

## Hosted service
Supabase Auth stores salted password hashes, not plaintext passwords. Privileged project administrators can access account metadata and stored data. Parts Bench does not currently claim end-to-end encryption or administrator-inaccessible inventory.

Existing database policies restrict ordinary user access by user ID. Build photo storage is private and object access is scoped to user folders. These policies have been inspected but a complete two-account and API security test has not yet been performed.

## Secrets
Never commit real environment files, Supabase secret/service-role keys, database passwords, OAuth client secrets, user tokens, production exports or private inventory. Client-side code may use only the appropriate publishable key with restrictive RLS. Keep privileged credentials in protected server configuration. Rotate any accidentally exposed secret.

## Before public release
- Test anonymous, authenticated and cross-account CRUD access, including storage and cross-user references.
- Review authentication, rate limiting, dependencies, account export/deletion and retention.
- Publish an accurate privacy notice and consent flow.
- MCP must authenticate each user, validate tokens and scopes, enforce ownership, and avoid unrestricted service-role queries. Require confirmation for destructive or bulk actions.
- Do not log secrets or unnecessary personal information.

## Reporting
Do not disclose exploitable vulnerabilities or private data in public issues. Use GitHub private vulnerability reporting if enabled, or contact the maintainer privately. General product feedback is welcome in issues.
