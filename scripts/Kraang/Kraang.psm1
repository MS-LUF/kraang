#Requires -Version 5.1
<#
    Kraang - PowerShell module for the Kraang knowledge base: source sync,
    qmd search wrapper, wiki validation, and the interactive shell.

    One function per file: Public/ holds the exported commands (listed in
    Kraang.psd1), Private/ the internal helpers. This file sets the module
    defaults and shared constants, then dot-sources both folders.

    Compatible with Windows PowerShell 5.1 and PowerShell 7.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Repository root: the module lives in <repo>/scripts/Kraang.
$script:KraangRepoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

# Cached result of Resolve-QmdInvocation (see there).
$script:QmdInvocation = $null

# Search result type name, used by the default table view (Kraang.Format.ps1xml).
$script:SearchResultTypeName = 'Kraang.SearchResult'

# Wiki system files: no frontmatter, not reported as orphans.
$script:WikiSystemPages = @('index.md', 'log.md', 'ingest-tracker.md')

# Expected page type per wiki folder.
$script:WikiFolderTypes = @{
    'entities'    = 'entity'
    'concepts'    = 'concept'
    'comparisons' = 'comparison'
    'patterns'    = 'pattern'
    'sources'     = 'source-summary'
}

# Required frontmatter keys per page type.
$script:WikiRequiredKeys = @{
    'entity'         = @('type', 'service', 'status', 'sources', 'updated')
    'concept'        = @('type', 'service', 'status', 'sources', 'updated')
    'comparison'     = @('type', 'service', 'status', 'sources', 'updated')
    'pattern'        = @('type', 'service', 'status', 'sources', 'updated')
    'source-summary' = @('type', 'service_area', 'upstream_repo', 'upstream_path', 'synced_files', 'status', 'updated')
}

$script:WikiStatuses = @('active', 'draft', 'stale', 'deprecated')

foreach ($folder in @('Private', 'Public')) {
    foreach ($file in @(Get-ChildItem -Path (Join-Path $PSScriptRoot $folder) -Filter '*.ps1' -File)) {
        . $file.FullName
    }
}

Export-ModuleMember -Function @(
    Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -File |
        ForEach-Object { $_.BaseName }
)
