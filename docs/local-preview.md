# Local interactive workspace

Open lab.html on the development preview. This is a separate personal-first prototype, not a replacement for the authenticated hosted application. It starts with synthetic sample data, persists only in browser localStorage, and does not use Supabase. No production data was copied. Do not enter confidential data. Backup JSON includes local attachments and can restore only this version of the local workspace; export before clearing browser data. CSV is Excel-compatible, not native XLSX. Print to save as PDF. KiCad-style Value/Qty CSV/TSV is supported; review imported mapping. Alternative part notes are manual. No QR, camera AI, remote MCP, account authentication, offline sync or remote backups yet. Local storage is neither encrypted nor shared between browsers.

Run via a static server, e.g. python -m http.server 8080 --directory src, then open /lab.html. The original index.html remains available in source.
