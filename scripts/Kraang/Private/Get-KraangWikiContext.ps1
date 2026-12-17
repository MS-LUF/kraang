function Get-KraangWikiContext {
    <#
    .SYNOPSIS
        Resolves the repository root, config, wiki root, and qmd collection
        roots shared by the wiki functions.
    #>
    [CmdletBinding()]
    param(
        [string]$RepoRoot,
        [hashtable]$Config
    )
    if (-not $RepoRoot) { $RepoRoot = $script:KraangRepoRoot }
    $RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    if (-not $Config) { $Config = Get-KraangConfig -Path (Join-Path $RepoRoot 'kraang.config.psd1') }

    $collections = @{}
    if ($Config.ContainsKey('Collections') -and $Config.Collections) {
        foreach ($name in $Config.Collections.Keys) {
            $root = Resolve-KraangPath -Path $Config.Collections[$name] -BasePath $RepoRoot
            $collections[$name] = @{ Root = [System.IO.Path]::GetFullPath($root); Private = $false }
        }
    }
    $privateRoot = $null
    if ($Config.ContainsKey('PrivateRepoRoot') -and $Config.PrivateRepoRoot) {
        $privateRoot = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $Config.PrivateRepoRoot -BasePath $RepoRoot))
        $collections['wiki-private'] = @{ Root = (Join-Path $privateRoot 'wiki'); Private = $true }
        $collections['raw-private'] = @{ Root = (Join-Path $privateRoot 'raw'); Private = $true }
    }

    $wikiRoot = $null
    if ($Config.ContainsKey('WikiRoot') -and $Config.WikiRoot) {
        $wikiRoot = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $Config.WikiRoot -BasePath $RepoRoot))
    }
    return [pscustomobject]@{
        RepoRoot    = $RepoRoot
        Config      = $Config
        WikiRoot    = $wikiRoot
        PrivateRoot = $privateRoot
        Collections = $collections
    }
}
