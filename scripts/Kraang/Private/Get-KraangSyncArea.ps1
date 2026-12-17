function Get-KraangSyncArea {
    <#
    .SYNOPSIS
        Lists every configured sync area with the roots it writes to.

    .DESCRIPTION
        Public areas come from the Sources table of the public config and
        write under RepoRoot. Private areas (decision #9) come from
        <PrivateRepoRoot>/kraang.private.config.psd1, when that file exists,
        and write only under the private repository: raw files to its
        RawRoot (default raw), state to its StateRoot (default
        .kraang/state), generated pages to its wiki/, and the report to its
        own pending-changes.md. Paths in a config are relative to the
        repository that holds it. Schemas for Structured sources come from
        the Schemas table of the same config. An area name used in both
        configs is an error.

        Returns a hashtable: area name -> @{ Source; Private; OwnerRoot;
        RawRoot; StateRoot; WikiRoot; ReportPath; Schemas; ReferenceConfig }.
        ReferenceConfig is the config Get-KraangWikiReference reads to list
        the wiki pages affected by a change of the area.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][hashtable]$Config
    )
    $areas = @{}
    $full = { param($Path, $Base) [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $Path -BasePath $Base)) }
    $schemasOf = {
        param($Table)
        if ($Table.ContainsKey('Schemas') -and $Table.Schemas) { return $Table.Schemas }
        return @{}
    }

    $publicWiki = & $full $Config.WikiRoot $RepoRoot
    $publicSchemas = & $schemasOf $Config
    if ($Config.ContainsKey('Sources') -and $Config.Sources) {
        foreach ($name in $Config.Sources.Keys) {
            $areas[$name] = @{
                Source          = $Config.Sources[$name]
                Private         = $false
                OwnerRoot       = $RepoRoot
                RawRoot         = & $full $Config.RawRoot $RepoRoot
                StateRoot       = & $full $Config.StateRoot $RepoRoot
                WikiRoot        = $publicWiki
                ReportPath      = Join-Path $RepoRoot 'pending-changes.md'
                Schemas         = $publicSchemas
                ReferenceConfig = $Config
            }
        }
    }

    if (-not ($Config.ContainsKey('PrivateRepoRoot') -and $Config.PrivateRepoRoot)) { return $areas }
    $privateRoot = & $full $Config.PrivateRepoRoot $RepoRoot
    $privateConfigPath = Join-Path $privateRoot 'kraang.private.config.psd1'
    if (-not (Test-Path -LiteralPath $privateConfigPath)) { return $areas }

    $private = Get-KraangConfig -Path $privateConfigPath
    $rawRoot = 'raw'
    if ($private.ContainsKey('RawRoot') -and $private.RawRoot) { $rawRoot = $private.RawRoot }
    $stateRoot = '.kraang/state'
    if ($private.ContainsKey('StateRoot') -and $private.StateRoot) { $stateRoot = $private.StateRoot }
    $privateWiki = Join-Path $privateRoot 'wiki'

    # References for the impact report: the private wiki, with the public
    # collections still resolvable (private pages may cite public ones).
    $collections = @{}
    if ($Config.ContainsKey('Collections') -and $Config.Collections) {
        foreach ($collection in $Config.Collections.Keys) { $collections[$collection] = & $full $Config.Collections[$collection] $RepoRoot }
    }
    $referenceConfig = @{ WikiRoot = $privateWiki; Collections = $collections; PrivateRepoRoot = $privateRoot }

    $privateSchemas = & $schemasOf $private
    if ($private.ContainsKey('Sources') -and $private.Sources) {
        foreach ($name in $private.Sources.Keys) {
            if ($areas.ContainsKey($name)) {
                throw "Service area '$name' is defined in both kraang.config.psd1 and $privateConfigPath; area names must be unique."
            }
            $areas[$name] = @{
                Source          = $private.Sources[$name]
                Private         = $true
                OwnerRoot       = $privateRoot
                RawRoot         = & $full $rawRoot $privateRoot
                StateRoot       = & $full $stateRoot $privateRoot
                WikiRoot        = $privateWiki
                ReportPath      = Join-Path $privateRoot 'pending-changes.md'
                Schemas         = $privateSchemas
                ReferenceConfig = $referenceConfig
            }
        }
    }
    return $areas
}
