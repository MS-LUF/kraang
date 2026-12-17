# CLAUDE.md

Claude Code entry point. The project guide for every agent is `AGENTS.md`,
imported below; keep this file limited to Claude-specific notes.

@AGENTS.md

## Claude Code notes

- The MicrosoftDocs MCP server is registered in `.mcp.json` (public, no
  authentication). Use it to check current Microsoft documentation; cite
  the synced copy in `raw/` in wiki pages.
- Run both gate commands of `AGENTS.md` section 6 after every change to
  `scripts/`, `Tests/`, or `wiki/`; Windows PowerShell 5.1 is
  `powershell.exe`, PowerShell 7 is `pwsh`.
- `pending-changes.md` is a gitignored sync report: read it, never commit it
  or copy its content into tracked files.
