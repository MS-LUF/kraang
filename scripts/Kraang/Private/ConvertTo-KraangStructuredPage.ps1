function ConvertTo-KraangStructuredPage {
    <#
    .SYNOPSIS
        Renders one validated structured record as a wiki page.

    .DESCRIPTION
        Frontmatter: type (schema PageType, default the schema name),
        service (record field named by ServiceField), status (record Status,
        default active), sources (the record file), updated (record Updated,
        when present), generated: true. Body: the title (Title template with
        {Field} placeholders), a do-not-edit notice, a Field | Value table
        for the scalar fields, then one section per list field and per field
        marked Section = $true. Fields follow the schema Order, then the
        others in ordinal order. Output is identical on Windows PowerShell
        5.1 and PowerShell 7 (LF line endings, no culture-dependent sort).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][hashtable]$Record,
        [Parameter(Mandatory = $true)][hashtable]$Schema,
        [Parameter(Mandatory = $true)][string]$SchemaName,
        [Parameter(Mandatory = $true)][string]$SourcePath
    )
    $fields = $Schema.Fields
    $order = New-Object System.Collections.Generic.List[string]
    if ($Schema.ContainsKey('Order')) { foreach ($name in @($Schema.Order)) { if ($fields.ContainsKey($name)) { $order.Add($name) } } }
    $rest = [string[]]@($fields.Keys | Where-Object { -not $order.Contains($_) })
    [Array]::Sort($rest, [StringComparer]::Ordinal)
    foreach ($name in $rest) { $order.Add($name) }

    $format = {
        param($Value)
        if ($Value -is [bool]) { if ($Value) { return 'yes' } else { return 'no' } }
        return "$Value"
    }
    $yaml = {
        param([string]$Text)
        if ($Text -match '[:#\[\]{}]|^\s|\s$|^[''"]') { return '"' + $Text.Replace('\', '\\').Replace('"', '\"') + '"' }
        return $Text
    }

    $pageType = $SchemaName
    if ($Schema.ContainsKey('PageType') -and $Schema.PageType) { $pageType = $Schema.PageType }
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('---')
    $lines.Add("type: $pageType")
    if ($Schema.ContainsKey('ServiceField') -and $Record.ContainsKey($Schema.ServiceField)) {
        $lines.Add('service: ' + (& $yaml (& $format $Record[$Schema.ServiceField])))
    }
    $status = 'active'
    if ($Record.ContainsKey('Status') -and $Record.Status) { $status = "$($Record.Status)".ToLowerInvariant() }
    $lines.Add("status: $status")
    $lines.Add('sources:')
    $lines.Add("  - $SourcePath")
    if ($Record.ContainsKey('Updated') -and $Record.Updated) { $lines.Add("updated: $($Record.Updated)") }
    $lines.Add('generated: true')
    $lines.Add('---')
    $lines.Add('')

    $title = [regex]::Replace($Schema.Title, '\{(\w+)\}', {
            param($match)
            $key = $match.Groups[1].Value
            if ($Record.ContainsKey($key)) { return (& $format $Record[$key]) }
            return $match.Value
        })
    $lines.Add("# $title")
    $lines.Add('')
    $lines.Add("> Generated from ``$SourcePath`` by Sync-KraangSource. Do not edit this page: edit the source file and sync.")
    $lines.Add('')

    $sections = New-Object System.Collections.Generic.List[string]
    $table = New-Object System.Collections.Generic.List[string]
    foreach ($name in $order) {
        if (-not $Record.ContainsKey($name) -or $null -eq $Record[$name]) { continue }
        $rule = $fields[$name]
        $label = $name
        if ($rule.ContainsKey('Label') -and $rule.Label) { $label = $rule.Label }
        $isList = $rule.ContainsKey('Type') -and $rule.Type -eq 'string[]'
        $isSection = $rule.ContainsKey('Section') -and $rule.Section
        if ($isList -or $isSection) {
            $sections.Add("## $label")
            $sections.Add('')
            if ($isList) { foreach ($item in @($Record[$name])) { $sections.Add("- $item") } }
            else { foreach ($textLine in ("$($Record[$name])" -split "`r?`n")) { $sections.Add($textLine.TrimEnd()) } }
            $sections.Add('')
        }
        else {
            $cell = (& $format $Record[$name]).Replace('|', '\|') -replace "`r?`n", '<br>'
            $table.Add("| $label | $cell |")
        }
    }
    if ($table.Count -gt 0) {
        $lines.Add('| Field | Value |')
        $lines.Add('|---|---|')
        foreach ($row in $table) { $lines.Add($row) }
        $lines.Add('')
    }
    foreach ($line in $sections) { $lines.Add($line) }
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') { $lines.RemoveAt($lines.Count - 1) }
    return ($lines -join "`n") + "`n"
}
