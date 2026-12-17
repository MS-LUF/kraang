#Requires -Version 5.1
<#
.SYNOPSIS
    Kraang interactive shell - coding-agent-style console over the knowledge base.

.DESCRIPTION
    Starts the interactive REPL defined in docs/cli-spec.md: banner, prompt,
    slash commands (/query, /search, /get, /collection, /update, /status,
    /init, /last, /help, /exit). Free text runs an implicit /query.

.PARAMETER Collection
    Initial collection for the session: wiki (default), raw, wiki-private,
    raw-private, or all (no collection filter).

.EXAMPLE
    ./scripts/kraang-cli.ps1

.EXAMPLE
    ./scripts/kraang-cli.ps1 -Collection all
#>
[CmdletBinding()]
param(
    [ValidateSet('wiki', 'raw', 'wiki-private', 'raw-private', 'all')]
    [string]$Collection = 'wiki'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Start-KraangShell switches the console to UTF-8 for qmd output and
# restores the previous encoding on every exit path, Ctrl+C included.
Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force
Start-KraangShell -Collection $Collection
