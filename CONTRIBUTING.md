# Contributing to Kraang

Thanks for your interest. Kraang is a template: contributions to the
tooling (module, scripts, tests, CI templates, documentation) are welcome.
Contributions of synced documentation or wiki content are not: every user
builds their own knowledge base.

## Before you open a pull request

1. Read [`AGENTS.md`](AGENTS.md): it holds the conventions for humans and
   agents alike (module layout, comment-based help, Windows PowerShell 5.1
   compatibility, encoding rules).
2. Install the test tools:
   `Install-Module Pester, PSScriptAnalyzer -Scope CurrentUser -Force`
   (Pester 5.7 or later).
3. Run the gates on **both** shells; both must be clean:

   ```powershell
   powershell.exe -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
   pwsh -NoProfile -File ./scripts/Invoke-KraangCheck.ps1
   ```

4. Add or update Pester tests for the behavior you change. Tests must not
   touch the network or the real repository: build sandbox repositories in
   `TestDrive:` and mock GitHub and qmd calls.
5. Update the documentation affected by the change (`README.md`,
   `HOWTO.md`, `AGENTS.md`, `docs/`) in the same pull request.

## Guidelines

- Everything is written in English.
- Keep `.ps1`, `.psm1`, and `.psd1` files pure ASCII.
- One function per file in `scripts/Kraang/Public/` or `Private/`; update
  `FunctionsToExport` and `ModuleVersion` in `Kraang.psd1` when the exported
  surface changes.
- Do not copy code from cerebro-local, which has no license.
- Never include credentials, tenant data, or private documentation in an
  issue, a pull request, or a test fixture.

## Reporting bugs

Open an issue with the PowerShell version (`$PSVersionTable`), the command
you ran, and the full error. For security issues, see
[`SECURITY.md`](SECURITY.md) instead.
