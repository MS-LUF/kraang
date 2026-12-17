# Kraang CLI — Interactive Console Mode Specification

Status: **implemented** (2026-12-06) — `scripts/kraang-cli.ps1` +
`Start-KraangShell` in the `Kraang` module (`scripts/Kraang/Public/`). Result
rendering and `/get <n>` added 2026-12-09 (backlog KB-6).
Supersedes the original `krangcli_spec.md` stub.

## 1. Overview

The Kraang CLI gains an interactive console mode that simulates the behavior
of a coding agent CLI (Kimi Code, Claude Code): the user starts a session,
gets a branded banner and a prompt, and issues slash commands or free-text
queries in a read-eval-print loop (REPL) until they exit.

The interactive mode is a thin shell over the `Kraang` module
(`scripts/Kraang/`). It introduces no new search logic.

## 2. Entry point

- New script: `scripts/kraang-cli.ps1` — starts the interactive session.
- The REPL implementation lives in a `Start-KraangShell` function exported
  by the `Kraang` module, so both entry points and future hosts reuse
  the same code.
- `scripts/kraang.ps1` remains the non-interactive, one-shot CLI. Both
  scripts share the same module functions and behavior for each command.

```powershell
./scripts/kraang-cli.ps1          # starts the interactive shell
```

## 3. Session startup

On launch, the shell displays:

1. The ASCII art banner loaded from `scripts/assets/ascii-art_small.txt`
   (path resolved relative to `$PSScriptRoot`, read with
   `Get-Content -Raw`). If the file is missing, the shell starts without a
   banner — a missing banner is never fatal.
2. The notice line:

   > I am Kraang, coming from the OPS Dimension to help you mastering your
   > operations

3. A short hint: `Type /help for commands, /exit to quit. Free text runs a
   query.`
4. The prompt: `kraang [wiki]> ` — the bracketed value is the current
   collection (see section 6).

## 4. REPL loop

- Input is read with `Read-Host` (PSReadLine provides line editing, history
  with the up/down arrows, and tab completion in both Windows PowerShell 5.1
  and PowerShell 7).
- Each input line is dispatched, the result printed, and the loop continues.
- Empty input is ignored.
- The shell exits on `/exit`, `exit`, `quit`, or end-of-input (Ctrl+Z+Enter
  on Windows consoles).

### 4.1 Input parsing

- A line starting with `/` is a slash command: the first token after `/` is
  the command name, the rest of the line is its argument (passed verbatim,
  without requiring quotes).
- A line that is exactly `exit` or `quit` (no slash) also exits the shell.
- **Any other free text runs an implicit `/query`** — the default behavior,
  mirroring how coding agents treat plain prompts.

### 4.2 Error handling

- Every dispatch runs inside `try/catch`. An error prints a one-line error
  message in red and returns to the prompt — it never terminates the session.
- `Ctrl+C` ends the session (revised 2026-12-08). PowerShell implements
  Ctrl+C as a pipeline stop, which `try/catch` cannot resume, so the
  original "interrupt the operation, keep the loop" behavior was never
  achievable without taking over console input
  (`[Console]::TreatControlCAsInput`). Instead, the session body runs in
  `try/finally`: on `/exit`, end of input, a terminating error, or Ctrl+C,
  the goodbye line is printed and the console output encoding is restored.
- If `Read-Host` itself fails (a host that cannot prompt), the shell prints
  the error and ends instead of reprompting forever.
- The module functions throw on failure (`$ErrorActionPreference = 'Stop'`
  semantics); containment is the REPL's responsibility.

## 5. Commands

| Command | Argument | Action | Backing function |
|---|---|---|---|
| `/query <text>` | required | Hybrid search (BM25 + vector + reranking) in the current collection | `Invoke-KraangQuery` |
| `/search <text>` | required | Fast keyword search, no LLM | `Search-Kraang` |
| `/get <path>` or `/get <n>` | required | Print a document by path, or result [n] of the last `/query` or `/search` | `Get-KraangDocument` |
| `/collection <name>` | optional | Show or switch the session collection: `wiki`, `raw`, `wiki-private`, `raw-private`, or `all` (no filter) | session state |
| `/update` | — | Re-index and re-embed | `Update-KraangIndex` |
| `/status` | — | Index health | `Get-KraangIndexStatus` |
| `/init` | — | First-time qmd collection setup | `Initialize-KraangIndex` |
| `/last` | — | Reprint the most recent `/query` or `/search` result | session state |
| `/help` | — | List commands with one-line descriptions | — |
| `/exit` | — | Leave the shell | — |

