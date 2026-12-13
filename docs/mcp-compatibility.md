# Multi-client MCP acceptance requirements

Parts Bench is platform-independent. Maintain one authenticated remote MCP service and the existing local stdio option. Do not fork the inventory logic per AI provider. No public launch or production access until the owner approves.

## Current state
The development endpoint exposes four read-only tools (search_components, inventory_report, list_projects, check_project). The local stdio server uses an exported JSON backup and does not synchronize with the cloud. Remote OAuth integration is not yet acceptance-tested with any AI client. The current remote server returns a fixed 2025-06-18 protocol version; the consent UI permits only HTTPS callbacks. These are compatibility gaps, not supported-client claims.

## Target clients and documentation
- ChatGPT: https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt
- Claude custom connectors: https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp
- Gemini web: https://support.google.com/gemini/answer/17209137
- Gemini CLI: https://geminicli.com/docs/tools/mcp-server/
- VS Code / Copilot: https://code.visualstudio.com/docs/agents/reference/mcp-configuration
- Cursor: https://cursor.com/docs/mcp
- Claude Code and other standards-compatible clients: verify supported transport and OAuth setup before declaring support.

## Release gates
1. Standard Streamable HTTP and protocol version negotiation; review 2025-03-26, 2025-06-18, 2025-11-25 and newer published revisions using the official MCP specification. Prefer maintained SDK and compliance tooling to bespoke protocol handling.
2. Protected resource metadata, OAuth discovery, PKCE, resource/audience binding, appropriate client registration and token refresh/revocation. Verify provider support rather than weakening authentication for a client.
3. Review native CLI loopback callback support (registered redirect only; no arbitrary redirect or blanket insecure HTTP allowance). Current consent page only accepts HTTPS.
4. Verify origin handling, invalid/expired/wrong-audience tokens, cross-user isolation, read-only client policy, safe error messages and absence of privileged server credentials.
5. For each client: connect, consent, discover tools, query synthetic inventory and projects, reject invalid arguments, disconnect/revoke, retry with expired token, record actual version and result. Do not label any integration verified until these tests pass.
6. Add mutating tools only after scoped permissions, explicit confirmations, revision checks, retries/idempotency and auditing have been tested. No raw SQL or unrestricted service role.

Official transport and auth references: https://modelcontextprotocol.io/specification/2025-11-25/basic/transports and https://modelcontextprotocol.io/specification/2025-11-25/basic/authorization . Review later revisions before implementation.
