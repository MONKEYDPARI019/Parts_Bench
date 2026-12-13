# Remote MCP development endpoint

Read-only, per-user authorization via Supabase Auth. Every request validates the bearer token with Auth; the Data API enforces workspace RLS. OAuth client writes are blocked by RLS. The gateway JWT check is disabled because the handler validates tokens itself. OAuth server and consent UI must be configured and client compatibility verified before connecting ChatGPT. No service-role key is used. Do not enable dynamic client registration until consent and client restrictions have been reviewed.
