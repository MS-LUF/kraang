# Kraang

<p align="center"><img src="scripts/assets/kraang.png" alt="Kraang" width="200"></p>

*I am Kraang, coming from the OPS Dimension to help you master your operations.*

Kraang is a **local, AI-maintained knowledge base for Microsoft platform
administration and identity**: PowerShell, Microsoft Entra, Active
Directory (DS, CS, FS), Windows Server, Microsoft Graph, and MSAL. An AI
agent compiles the official Microsoft documentation into an interlinked
wiki where every claim is cited, and you query it from a PowerShell CLI.

- **Windows-native.** Pure PowerShell, works on Windows PowerShell 5.1 and
  PowerShell 7. No WSL, no bash.
- **Fully local search.** [qmd](https://github.com/tobilu/qmd) (BM25,
  vector search, and LLM reranking with local models). No data leaves the
  machine.
- **Auditable answers.** Every wiki claim links to the exact upstream file
  it comes from.
- **Public and private, kept apart.** Your own procedures, JIT/JEA rights
  descriptions, and asset sheets can live in a separate private repository,
  indexed next to the public knowledge base and never leaked into it.

> **This repository is a template.** It ships the tooling, the agent
> instructions, and a ready-to-sync source configuration, but **no
> documentation and an empty wiki**: you sync the sources and let your AI
> agent build your own knowledge base. Status: work in progress;
> interfaces may still change.

## Why

