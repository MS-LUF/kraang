# HOWTO — Installing Kraang on a New Environment

This guide takes a clean Windows machine to a fully working Kraang knowledge
base: prerequisites, repository setup, qmd installation, first sync, first
query, and troubleshooting.

All commands are PowerShell. Anything marked **5.1 + 7** must be validated in
both Windows PowerShell 5.1 and PowerShell 7 when changing scripts.

---

## 1. Prerequisites

### 1.1 Required software

| Software | Version | Why |
|---|---|---|
| Windows | 10 / 11 or Windows Server | The product is Windows-native; no WSL |
| Windows PowerShell | 5.1 (built-in) | One of the two supported runtimes |
| PowerShell | 7.x (`pwsh`) | Second supported runtime — [install](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) |
| Git | any recent | Clone repos; the sync pipeline uses git trees API concepts |
| Node.js | 18 or later | Runtime for `qmd` |
| npm | ships with Node.js | Installs `qmd` globally |

### 1.2 qmd (search engine)

qmd provides BM25 + vector + LLM-reranked search over the knowledge base.
Recent npm versions block install scripts by default, which silently breaks
qmd's local models — the `--allow-scripts` flag below is **mandatory**:

```powershell
npm install -g @tobilu/qmd --allow-scripts=node-llama-cpp,tree-sitter-go,tree-sitter-python,tree-sitter-rust,tree-sitter-typescript,tree-sitter-javascript
```

Notes:

- The first `embed` run downloads ~2.3 GB of local models and can take
  ~30 minutes. Budget disk space and time accordingly.
- Do not rely on the native Windows npm wrapper for qmd — it is broken.
  Kraang's module (`scripts/Kraang/`) resolves and invokes qmd directly, so
  always go through `scripts/kraang.ps1`, `kraang-cli.ps1`, or the module.

### 1.3 GitHub token (recommended)

The sync pipeline calls the GitHub API. Unauthenticated calls are limited to
60 requests/hour — not enough for the larger areas (e.g. `entra`, 5,100 files;
`windows-server`, 2,586 files). Create a classic or fine-grained PAT with
**no scopes required** (public data only) and set it in your environment:

```powershell
# Current session
$env:KRAANG_GITHUB_TOKEN = '<your-token>'

# Persistent (user scope)
[Environment]::SetEnvironmentVariable('KRAANG_GITHUB_TOKEN', '<your-token>', 'User')
```

### 1.4 AI coding agent

The wiki is written and maintained by an AI coding agent that reads
`AGENTS.md` (Claude Code, Codex, GitHub Copilot, Cursor, Kimi Code, ...).
`.mcp.json` (and `.kimi-code/mcp.json` for Kimi Code) registers the public
MicrosoftDocs MCP server (`https://learn.microsoft.com/api/mcp`), so agents
that support MCP can check current Microsoft Learn documentation. No
secrets are involved.

### 1.5 Optional: a private repository

Only needed for **private** documentation: a second git
repository with restricted access, on any git host (Azure DevOps, GitHub,
GitLab, a file share). The public knowledge base works without it.

---

## 2. Repository setup

### 2.1 Create your copy of the template

This repository is a template: it contains the tooling and an empty wiki,
no synced documentation. Create your own repository from it (**Use this
template** or **Fork** on GitHub, or push a copy to your own git host),
then clone it:

```powershell
git clone <your-repository-url> Kraang
cd Kraang
```

If you plan to add private documentation, keep the private part in the
separate private repository below, never in a public copy.

### 2.2 Create the private repository (optional)

The private repo must sit **next to** the public one — the default
configuration expects `..\kraang-private` relative to the public repo root
(`PrivateRepoRoot` in `kraang.config.psd1`). Create an empty repository
with the layout below on your git host, then clone it:

```powershell
cd ..
git clone <your-private-repository-url> kraang-private
```

If the private repo is absent, the `wiki-private` and `raw-private`
collections are simply skipped — everything else works.

Expected private layout (same internal structure as the public repo):

