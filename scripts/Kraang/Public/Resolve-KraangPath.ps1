function Resolve-KraangPath {
    <#
    .SYNOPSIS
        Resolves a path from kraang.config.psd1 against a base directory.

    .DESCRIPTION
        Returns absolute paths unchanged and roots relative paths at
        BasePath. Join-Path alone is not enough: on Windows PowerShell 5.1 it
        concatenates an absolute child path (C:\repo\D:\other) instead of
        returning it.

    .PARAMETER Path
        The configured path, relative or absolute.

    .PARAMETER BasePath
        The directory relative paths are resolved against (the repo root).

    .OUTPUTS
        [string] The resolved path.

    .EXAMPLE
        Resolve-KraangPath -Path (Get-KraangConfig).RawRoot -BasePath 'C:\src\kraang'

        Returns C:\src\kraang\raw/articles for the default configuration.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$BasePath
    )
    if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
    return Join-Path $BasePath $Path
}
