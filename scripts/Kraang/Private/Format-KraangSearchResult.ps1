function Format-KraangSearchResult {
    <#
    .SYNOPSIS
        Renders search results as numbered text lines for the shell.

    .DESCRIPTION
        One header line per result - number, score, path:line, title - then
        up to SnippetLines lines of its snippet, indented. The diff-style
        header qmd puts in snippets (@@ -35,4 @@ ...) is dropped. The
        numbers are the ones /get <n> accepts.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Result,
        [ValidateRange(0, 20)][int]$SnippetLines = 3
    )
    if ($Result.Count -eq 0) { return 'no results' }
    for ($i = 0; $i -lt $Result.Count; $i++) {
        $item = $Result[$i]
        $location = $item.Path
        if ($item.Line) { $location = "$($item.Path):$($item.Line)" }
        '[{0}] {1:0.00}  {2}  {3}' -f ($i + 1), $item.Score, $location, $item.Title
        $snippet = @(([string]$item.Snippet -split "`r?`n") | Where-Object { $_.Trim() -and $_ -notmatch '^@@ ' })
        foreach ($line in ($snippet | Select-Object -First $SnippetLines)) { "      $($line.Trim())" }
    }
}