```
kraang-private/
  kraang.private.config.psd1   Private source areas and record schemas (section 4.1)
  raw/            Private source documents
  wiki/
    assets/       One sheet per service / asset: short description, roles and
                  the operations each role allows (generated from records)
    modules/      Help of the custom PowerShell modules (from platyPS output)
    sops/         Standard Operating Procedures: how to do a specific task
                  on a specific asset
    tsgs/         Troubleshooting Guides: how to diagnose or fix a known
                  issue on a specific asset
```

### 2.3 Review the configuration

`kraang.config.psd1` holds everything environment-specific:

- `RawRoot`, `WikiRoot`, `StateRoot` — local layout (defaults are fine).
- `PrivateRepoRoot` — path to the sibling private repo.
- `Collections` — qmd collection names and paths.
- `Sources` — the routing table: service area → upstream GitHub repo, branch,
  path prefix, and optional `IncludePattern` (regex scoping, used by
  `ms-graph-concepts` to sync Entra-related files only).

Adjust only if your layout differs from the defaults.

Each source may also carry:

- `Type` — `GitHub` (default), `Folder`, `PlatyPS`, or `Structured`
  (section 4.1). Private sources belong in the private configuration.
- `LearnUrl` — Microsoft Learn URL template of a synced file, `{path}`
  being its path inside the area without `.md`; used when publishing the
  wiki (section 7, Publishing). `LearnStripPrefix` removes a leading part
  of `{path}` (`api/` for `ms-graph-reference`). Without a template, the
  published wiki links to the file on GitHub.

---

## 3. First-time initialization

From the public repo root, in either PowerShell 5.1 or 7:

```powershell
./scripts/kraang.ps1 init
```

This registers the qmd collections (`wiki`, `raw`, plus `wiki-private` /
`raw-private` when the private repo exists), sets collection contexts, builds
the index, and embeds the documents. It is idempotent — already-registered
collections are skipped, so it is safe to re-run.

Verify:

```powershell
./scripts/kraang.ps1 status
```

You should see the collections with document counts. On a fresh copy of
the template the collections are empty: sync the sources first (section 4),
or run `init` anyway and `./scripts/kraang.ps1 update` after the first
sync.

---

## 4. Syncing content

A fresh copy of the template has no documentation: the first sync
downloads every configured area from its upstream repository (about 12,000
files for the default areas; set the GitHub token of section 1.3 first).
Later syncs **refresh** the content and download only what changed. Commit
`raw/` and `.kraang/state/` to your repository after a sync, so that
`git diff` on `raw/` shows what changed and a fresh clone of your copy can
be indexed without syncing again.

```powershell
# Preview changes without touching anything
./scripts/Sync-KraangRaw.ps1 entra -DryRun

# Sync one service area
./scripts/Sync-KraangRaw.ps1 entra

# Sync every configured area
./scripts/Sync-KraangRaw.ps1 -All
```

The script is a wrapper over `Sync-KraangSource` (module `Kraang`), which
returns one result object per area (`Area`, `Added`, `Changed`, `Removed`,
`WikiPages`, `Status`, `Error`) and reports a failed area through
`Status = 'failed'` instead of throwing; the script prints the table and
fails when any area failed.

Available service areas (keys of the `Sources` table in
`kraang.config.psd1`):

| Area | Upstream repo | Scope |
|---|---|---|
| `powershell-conceptual` | MicrosoftDocs/PowerShell-Docs | about_* topics, best practices |
| `powershell-reference-5.1` | MicrosoftDocs/PowerShell-Docs | 5.1 cmdlet reference |
| `powershell-reference-7` | MicrosoftDocs/PowerShell-Docs | 7.x cmdlet reference |
| `entra` | MicrosoftDocs/entra-docs | Entra incl. identity-platform / MSAL |
| `windows-server` | MicrosoftDocs/windowsserverdocs | AD DS/CS/FS, Windows Server admin |
| `windows-server-troubleshoot` | MicrosoftDocs/SupportArticles-docs | Troubleshoot tree: event IDs, error codes, resolutions |
| `ms-graph-concepts` | microsoftgraph/microsoft-graph-docs-contrib | Entra-scoped via `IncludePattern` |
| `ms-graph-reference` | microsoftgraph/microsoft-graph-docs-contrib | Entra-scoped v1.0 API reference via `IncludePattern` |

