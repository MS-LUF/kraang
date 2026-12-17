function Get-KraangStructuredPage {
    <#
    .SYNOPSIS
        Loads, validates, and renders the records of a Structured source,
        without writing anything.

    .DESCRIPTION
        Reads every .psd1 record under the source Path (relative to
        OwnerRoot), loads each with the data-only loader (Get-KraangConfig:
        code is rejected), validates it against the source's schema
        (Test-KraangRecord), and renders it (ConvertTo-KraangStructuredPage)
        to <PageFolder>/<record name>.md. Configuration errors (missing
        Path or Schema, undefined schema, missing folder) are thrown; record
        problems are returned. Returns DataRoot, Schema, Pages (page path ->
        text, valid records only), and Problems.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][hashtable]$Source,
        [Parameter(Mandatory = $true)][hashtable]$Schemas,
        [Parameter(Mandatory = $true)][string]$OwnerRoot
    )
    foreach ($key in @('Path', 'Schema')) {
        if (-not $Source.ContainsKey($key) -or -not $Source[$key]) { throw "Structured source '$Name' needs a $key." }
    }
    if (-not $Schemas.ContainsKey($Source.Schema)) { throw "Structured source '$Name': schema '$($Source.Schema)' is not defined in Schemas." }
    $schema = $Schemas[$Source.Schema]
    foreach ($key in @('Fields', 'Title', 'PageFolder')) {
        if (-not $schema.ContainsKey($key) -or -not $schema[$key]) { throw "Schema '$($Source.Schema)' needs a $key." }
    }

    $dataRoot = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $Source.Path -BasePath $OwnerRoot))
    if (-not (Test-Path -LiteralPath $dataRoot -PathType Container)) { throw "Structured source '$Name': folder not found: $dataRoot" }

    $ownerPrefix = [System.IO.Path]::GetFullPath($OwnerRoot).TrimEnd('\') + '\'
    $pageFolder = ([string]$schema.PageFolder).Trim('/')
    $pages = @{}
    $problems = New-Object System.Collections.Generic.List[string]
    $files = @(Get-ChildItem -LiteralPath $dataRoot -Recurse -File -Filter '*.psd1' | Sort-Object FullName)
    foreach ($file in $files) {
        $sourcePath = $file.FullName
        if ($sourcePath.StartsWith($ownerPrefix, [StringComparison]::OrdinalIgnoreCase)) { $sourcePath = $sourcePath.Substring($ownerPrefix.Length) }
        $sourcePath = $sourcePath.Replace('\', '/')
        $pagePath = "$pageFolder/$($file.BaseName).md"
        if ($pages.ContainsKey($pagePath)) { $problems.Add("${sourcePath}: another record already generates $pagePath"); continue }
        try { $record = Get-KraangConfig -Path $file.FullName }
        catch { $problems.Add("${sourcePath}: $($_.Exception.Message)"); continue }
        $recordProblems = @(Test-KraangRecord -Record $record -Schema $schema)
        if ($recordProblems.Count -gt 0) {
            foreach ($problem in $recordProblems) { $problems.Add("${sourcePath}: $problem") }
            continue
        }
        $pages[$pagePath] = ConvertTo-KraangStructuredPage -Record $record -Schema $schema -SchemaName $Source.Schema -SourcePath $sourcePath
    }
    return [pscustomobject]@{
        DataRoot = $dataRoot
        Schema   = $schema
        Pages    = $pages
        Problems = $problems.ToArray()
    }
}
