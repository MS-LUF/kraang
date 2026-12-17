function ConvertFrom-KraangFrontmatter {
    <#
    .SYNOPSIS
        Parses the YAML frontmatter subset used by wiki pages.

    .DESCRIPTION
        Supports `key: value` scalars and `key:` followed by `  - item`
        lists, which is all the wiki schema uses. Returns $null when the page
        has no frontmatter; otherwise an object with Data (ordered
        dictionary: string or string[] values), LineOf (key or key[index]
        -> 1-based line), BodyStart (0-based index of the first body line),
        and Errors (syntax problems).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines)

    if ($Lines.Count -eq 0 -or $Lines[0].TrimEnd() -ne '---') { return $null }

    $data = [ordered]@{}
    $lineOf = @{}
    $errors = New-Object System.Collections.Generic.List[string]
    $listKey = $null

    for ($i = 1; $i -lt $Lines.Count; $i++) {
        $line = $Lines[$i].TrimEnd()
        if ($line -eq '---') {
            foreach ($key in @($data.Keys)) {
                if ($data[$key] -is [System.Collections.Generic.List[string]]) { $data[$key] = [string[]]$data[$key].ToArray() }
            }
            return [pscustomobject]@{ Data = $data; LineOf = $lineOf; BodyStart = $i + 1; Errors = $errors.ToArray() }
        }
        if ($line.Trim() -eq '' -or $line.TrimStart().StartsWith('#')) { continue }

        if ($line -match '^\s+-\s*(.*)$') {
            if ($null -eq $listKey) {
                $errors.Add("line $($i + 1): list item without a list key")
                continue
            }
            $index = $data[$listKey].Count
            $data[$listKey].Add(($Matches[1].Trim().Trim('"').Trim("'")))
            $lineOf["$listKey[$index]"] = $i + 1
            continue
        }
        if ($line -match '^([A-Za-z_][\w-]*):\s*(.*)$') {
            $key = $Matches[1]
            $value = $Matches[2].Trim()
            $lineOf[$key] = $i + 1
            if ($value -eq '') {
                $data[$key] = New-Object System.Collections.Generic.List[string]
                $listKey = $key
            }
            else {
                $data[$key] = $value.Trim('"').Trim("'")
                $listKey = $null
            }
            continue
        }
        $errors.Add("line $($i + 1): unsupported YAML syntax")
    }
    return [pscustomobject]@{ Data = $data; LineOf = $lineOf; BodyStart = $Lines.Count; Errors = @('frontmatter is not closed by ---') }
}