How it works:

- Blob SHAs are compared against per-area state files in `.kraang/state/`
  (committed) — byte-level exact change detection, no false positives.
- `.kraang/state/<area>.lock.json` records the snapshot the area holds:
  repository, branch, path prefix, **upstream commit**, file count, sync
  time, and `Status` (`incomplete` if a sync stopped midway; the next run
  completes it). It is rewritten only when changes are applied (or when it
  is missing), so it does not churn as upstream branches move. To see the
  upstream changes since the last sync:
  `https://github.com/<repo>/compare/<Commit>...<branch>`.
- When adding a source area, record its upstream license in `NOTICE.md`.
- Each area is pinned to the branch's current commit: the file list and
  every download come from that one snapshot, recorded as `Upstream:` in the
  report.
- New/changed files are downloaded into `raw/articles/<service-area>/`;
  upstream deletions are mirrored locally (emptied folders are removed).
- Transient failures (network errors, HTTP 429, 5xx) are retried up to
  4 times with 2/4/8 s backoff.
- A report of all changes is written to `pending-changes.md` (gitignored,
  regenerated on each sync). For each area, a **Wiki pages to review**
  section lists the pages that cite a changed or removed file (removals are
  flagged as broken citations) or that cite or list a folder where files
  changed (summarized as counts). The summary table's `WikiPages` column
  counts them. This list is the work list for the next wiki ingest.
- After syncing new or changed content, re-index and re-embed:

```powershell
./scripts/kraang.ps1 update
```

### 4.1 Private and typed sources

Private documentation is declared in
`kraang.private.config.psd1` at the root of `kraang-private`, never in the
public configuration. The file has the same data-only format as
`kraang.config.psd1` (`Sources`, `Schemas`, optional `RawRoot` and
`StateRoot`); a minimal example closes this section.
Private areas appear in `Sync-KraangRaw.ps1 -All` and by name like public
ones, but write only inside the private repository: raw files under
`raw/<area>/`, state under `.kraang/state/`, generated pages under
`wiki/`, and the report in its own `pending-changes.md`.

Source types (`Type` key, any config):

| Type | Keys | What is synced |
|---|---|---|
| `GitHub` (default) | `Repo`, `Branch`, `PathPrefix` | Files of a GitHub repository subtree (section 4) |
| `Folder` | `Path`, `Filter` (default `*.md`) | Files of a local folder, change detection by SHA-256 |
| `PlatyPS` | `Module` (name or path to `.psd1`/`.psm1`) | Markdown help generated by platyPS from the module's comment-based help (needs `Install-Module platyPS`) |
| `Structured` | `Path`, `Schema` | `.psd1` records validated against a schema; one wiki page generated per record |

`IncludePattern` filters every file-based type. Paths are relative to the
repository that declares the source.

**Structured records** (asset sheets: service description, roles and allowed operations) are PowerShell data
files, one record per file, loaded by the same loader as the config (code
is rejected). The `Schemas` table declares, per schema, `Title` (with
`{Field}` placeholders), `PageFolder`, optional `PageType`,
`ServiceField`, `Order`, and `Fields`: name -> `Type` (`string`,
`string[]`, `int`, `bool`, `date`), `Required`, `Values`, `Pattern`,
`Label`, `Section`. Undeclared fields are errors. When any record is
invalid the area fails and nothing is generated. Generated pages carry
`generated: true` in their frontmatter and a do-not-edit notice; pages of
deleted records are removed, hand-written pages next to them are never
touched.

```powershell
# kraang-private/data/assets/dns.psd1 - an asset sheet (its schema is in the
# example configuration below)
@{
    Name        = 'DNS'
    Service     = 'DNS'
    Owner       = 'Infrastructure team'
    Description = 'Name resolution for the internal domains.'
    Roles       = @(
        'DNS operator: restart the DNS service, read zones and logs'
        'DNS administrator: manage zones and records'
    )
    Updated     = '2026-12-09'
}
```

