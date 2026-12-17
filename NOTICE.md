# Notices and attribution

Kraang's own code and documentation are Copyright (c) 2026 Lucas CUEFF and
licensed under the [Artistic License 2.0](https://opensource.org/license/artistic-2-0)
(`LICENSE`). That license does not apply to the third-party material below,
which keeps its own license.

## Documentation you sync

This repository is a template: it ships **no** third-party documentation.
When you run the sync, files from the upstream repositories configured in
`kraang.config.psd1` are copied **unmodified** under `raw/articles/<area>/`,
and the upstream commit each area holds is recorded in
`.kraang/state/<area>.lock.json`. The wiki pages your agent writes under
`wiki/` are **summaries and adaptations** of that material: each page lists
the source files it is based on (`sources` frontmatter and citations), and
the published wiki links each citation to the original article on
Microsoft Learn or GitHub.

**You are responsible for complying with the license of every source you
sync**, in particular before you share or publish the synced files or the
wiki built from them. Check each upstream `LICENSE` file and README when
you add a source area, and record it in this file.

Licenses of the default source areas, as checked on 2026-12-09
(Copyright (c) Microsoft Corporation and contributors):

| Service areas | Upstream repository | Documentation license | Code samples |
|---|---|---|---|
| `powershell-conceptual`, `powershell-reference-5.1`, `powershell-reference-7` | [MicrosoftDocs/PowerShell-Docs](https://github.com/MicrosoftDocs/PowerShell-Docs) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) (`LICENSE.md`) | MIT (`LICENSE-CODE.md`) |
| `entra` | [MicrosoftDocs/entra-docs](https://github.com/MicrosoftDocs/entra-docs) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) (README, Legal Notices); the `LICENSE` file itself contains the MIT license text | MIT (`LICENSE-CODE`) |
| `windows-server` | [MicrosoftDocs/windowsserverdocs](https://github.com/MicrosoftDocs/windowsserverdocs) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) (`LICENSE`) | MIT (`LICENSE-CODE`) |
| `windows-server-troubleshoot` | [MicrosoftDocs/SupportArticles-docs](https://github.com/MicrosoftDocs/SupportArticles-docs) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) (`LICENSE`) | MIT (`LICENSE-CODE`) |
| `ms-graph-concepts`, `ms-graph-reference` | [microsoftgraph/microsoft-graph-docs-contrib](https://github.com/microsoftgraph/microsoft-graph-docs-contrib) | **Unclear**: `LICENSE` is CC BY 4.0, but `LICENSE.md` grants [CC BY-NC-ND 3.0 US](https://creativecommons.org/licenses/by-nc-nd/3.0/us/legalcode) (NonCommercial, NoDerivatives); the README states neither. Do not publish the Graph files or the wiki pages derived from them until this is resolved | MIT (`LICENSE-CODE`) |

The Creative Commons licenses are provided "as is", without warranties;
see the license texts linked above. Microsoft, Windows, Microsoft Entra,
Microsoft Graph, PowerShell, and other Microsoft products and services
referenced here may be trademarks of Microsoft; these licenses grant no
right to use Microsoft names, logos, or trademarks. Kraang is not
affiliated with or endorsed by Microsoft.

## cerebro-local

Kraang re-implements the approach of
[cerebro-local](https://github.com/mbender-ms/cerebro-local) (a Karpathy-style
LLM wiki: raw sources, LLM-maintained wiki, qmd search) for Windows and
PowerShell. cerebro-local publishes no license, so none of its code or
content may be copied: Kraang's scripts, schema, and documentation are its
own.

## Kraang artwork

The Kraang logo (`scripts/assets/kraang.png`) and the CLI banner
(`scripts/assets/ascii-art_small.txt`) are original artwork drawn from
geometric primitives by a script written for Kraang, with no third-party
images. They are part of Kraang and licensed under the Artistic License 2.0.
