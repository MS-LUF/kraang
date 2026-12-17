function Invoke-KraangPlatyPS {
    <#
    .SYNOPSIS
        Generates Markdown help for a module with platyPS; returns the
        module name.

    .DESCRIPTION
        Imports the module (a name, or a path relative to OwnerRoot or
        absolute), then runs New-MarkdownHelp (platyPS 0.14.x) with a module
        page into OutputFolder, as UTF-8 without BOM. Requires the platyPS
        module (Install-Module platyPS). Isolated in this function so the
        sync can be tested without platyPS.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$Module,
        [Parameter(Mandatory = $true)][string]$OutputFolder,
        [Parameter(Mandatory = $true)][string]$OwnerRoot
    )
    if (-not (Get-Module -ListAvailable -Name platyPS)) {
        throw 'PlatyPS sources need the platyPS module: Install-Module platyPS -Scope CurrentUser'
    }
    Import-Module platyPS -ErrorAction Stop

    $target = $Module
    if ($Module -match '[\\/]|\.ps[dm]1$') {
        $target = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $Module -BasePath $OwnerRoot))
    }
    # -Global: imported from inside this module, the target would otherwise
    # be a nested module that New-MarkdownHelp cannot see.
    $imported = @(Import-Module $target -Global -Force -PassThru -ErrorAction Stop)[0]

    New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
    New-MarkdownHelp -Module $imported.Name -OutputFolder $OutputFolder -WithModulePage -Force `
        -Encoding (New-Object System.Text.UTF8Encoding $false) -ErrorAction Stop | Out-Null
    return $imported.Name
}