A minimal `kraang-private/kraang.private.config.psd1` declaring a folder of
standard operating procedures and the asset sheets above:

```powershell
@{
    Sources = @{
        # Markdown procedures written by hand, under kraang-private/docs/sops
        'sops'   = @{ Type = 'Folder'; Path = 'docs/sops' }
        # One generated wiki page per record in kraang-private/data/assets
        'assets' = @{ Type = 'Structured'; Path = 'data/assets'; Schema = 'asset' }
    }
    Schemas = @{
        asset = @{
            Title        = 'Asset {Name}'
            PageFolder   = 'assets'
            PageType     = 'asset'
            ServiceField = 'Service'
            Order        = @('Name', 'Service', 'Owner')
            Fields       = @{
                Name        = @{ Required = $true }
                Service     = @{ Required = $true }
                Owner       = @{ Required = $true }
                Description = @{ Required = $true; Section = $true }
                Roles       = @{ Type = 'string[]'; Required = $true; Label = 'Roles and allowed operations' }
                Updated     = @{ Type = 'date' }
            }
        }
    }
}
```

Validate it offline before the first sync:
`Import-Module ./scripts/Kraang/Kraang.psd1; Test-KraangSource`.

---

## 5. Querying the knowledge base

```powershell
# Hybrid search (BM25 + vector + LLM reranking) - the default command
./scripts/kraang.ps1 query "how does JEA constrain a session"

# Fast keyword search, no LLM
./scripts/kraang.ps1 search "conditional access"

# Show a document by path
./scripts/kraang.ps1 get wiki/entities/microsoft-entra.md

# Restrict to one collection: wiki, raw, wiki-private, raw-private
./scripts/kraang.ps1 query "SNAT port exhaustion" -Collection wiki

# Filter on wiki page frontmatter, cap the result count (default 10)
./scripts/kraang.ps1 search LAPS -Type concept, pattern -Service '*Windows*' -Limit 5

# Index health
./scripts/kraang.ps1 status
```

`query` and `search` return result objects, shown as a Score / Path / Title
table. Each also carries `Line`, `Collection`, `Type`, `Service`, `Status`
(from the page frontmatter), `Uri`, `FullPath`, `Snippet`, `Context`, and
`DocId`. `-Type` (entity, concept, comparison, pattern, source-summary) and
`-Service` (wildcards allowed; `service_area` for source summaries) filter on
that frontmatter; raw source files have no wiki type, so a `-Type` filter
keeps wiki pages only and can return fewer results than `-Limit`.

### PowerShell module

The same commands are available as a module, with objects you can pipe:

```powershell
Import-Module ./scripts/Kraang/Kraang.psd1
Search-Kraang 'JEA role capability' -Collection wiki | Format-List Path, Title, Snippet
Invoke-KraangQuery 'conditional access for admins' -Type concept | Select-Object -First 1 | Get-KraangDocument
Sync-KraangSource -ServiceArea entra -DryRun          # same as Sync-KraangRaw.ps1, returns objects
Get-Command -Module Kraang                            # every command has Get-Help
```

### Following `qmd://` citations

Wiki pages cite their sources with `qmd://` links — qmd's URI scheme for
documents in registered collections. The format is
`qmd://<collection>/<path>`, where the collection is one of `wiki`, `raw`,
`wiki-private`, `raw-private`. A link maps 1:1 to a file on disk relative to
the repo root: `qmd://raw/articles/.../user.md` is the file
`raw/articles/.../user.md` (private-collection links resolve in the
`kraang-private` sibling repo).

These citations are how answers stay auditable: an affirmation on a wiki page
points at the exact official Microsoft wording it came from. To resolve one:

