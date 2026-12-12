# Private local MCP (experimental)

Node.js 20+; no external dependencies. Export a local JSON backup from the interactive preview, keep the file outside Git, and configure an MCP client that supports local stdio servers using client-config.example.json. Default is read-only. Add --allow-write only for a separate test backup if you explicitly want client mutations. Changes affect the exported file, not the browser workspace or Supabase. Import the updated file via backup restore only after review. Do not run concurrent external file editors; the server detects stale state and uses a lock plus atomic replacement for its own writes. The server intentionally does not accept passwords, Supabase secrets or network requests.

Tools: search_components, inventory_report, list_projects, check_project, review_kicad_bom; with write opt-in, add_components, create_project, update_stock, set_bom_line, generate_buylist.

This is local stdio, not a remote ChatGPT plugin. Remote OAuth, live cloud inventory synchronization and client interoperability testing remain required. Never commit backup files or tokens. Test with synthetic data first.