The usual way to use an LLM with documents is RAG: retrieve chunks at query
time, answer, and start from scratch on the next question. Nothing
accumulates.
[Karpathy's "LLM Wiki"](https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f)
describes the alternative Kraang implements: the LLM **incrementally builds
and maintains a persistent wiki** between you and the raw sources. New
sources are read, summarized, and integrated: entity pages updated,
cross-references added, contradictions flagged. Knowledge is compiled once
and kept current. The human curates sources and asks questions; the agent
does the bookkeeping.

That fits Microsoft identity and operations work well. Questions such as
*"which Graph permission does this app registration actually need?"*,
*"how do I replace this AD FS claim rule with a Conditional Access
policy?"*, or *"what does event ID 4768 with status 0xC0000071 mean?"*
span several documentation sets published in separate repositories. Kraang
synthesizes them once, with citations, so the answer can be checked
against the official wording before it goes into a change request or an
incident record.

Kraang is a Windows and PowerShell re-implementation of the approach of
[cerebro-local](https://github.com/mbender-ms/cerebro-local), which applies
it to Azure networking. It shares no code with it.

## How it works

| Layer | Directory | Content |
|---|---|---|
| Raw sources | `raw/articles/<area>/` | Unmodified copies of upstream Microsoft documentation, synced from GitHub. Never edited by hand |
| Wiki | `wiki/` | Pages written and maintained by an AI agent: entities, concepts, comparisons, patterns, source summaries |
| Schema | [`AGENTS.md`](AGENTS.md) | The rules and workflows the agent follows to ingest, answer, and lint |

1. **Sync.** `Sync-KraangRaw.ps1` fetches each configured source area from
   GitHub, compares blob SHAs, downloads only what changed, and writes a
   report listing the wiki pages that cite changed files.
2. **Ingest.** An AI agent (any agent that reads `AGENTS.md`) updates those
   pages and writes new ones, each claim cited with a `qmd://` link into
   `raw/`.
3. **Check.** `Invoke-KraangCheck.ps1` validates every page: frontmatter,
   citations, links, and the public/private boundary.
4. **Query.** `kraang.ps1` and the interactive shell search the wiki and raw
   sources through qmd and return PowerShell objects.
5. **Publish (optional).** `Publish-KraangWiki.ps1` builds a browsable copy
   where citations become Microsoft Learn links and pushes it to a `wiki`
   branch, readable as-is on GitHub or as an Azure DevOps code wiki.

### Default source areas

`kraang.config.psd1` declares these areas, ready to sync. Remove the ones
you do not need.

| Area | Upstream repository | Scope |
|---|---|---|
| `powershell-conceptual` | MicrosoftDocs/PowerShell-Docs | Concepts, about_* topics, best practices |
| `powershell-reference-5.1` | MicrosoftDocs/PowerShell-Docs | Cmdlet reference, Windows PowerShell 5.1 |
| `powershell-reference-7` | MicrosoftDocs/PowerShell-Docs | Cmdlet reference, PowerShell 7.5 |
| `entra` | MicrosoftDocs/entra-docs | Microsoft Entra, identity platform, MSAL |
| `windows-server` | MicrosoftDocs/windowsserverdocs | Windows Server, AD DS, AD CS, AD FS, event forwarding |
| `windows-server-troubleshoot` | MicrosoftDocs/SupportArticles-docs | Troubleshooting articles: event IDs, error codes |
| `ms-graph-concepts` | microsoftgraph/microsoft-graph-docs-contrib | Microsoft Graph concepts, Entra-related only |
| `ms-graph-reference` | microsoftgraph/microsoft-graph-docs-contrib | Graph v1.0 API reference, Entra-related only |

Adding a source is a configuration entry plus a sync. Private sources can
also be local folders, platyPS help of your own modules, or
schema-validated records. Check each source's license before you share
what you build from it: [NOTICE.md](NOTICE.md) lists them and flags the
Microsoft Graph documentation, whose license is unclear.

## Quick start

Requirements: Windows 10/11 or Windows Server, Windows PowerShell 5.1,
PowerShell 7, Git, Node.js 18+, and an AI coding agent that reads
`AGENTS.md`. Full guide: [HOWTO.md](HOWTO.md).

**1. Get your copy.** Create your repository from this template (or fork
it), then clone it. Your knowledge base lives in your copy: keep it
private if you add private documentation.

```powershell
git clone <your-repository-url> Kraang
cd Kraang
```

**2. Install qmd** (the `--allow-scripts` flag is required for its local
models):

```powershell
npm install -g @tobilu/qmd --allow-scripts=node-llama-cpp,tree-sitter-go,tree-sitter-python,tree-sitter-rust,tree-sitter-typescript,tree-sitter-javascript
```

**3. Sync the documentation.** Set `KRAANG_GITHUB_TOKEN` to a GitHub token
with no scopes (it raises the API limit from 60 to 5,000 requests per hour;
the larger areas need it), then sync:

```powershell
$env:KRAANG_GITHUB_TOKEN = '<your-token>'
./scripts/Sync-KraangRaw.ps1 powershell-conceptual -DryRun   # preview one area
./scripts/Sync-KraangRaw.ps1 -All                            # sync every area (~12,000 files)
```

**4. Index.** Register the qmd collections, index, and embed (the first run
downloads ~2.3 GB of models):

```powershell
./scripts/kraang.ps1 init
```

**5. Build the wiki.** Open the repository in your AI agent and ask it, for
example: *"Ingest the powershell-conceptual area following AGENTS.md."*
Go area by area. After each ingest, run the gates and re-index:

```powershell
pwsh -NoProfile -File ./scripts/Invoke-KraangCheck.ps1 -SkipAnalyzer -SkipTests
./scripts/kraang.ps1 update
```

**6. Ask questions**, from the CLI or through your agent:

```powershell
./scripts/kraang.ps1 query "how does JEA constrain a session" -Collection wiki
./scripts/kraang.ps1 search "conditional access" -Type concept -Limit 5
./scripts/kraang-cli.ps1                       # interactive shell; free text runs a query

Import-Module ./scripts/Kraang/Kraang.psd1     # or use the module: results are objects
Search-Kraang 'JEA role capability' -Collection wiki | Select-Object -First 1 | Get-KraangDocument
```

Keep it current: re-run the sync from time to time. Its report,
`pending-changes.md`, lists the wiki pages to review; hand it to your agent.

## Working with an AI agent

[`AGENTS.md`](AGENTS.md) tells any coding agent what it needs: the hard
rules, the workflows (answer, ingest, lint, add a source), the page format,
and the gates to run. `CLAUDE.md` makes Claude Code load it automatically,
and `.mcp.json` registers the public Microsoft Learn MCP server for agents
that support MCP.

## Repository layout

```
kraang.config.psd1      Configuration: layout, qmd collections, source areas
scripts/
  Kraang/               PowerShell module: sync, search, wiki check, publish, shell
  kraang.ps1            One-shot CLI: query, search, get, update, status, init
  kraang-cli.ps1        Interactive shell
  Sync-KraangRaw.ps1    Sync from upstream
  Invoke-KraangCheck.ps1  Gates: PSScriptAnalyzer, Pester, wiki check, sources check
  Publish-KraangWiki.ps1  Publish the wiki to a wiki branch
raw/articles/           Synced upstream documentation (empty until you sync)
wiki/                   Your knowledge base (empty skeleton until you ingest)
.kraang/state/          Sync state and provenance per area
Tests/                  Pester 5 suite
docs/                   CLI specification
examples/ci/            CI templates: GitHub Actions, Azure DevOps
```

## Development

Every change must pass the gates on both Windows PowerShell 5.1 and
PowerShell 7:

```powershell
Install-Module Pester, PSScriptAnalyzer -Scope CurrentUser -Force
powershell.exe -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
pwsh -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
```

To run them in CI, copy a template from [`examples/ci/`](examples/ci/):
`github/kraang-ci.yml` to `.github/workflows/`, or
`azure-devops/azure-pipelines.yml` for Azure DevOps. Both can also publish
the wiki to a `wiki` branch.

Conventions are in [`AGENTS.md`](AGENTS.md) and contribution guidelines
in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Kraang's code and documentation are licensed under the
[Artistic License 2.0](LICENSE).

This template contains no third-party documentation. The documentation you
sync into `raw/` and the wiki pages your agent derives from it stay under
their upstream licenses (mostly CC BY 4.0 for Microsoft documentation, MIT
for code samples); see [NOTICE.md](NOTICE.md). Microsoft, Windows,
Microsoft Entra, Microsoft Graph, and PowerShell are trademarks of
Microsoft; Kraang is not affiliated with or endorsed by Microsoft.