```powershell
# Both forms work for kraang get (and for qmd get directly)
./scripts/kraang.ps1 get "qmd://raw/articles/ms-graph-concepts/permissions-overview.md"
./scripts/kraang.ps1 get "wiki/entities/microsoft-entra.md"

# In the interactive shell
> /get raw/articles/ms-graph-concepts/permissions-overview.md
```

An editor or agent can also open the file directly by stripping the
`qmd://<collection>/` prefix. Note that `qmd://` links are not browser URLs —
they only resolve against a local qmd index (or the repo itself).

### Interactive shell

For a coding-agent-style session (spec: `docs/cli-spec.md`):

```powershell
./scripts/kraang-cli.ps1 [-Collection wiki|raw|wiki-private|raw-private|all]
```

The shell starts with the Kraang banner and a prompt showing the current
collection. Slash commands mirror the one-shot CLI (`/query`, `/search`,
`/get`, `/update`, `/status`, `/init`) plus `/collection` (switch the
session collection, or `all` to search every collection), `/last`, `/help`,
and `/exit`. Free text runs an implicit query. Results are numbered, with
their score, path, line, title, and a few snippet lines; `/get 2` opens result
[2] of the last query or search. Command errors never
terminate the session; Ctrl+C ends it and restores the console encoding.

Start with the `wiki` collection for curated, interlinked pages; fall back to
`raw` when you need the underlying source documents.

---

## 6. Keeping the environment healthy

- **After pulling repo updates:** run `./scripts/kraang.ps1 update` to
  re-index and re-embed if wiki content changed.
- **After syncing raw content:** `./scripts/kraang.ps1 update`.
- **Periodic maintenance:** review the `ms-graph-concepts` and
  `ms-graph-reference` `IncludePattern`s in `kraang.config.psd1` —
  filename-based filtering can silently skip new upstream Entra files.
- **Never edit `raw/` by hand** — it is immutable by design; changes are
  overwritten by the next sync.

---

## 7. Development gates

Any change to PowerShell code or to the wiki must pass the gates on
**Windows PowerShell 5.1 and PowerShell 7** before committing (project
directive, see `AGENTS.md`, section 6):

```powershell
powershell.exe -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
pwsh -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
```

The script runs PSScriptAnalyzer on `scripts/` and `Tests/`, Pester on
`Tests/`, the wiki check, and the sources check (`Test-KraangSource`:
public and private source configuration and structured records, offline),
and fails (exit code 1) if any of them fails. `-SkipAnalyzer`,
`-SkipTests`, `-SkipWiki`, and `-SkipSources` run a subset; for example,
after a wiki-only edit:

```powershell
./scripts/Invoke-KraangCheck.ps1 -SkipAnalyzer -SkipTests
```

Requires `Install-Module Pester, PSScriptAnalyzer -Scope CurrentUser -Force`
(Pester 5.7+). The suite covers the module with mocked qmd
calls (argument construction, search result objects and filters, shell),
the wiki check on sandbox repositories, the sync pipeline on sandbox
repositories with mocked GitHub calls (state file format, partial-failure
recovery, absolute config paths, wiki impact report) and its wrapper
script, the parameter contracts of all entry-point scripts, the module
manifest, layout (one function per file), and `Get-Help` metadata
(synopsis, description, examples, documented parameters on every exported
function), and repository hygiene (ASCII purity of PowerShell files,
syntax parse).

### Wiki check

`Test-KraangWiki` (also run on its own: `Import-Module
./scripts/Kraang/Kraang.psd1; Test-KraangWiki | Format-Table`) reports:

| Rule | Severity | Meaning |
|---|---|---|
| `frontmatter-missing`, `frontmatter-syntax`, `frontmatter-key`, `frontmatter-value` | Error | Content page frontmatter missing, malformed, incomplete, or with a wrong type/status/date/service_area |
| `source-missing` | Error | A frontmatter `sources` entry does not exist |
| `citation-broken`, `citation-collection` | Error | A `qmd://` citation points to a missing file or an unknown collection |
| `wikilink-broken`, `wikilink-ambiguous` | Error | A `[[link]]` matches no page, or several pages (use `[[folder/name]]`) |
| `private-reference` | Error | Citation into a private collection, path into `kraang-private/`, or a private marker match |
| `orphan-page` | Warning | No other page links to this page |

