function Get-KraangConfig {
    <#
    .SYNOPSIS
        Loads a Kraang configuration file (kraang.config.psd1) as a hashtable.

    .DESCRIPTION
        Reads the configuration file, by default kraang.config.psd1 at the
        repository root. Uses a scriptblock-based loader instead of
        Import-PowerShellDataFile, whose module can be shadowed by
        PowerShell 7 entries in PSModulePath on Windows PowerShell 5.1
        machines.

        Before evaluating the file, the loader checks it against the
        restricted language (data only: literals, arrays, hashtables,
        operators; no commands, no variables other than $true, $false and
        $null), the same guarantee Import-PowerShellDataFile gives. A config
        file containing code is rejected instead of executed.

        Throws when the file is missing, contains code, or does not evaluate
        to a hashtable.

    .PARAMETER Path
        Path to the configuration file. Defaults to kraang.config.psd1 at the
        repository root.

    .OUTPUTS
        [hashtable] The configuration data.

    .EXAMPLE
        (Get-KraangConfig).Sources.Keys

        Lists the configured service areas.

    .EXAMPLE
        Get-KraangConfig -Path .\test.config.psd1
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )
    if (-not $Path) { $Path = Join-Path $script:KraangRepoRoot 'kraang.config.psd1' }
    if (-not (Test-Path -LiteralPath $Path)) { throw "Config file not found: $Path" }

    $scriptBlock = [scriptblock]::Create((Get-Content -LiteralPath $Path -Raw))
    try {
        $scriptBlock.CheckRestrictedLanguage([string[]]@(), [string[]]@(), $false)
    }
    catch {
        throw "Config file $Path is not a data-only file (code is not allowed): $($_.Exception.Message)"
    }
    $data = & $scriptBlock
    if ($data -isnot [hashtable]) { throw "Config file $Path did not return a hashtable." }
    return $data
}
