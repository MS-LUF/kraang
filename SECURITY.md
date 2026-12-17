# Security policy

## Reporting a vulnerability

Please do not report security issues in public issues. Use GitHub's
private vulnerability reporting instead: **Security > Report a
vulnerability** on this repository. Include the affected version (the
`ModuleVersion` in `scripts/Kraang/Kraang.psd1`), the steps to reproduce,
and the impact.

## Scope

Relevant reports include, for example:

- code execution through a configuration or record file (these are meant
  to be data-only and are checked before evaluation);
- a way for private content to reach the public repository or the
  published wiki despite the public/private guard (`Test-KraangWiki`);
- leaks of the GitHub token (`KRAANG_GITHUB_TOKEN`) used by the sync.

## Keeping your own instance safe

- Keep private documentation in a separate private repository, as
  described in `HOWTO.md`, and never in a public fork.
- Never commit tokens or credentials; pass the GitHub token through the
  `KRAANG_GITHUB_TOKEN` environment variable.
- Run the gates before every push: the wiki check rejects references to
  private content.