Private markers (internal module names, server names, ...) are read from
`.kraang/public-guard-markers.txt` in the private repository, one regular
expression per line, so the list itself never lands in the public repo.

### Continuous integration

The template does not run any CI by itself. Two ready-to-copy templates in
`examples/ci/` run the gates on Windows PowerShell 5.1 and PowerShell 7 and
publish the Pester results:

| Template | Platform | Enable it |
|---|---|---|
| `examples/ci/github/kraang-ci.yml` | GitHub Actions (`windows-latest`) | Copy it to `.github/workflows/kraang-ci.yml` |
| `examples/ci/azure-devops/azure-pipelines.yml` | Azure DevOps Services (hosted `windows-latest`); Server with a self-hosted pool (instructions in the file) | **Pipelines > New pipeline > Azure Repos Git >** your repository **> Existing Azure Pipelines YAML file** |

Both can also publish the wiki on pushes to `main` (next section): set the
repository variable `KRAANG_PUBLISH_WIKI` to `true` on GitHub, or the
`publishWiki` parameter to `true` on Azure DevOps.

On Azure Repos, pull request validation is a branch policy (**Repos >
Branches > main > Branch policies > Build validation**), not a `pr:`
trigger. On Azure DevOps Server (no hosted agents), the agent needs Windows
PowerShell 5.1, PowerShell 7 (`pwsh` on the PATH of the agent service
account), and Git 2.17+; install Pester 5.7+ and PSScriptAnalyzer on it, or
let the pipeline install them from PSGallery or an internal feed.

If you use the private repository, give it its own pipeline that checks
out both repositories side by side (`kraang` and `kraang-private`), so the
wiki check applies the private-marker list and the sources check validates
the private configuration.

### Publishing the wiki

Source pages keep their `qmd://` citations, which only resolve locally.
`Publish-KraangWiki` (module `Kraang`) writes a browsable copy in which:

