function Test-KraangSource {
    <#
    .SYNOPSIS
        Checks the configured sources, public and private, without network
        access and without writing anything.

    .DESCRIPTION
        Validates the source configuration offline, so it can run as a CI
        gate on any agent (backlog KB-4, decision #2):

          - both configurations load (data only), no area name is defined
            twice, and no area name ends in .lock (lock file names);
          - each source has a known Type and the keys its type needs
            (GitHub: Repo, Branch, PathPrefix; Folder: Path; PlatyPS:
            Module; Structured: Path, Schema);
          - Folder paths exist; PlatyPS module paths exist (a module given
            by name is not resolved);
          - IncludePattern is a valid regular expression;
          - every Structured record loads, contains no code, and matches
            its schema (the records are rendered but nothing is written).

        The private configuration is read from
        <PrivateRepoRoot>/kraang.private.config.psd1 when it exists.
        Returns one finding per problem: Area, Private, Severity (Error),
        Message. No output means every source is valid.

    .PARAMETER RepoRoot
        Repository root. Defaults to the repository the module is loaded from.

    .PARAMETER ConfigPath
        Configuration file. Defaults to kraang.config.psd1 under RepoRoot.

    .OUTPUTS
        [pscustomobject] Area, Private, Severity, Message.

    .EXAMPLE
        Test-KraangSource

        Lists the problems of every configured source.

    .EXAMPLE
        Test-KraangSource | Where-Object Private

        Lists the problems of the private sources only.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot = $script:KraangRepoRoot,

        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath
    )
    $RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    if (-not $ConfigPath) { $ConfigPath = Join-Path $RepoRoot 'kraang.config.psd1' }
    $finding = {
        param($Area, $Private, $Message)
        [pscustomobject]@{ Area = $Area; Private = $Private; Severity = 'Error'; Message = $Message }
    }

    try {
        $config = Get-KraangConfig -Path $ConfigPath
        $table = Get-KraangSyncArea -RepoRoot $RepoRoot -Config $config
    }
    catch {
        & $finding '(configuration)' $null $_.Exception.Message
        return
    }

    $names = [string[]]@($table.Keys)
    [Array]::Sort($names, [StringComparer]::Ordinal)
    $required = @{
        GitHub     = @('Repo', 'Branch', 'PathPrefix')
        Folder     = @('Path')
        PlatyPS    = @('Module')
        Structured = @('Path', 'Schema')
    }
    foreach ($name in $names) {
        $entry = $table[$name]
        $source = $entry.Source
        if ($name -match '\.lock$') {
            # <area>.lock.json is the lock file of the area named <area>.
            & $finding $name $entry.Private "area names must not end in '.lock'"
        }
        if ($source -isnot [hashtable]) { & $finding $name $entry.Private 'the source entry must be a hashtable'; continue }
        $type = 'GitHub'
        if ($source.ContainsKey('Type') -and $source.Type) { $type = [string]$source.Type }
        if (-not $required.ContainsKey($type)) {
            & $finding $name $entry.Private "unknown Type '$type'. Expected GitHub, Folder, PlatyPS, or Structured."
            continue
        }
        $missing = @($required[$type] | Where-Object { -not $source.ContainsKey($_) -or -not $source[$_] })
        if ($missing.Count -gt 0) {
            & $finding $name $entry.Private "$type source needs $($missing -join ', ')"
            continue
        }
        if ($source.ContainsKey('IncludePattern') -and $source.IncludePattern) {
            try { [void][regex]::new([string]$source.IncludePattern) }
            catch { & $finding $name $entry.Private "invalid IncludePattern: $($_.Exception.InnerException.Message)" }
        }

        switch ($type) {
            'Folder' {
                $path = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $source.Path -BasePath $entry.OwnerRoot))
                if (-not (Test-Path -LiteralPath $path -PathType Container)) { & $finding $name $entry.Private "folder not found: $path" }
            }
            'PlatyPS' {
                if ($source.Module -match '[\\/]|\.ps[dm]1$') {
                    $path = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $source.Module -BasePath $entry.OwnerRoot))
                    if (-not (Test-Path -LiteralPath $path)) { & $finding $name $entry.Private "module not found: $path" }
                }
            }
            'Structured' {
                try {
                    $generated = Get-KraangStructuredPage -Name $name -Source $source -Schemas $entry.Schemas -OwnerRoot $entry.OwnerRoot
                    foreach ($problem in $generated.Problems) { & $finding $name $entry.Private $problem }
                }
                catch { & $finding $name $entry.Private $_.Exception.Message }
            }
        }
    }
}
