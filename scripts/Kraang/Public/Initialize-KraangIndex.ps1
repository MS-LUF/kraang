function Initialize-KraangIndex {
    <#
    .SYNOPSIS
        Registers qmd collections for both repos and builds the index.

    .DESCRIPTION
        One-time setup on a new machine, safe to re-run: collections that are
        already registered are skipped. Registers the public collections from
        kraang.config.psd1, plus wiki-private / raw-private when the sibling
        private repository (decision #2) exists, then runs update + embed.

    .PARAMETER SkipEmbed
        Skips the embedding pass. The first embed downloads ~2.3 GB of local
        models and can take ~30 minutes; use this switch to defer it.

    .EXAMPLE
        Initialize-KraangIndex
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'Colored console progress output is intentional for this interactive setup command.')]
    param(
        [switch]$SkipEmbed
    )
    $config = Get-KraangConfig
    $repoRoot = $script:KraangRepoRoot
    $existing = Get-QmdCollectionListText

    foreach ($name in $config.Collections.Keys) {
        $path = Resolve-KraangPath -Path $config.Collections[$name] -BasePath $repoRoot
        if (-not (Test-Path $path)) { continue }
        if ($existing -match [regex]::Escape("$name (")) {
            Write-Host "Collection '$name' already registered - skipped."
            continue
        }
        Write-Host "Registering collection '$name' -> $path"
        Invoke-Qmd -Arguments @('collection', 'add', $path, '--name', $name)
    }

    # qmd context add is an upsert (re-adding replaces the text), so contexts
    # are (re)applied on every run.
    $contexts = [ordered]@{
        'wiki' = 'LLM-generated wiki: entities, concepts, comparisons, patterns, sources'
        'raw'  = 'Immutable public source documents from Microsoft Learn and other sources'
    }

    $privateRoot = Resolve-KraangPath -Path $config.PrivateRepoRoot -BasePath $repoRoot
    if (Test-Path $privateRoot) {
        $privateCollections = [ordered]@{
            'wiki-private' = @{ Folder = 'wiki'; Context = 'Private wiki: asset sheets (service description, roles and allowed operations), custom module help, standard operating procedures, troubleshooting guides' }
            'raw-private'  = @{ Folder = 'raw'; Context = 'Immutable private source documents: internal procedures and module documentation' }
        }
        foreach ($name in $privateCollections.Keys) {
            $path = Join-Path $privateRoot $privateCollections[$name].Folder
            if (-not (Test-Path $path)) { continue }
            $contexts[$name] = $privateCollections[$name].Context
            if ($existing -match [regex]::Escape("$name (")) {
                Write-Host "Collection '$name' already registered - skipped."
                continue
            }
            Write-Host "Registering collection '$name' -> $path"
            Invoke-Qmd -Arguments @('collection', 'add', $path, '--name', $name)
        }
    }
    else {
        Write-Host "Private repository not found at $privateRoot - private collections skipped." -ForegroundColor Yellow
    }

    foreach ($name in $contexts.Keys) {
        Invoke-Qmd -Arguments @('context', 'add', "qmd://$name/", $contexts[$name])
    }

    Invoke-Qmd -Arguments @('update')
    if (-not $SkipEmbed) {
        Write-Host 'Embedding - first run downloads ~2.3 GB of models and can take ~30 minutes.' -ForegroundColor Yellow
        Invoke-Qmd -Arguments @('embed')
    }
}