- `qmd://raw/...` citations and frontmatter `sources` entries point to
  Microsoft Learn (the source's `LearnUrl` template) or, for folders and
  sources without a template, to the upstream file or folder on GitHub;
- `qmd://wiki/...` citations and `[[wikilinks]]` become relative Markdown
  links, labeled with the alias or the target page title;
- code blocks and inline code are unchanged, a root `.order` file sets the
  navigation for Azure DevOps, and `NOTICE.md` is published as `notice.md`.

Publishing refuses to run when the wiki check reports an error (public/
private guard included) or when a reference has no public URL. **Check the
licenses in `NOTICE.md` before you publish**: the published wiki shares
content derived from the synced documentation.

```powershell
./scripts/Publish-KraangWiki.ps1                 # preview the files that would change
./scripts/Publish-KraangWiki.ps1 -Push           # commit "wiki: publish from <sha>" and push
./scripts/Publish-KraangWiki.ps1 -OutputPath $env:TEMP\kraang-wiki   # build a folder to review
```

The script checks out the `wiki` branch in a temporary git worktree, so
your working tree is never touched. The branch must exist on the remote
first; create it once as an empty orphan branch:

```powershell
git switch --orphan wiki
git commit --allow-empty -m "wiki: initialize"
git push origin wiki
git switch main
```

Where to read it:

- **GitHub:** browse the `wiki` branch; relative links work as-is. For a
  site, point GitHub Pages at the `wiki` branch.
- **Azure DevOps:** **Overview > Wiki > Publish code as wiki >** your
  repository, branch `wiki`, folder `/`.

To publish from CI, the pipeline identity needs write access: on GitHub
the workflow template requests `contents: write` for its publish job; on
Azure DevOps, allow **Contribute** on the repository for the build
identity (`<project> Build Service (<organization>)`, or `Project
Collection Build Service (<organization>)` when the job authorization
scope is the collection), plus **Bypass policies when pushing** if `wiki`
has branch policies.

---

## 8. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `qmd` install "succeeds" but models missing / embed fails | npm blocked install scripts | Reinstall with the `--allow-scripts=...` flag from section 1.2 |
| Sync fails with HTTP 403 / rate limit | No `KRAANG_GITHUB_TOKEN` | Set the token (section 1.3); unauthenticated limit is 60 req/h |
| Script parses garbage or string-termination errors under PS 5.1 | `.ps1`/`.psm1`/`.psd1` saved as UTF-8 **without BOM** containing non-ASCII (e.g. em-dash) | Keep script files pure ASCII, or save as UTF-8 with BOM |
| `Import-PowerShellDataFile` fails to autoload under 5.1 | PS7 paths precede Windows PowerShell paths in `PSModulePath` | Scripts in this repo use the scriptblock-based loader (`Get-KraangConfig`) — do not "fix" it back to `Import-PowerShellDataFile` |
| "Config file ... is not a data-only file (code is not allowed)" | `kraang.config.psd1` contains a command, a subexpression `$(...)`, or a variable other than `$true`/`$false`/`$null` | Keep the config to literals, arrays, hashtables, and operators such as `+` (as in the `IncludePattern` entries) |
| `kraang init` skips private collections | `..\kraang-private` not found | Clone the private repo as a sibling (section 2.2), then re-run `init` |
| `Sync-KraangRaw.ps1` ends with "Sync failed for N area(s)" | Network error, rate limit, or a bad `PathPrefix` in one area; the other areas still synced | Read the `FAILED` line in `pending-changes.md`, fix the cause, re-run the failed area. Completed downloads were saved to the state, so the re-run resumes |
| `kraang.ps1 search '-WhatIf'` fails with "A parameter cannot be found that matches parameter name 'WhatIf'" | PowerShell binds a bare argument starting with `-` as a parameter name | Name the argument: `kraang.ps1 search -Text '-WhatIf'` (or drop the dash: keyword search treats a leading `-` as an exclusion). In the interactive shell no workaround is needed |
| Wiki check reports `wikilink-ambiguous` | Two pages share a file name (e.g. `entities/windows-server.md` and `sources/windows-server.md`) | Qualify the link with its folder: `[[entities/windows-server]]` |
| Gates pass with `Invoke-Pester` but fail in `Invoke-KraangCheck.ps1` on a test | A test relies on non-strict behavior | The script already runs Pester with strict mode off; if a new failure appears only there, check for strict-mode-sensitive code in the test |
| Query results stale after wiki edits | Index not refreshed | `./scripts/kraang.ps1 update` |
| TLS errors on HTTPS calls under PS 5.1 | Old default security protocol | Scripts set TLS 1.2 explicitly; if writing your own, do the same |
| A Structured area fails with "problem(s) in the records, nothing generated" | A record misses a required field, has an undeclared field, a wrong type, or contains code | Fix the records listed in the message (or in `pending-changes.md` of the private repository) and sync again |
| A PlatyPS area fails with "PlatyPS sources need the platyPS module" | platyPS is not installed for the shell running the sync | `Install-Module platyPS -Scope CurrentUser` in that shell |
| `Publish-KraangWiki.ps1` fails with "reference(s) cannot be published" | A citation points to a source without a public URL (e.g. a `Folder` source) or into a private collection | Cite a public source, or add a `LearnUrl` to the source |
| The CI publish step fails with 403, or "TF401027" on Azure DevOps | The pipeline identity cannot push to the repository | Grant write access (section 7, Publishing the wiki) |
| qmd output shows garbage for non-ASCII (e.g. em-dash renders as `ΓÇö`) | PowerShell decodes native output with the console OEM code page | Fixed in both entry points: `[Console]::OutputEncoding` is set to UTF-8. The module's search commands decode qmd output as UTF-8 themselves; `Get-KraangDocument` streams qmd output, so set it yourself when you call it from your own host |

---


---

## 9. Further reading

- `AGENTS.md`: the rules and workflows your AI agent follows.

- `docs/cli-spec.md`: the interactive shell specification.
