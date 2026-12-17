function Write-SyncState {
    <#
    .SYNOPSIS
        Writes the sync state as deterministic JSON: keys sorted by
        case-insensitive ordinal comparison (culture-independent; keys are
        unique case-insensitively since the state is a hashtable), two-space
        indentation, CRLF line endings, UTF-8 without BOM. The output is
        byte-identical on Windows PowerShell 5.1 and PowerShell 7;
        ConvertTo-Json, Sort-Object (NLS vs ICU collation), and Set-Content
        -Encoding UTF8 all behave differently between the two, which made
        state files churn in git depending on the shell that ran the sync.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][hashtable]$State
    )
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    $keys = [string[]]@($State.Keys)
    [Array]::Sort($keys, [StringComparer]::OrdinalIgnoreCase)
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append("{`r`n")
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $line = '  "{0}": "{1}"' -f (ConvertTo-JsonStringContent -Value $keys[$i]),
            (ConvertTo-JsonStringContent -Value ([string]$State[$keys[$i]]))
        if ($i -lt $keys.Count - 1) { $line += ',' }
        [void]$builder.Append($line).Append("`r`n")
    }
    [void]$builder.Append("}`r`n")
    [System.IO.File]::WriteAllText($Path, $builder.ToString(), (New-Object System.Text.UTF8Encoding $false))
}
