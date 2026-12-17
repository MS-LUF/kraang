function Invoke-KraangSearchBackend {
    <#
    .SYNOPSIS
        Runs a search on the search engine and returns engine-neutral hits.

    .DESCRIPTION
        The seam between the Kraang search commands and the engine. Returns
        one object per hit with Uri (qmd://<collection>/<path>), Score,
        Line, Title, Context, Snippet, and DocId. Invoke-KraangQuery and
        Search-Kraang build their results (local path, frontmatter, filters)
        from these hits only, so another engine - the MiniSearch fallback of
        decision #1 - plugs in here without changing them.

        The only engine implemented is qmd: `--format json`, options before
        `--` and the text after it (a text starting with '-' would otherwise
        be parsed as an option).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][ValidateSet('query', 'search')][string]$Mode,
        [Parameter(Mandatory = $true)][string]$Text,
        [string]$Collection,
        [Parameter(Mandatory = $true)][ValidateRange(1, 1000)][int]$Limit
    )
    $arguments = @($Mode, '--format', 'json', '-n', [string]$Limit)
    if ($Collection) { $arguments += @('-c', $Collection) }
    $arguments += @('--', $Text)

    # qmd writes UTF-8; decode its output as UTF-8 (titles and snippets
    # carry non-ASCII characters such as the em-dash).
    $previousEncoding = $null
    try { $previousEncoding = [Console]::OutputEncoding; [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 }
    catch { $previousEncoding = $null }
    try {
        $output = @(Invoke-Qmd -Arguments $arguments)
    }
    finally {
        if ($previousEncoding) { [Console]::OutputEncoding = $previousEncoding }
    }

    $json = (($output | ForEach-Object { "$_" }) -join "`n").Trim()
    if (-not $json.StartsWith('[')) {
        throw "Unexpected qmd output (JSON array expected): $($json.Substring(0, [Math]::Min(200, $json.Length)))"
    }
    foreach ($hit in (ConvertFrom-Json -InputObject $json)) {
        [pscustomobject]@{
            Uri     = [string]$hit.file
            Score   = [double]$hit.score
            Line    = [int]$hit.line
            Title   = [string]$hit.title
            Context = [string]$hit.context
            Snippet = [string]$hit.snippet
            DocId   = [string]$hit.docid
        }
    }
}
