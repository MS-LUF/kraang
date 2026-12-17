function ConvertTo-JsonStringContent {
    <#
    .SYNOPSIS
        Escapes a string for use inside a JSON string literal (backslash,
        double quote, and control characters).
    #>
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value)
    $escaped = $Value.Replace('\', '\\').Replace('"', '\"')
    return [regex]::Replace($escaped, '[\x00-\x1f]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
}
