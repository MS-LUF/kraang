#Requires -Version 5.1
<#
.SYNOPSIS
    Kraang command-line interface - queries the knowledge base through qmd.

.DESCRIPTION
    One-shot CLI over the Kraang module. For an interactive session, use
    kraang-cli.ps1 instead.

    query and search return result objects (Score, Path, Title, ...): pipe
    them to Format-List for the snippets, or to Get-KraangDocument after
    importing the module.

.PARAMETER Command
    query   Hybrid search (default).        kraang query "SNAT port exhaustion"
    search  Fast keyword search (no LLM).   kraang search "ExpressRoute Global Reach"
    get     Show a document by path.        kraang get wiki/entities/entra.md
    update  Re-index and re-embed.          kraang update
    status  Index health.                   kraang status
    init    First-time collection setup.    kraang init

.PARAMETER Text
    Query text or document path, depending on the command.

.PARAMETER Collection
    Restrict query/search to one collection: wiki, raw, wiki-private, raw-private.
    Ignored, with a warning, by the other commands.

.PARAMETER Limit
    For query and search: maximum number of results (default 10).

.PARAMETER Type
    For query and search: keep wiki pages of these types only (entity,
    concept, comparison, pattern, source-summary).

.PARAMETER Service
    For query and search: keep pages whose frontmatter service matches
    (wildcards allowed).

.PARAMETER SkipEmbed
    For update and init: refresh the index without the (slow) embedding pass.

.EXAMPLE
    ./scripts/kraang.ps1 query "how does JEA constrain a session" -Collection wiki

.EXAMPLE
    ./scripts/kraang.ps1 search LAPS -Type concept -Service '*Windows*'

.EXAMPLE
    ./scripts/kraang.ps1 update -SkipEmbed
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('query', 'search', 'get', 'update', 'status', 'init')]
    [string]$Command = 'query',

    [Parameter(Position = 1)]
    [string]$Text,

    [ValidateSet('wiki', 'raw', 'wiki-private', 'raw-private')]
    [string]$Collection,

    [ValidateRange(1, 200)]
    [int]$Limit,

    [ValidateSet('entity', 'concept', 'comparison', 'pattern', 'source-summary')]
    [string[]]$Type,

    [string]$Service,

    [switch]$SkipEmbed
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$searchOptions = @('Collection', 'Limit', 'Type', 'Service')
foreach ($name in $searchOptions) {
    if ($PSBoundParameters.ContainsKey($name) -and $Command -notin @('query', 'search')) {
        Write-Warning "-$name applies to query and search only; ignored for '$Command'."
    }
}
if ($SkipEmbed -and $Command -notin @('update', 'init')) {
    Write-Warning "-SkipEmbed applies to update and init only; ignored for '$Command'."
}

# qmd emits UTF-8; without this, non-ASCII characters (e.g. em-dash) are
# decoded with the console OEM code page and display as garbage. The
# previous encoding is restored on exit so the caller's console is unchanged.
$previousOutputEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try {
    Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force

    $scope = @{}
    foreach ($name in $searchOptions) {
        if ($PSBoundParameters.ContainsKey($name)) { $scope[$name] = $PSBoundParameters[$name] }
    }

    switch ($Command) {
        'query' {
            if (-not $Text) { throw 'query requires text: kraang query "your question"' }
            Invoke-KraangQuery -Query $Text @scope
        }
        'search' {
            if (-not $Text) { throw 'search requires text: kraang search "exact terms"' }
            Search-Kraang -Query $Text @scope
        }
        'get' {
            if (-not $Text) { throw 'get requires a path: kraang get wiki/entities/page.md' }
            Get-KraangDocument -Path $Text
        }
        'update' { Update-KraangIndex -SkipEmbed:$SkipEmbed }
        'status' { Get-KraangIndexStatus }
        'init'   { Initialize-KraangIndex -SkipEmbed:$SkipEmbed }
    }
}
finally {
    [Console]::OutputEncoding = $previousOutputEncoding
}