Missing required arguments produce a usage line (`usage: /get <path|n>`), not
an error dump. `/get <n>` with no such result prints `no result [n]`.

`/query` and `/search` results are rendered as numbered lines (private
helper `Format-KraangSearchResult`): `[n] score  path:line  title`, followed
by up to three snippet lines, indented, without qmd's `@@` diff header.
`/last` reprints them in the same form. No results print `no results`.

## 6. Session state

The shell maintains, for its lifetime only (nothing persisted):

- **Current collection** — defaults to `wiki`. Changed via `/collection`.
  Reflected in the prompt (`kraang [raw]> `). All `/query` and `/search`
  calls pass it as the `-Collection` parameter, except `all`, which searches
  every registered collection (no `-Collection`). Query text is passed to
  qmd after `--`, so text starting with `-` (e.g. `-WhatIf`) is searched,
  not parsed as an option.
- **Last result** — the result objects of the most recent `/query` or
  `/search`, replayable with `/last` and addressable with `/get <n>`.
- **Command history** — provided by PSReadLine (in-memory; persistence
  across sessions is a possible later enhancement, not in scope).

## 7. Tab completion

A PSReadLine custom completer (`Register-ArgumentCompleter` on the native
`Read-Host` is not available; use `Set-PSReadLineKeyHandler` with
`MenuComplete` or a `Set-PSReadLineOption -ArgumentCompleter` where
supported) provides:

- After `/`: completion of command names.
- After `/collection `: completion of the four collection names.
- After `/get `: completion of wiki file paths (relative to the repo root).

If a clean 5.1/7-compatible completion mechanism proves unreliable,
completion degrades gracefully to PSReadLine defaults — it is a convenience,
never a blocker.

## 8. Compatibility and style constraints

Inherited from `AGENTS.md` and verified on both runtimes:

- Compatible with Windows PowerShell 5.1 and PowerShell 7 — no PS7-only
  syntax (`??`, `&&`, ternary), scriptblock-based config loading.
- `scripts/kraang-cli.ps1` and module changes stay **pure ASCII** (or UTF-8
  with BOM). The banner file is already pure ASCII.
- Paths are resolved in the script body relative to `$PSScriptRoot`, never
  in `param()` defaults.
- Comment-based help on `kraang-cli.ps1` follows the existing style of
  `scripts/kraang.ps1`.

## 9. Implementation notes

- `Start-KraangShell` lives in `scripts/Kraang/Public/Start-KraangShell.ps1`,
  exported through `scripts/Kraang/Kraang.psd1`.
- The banner path is `scripts/assets/ascii-art_small.txt` under the
  repository root the module is loaded from.
- The REPL holds `$ErrorActionPreference = 'Continue'` locally and relies on
  per-dispatch `try/catch` around module calls.
- `/help` output is a static here-string — single source, no reflection.

## 10. Validation

Manual validation matrix (no test framework exists yet — see `AGENTS.md`):

- [x] Banner + notice display on startup, in 5.1 and 7
- [x] Free text runs a query against the `wiki` collection
- [x] Each slash command works in 5.1 and 7 (`/query`, `/search`, `/get`,
      `/collection`, `/last`, `/help`, `/exit` tested interactively;
      `/update`, `/status`, `/init` reuse the module functions already
      validated through the one-shot CLI)
- [x] `/collection` switches the prompt and scopes subsequent queries
- [x] A failing command (e.g. `/get missing.md`) shows an error and the
      session continues
- [x] Ctrl+C ends the session cleanly (spec revised 2026-12-08, see 4.2);
      encoding restore on exit and on a terminating error covered by Pester
- [x] `/exit` and end-of-input (Ctrl+Z+Enter) leave the shell cleanly
      (`exit` / `quit` share the same code path)
- [x] Missing banner file: shell starts normally without it

Note on section 7 (tab completion): the custom completer was deferred — the
shell relies on PSReadLine defaults, as the spec's graceful-degradation
clause allows. Revisit if interactive completion becomes a priority.
