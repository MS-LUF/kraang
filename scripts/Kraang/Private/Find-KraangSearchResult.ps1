function Find-KraangSearchResult {
    <#
    .SYNOPSIS
        Shared body of Invoke-KraangQuery and Search-Kraang: runs the
        backend, builds Kraang.SearchResult objects, and applies the
        frontmatter filters.

    .DESCRIPTION
        Each hit is mapped to its local file through the collection roots
        (the same resolution as wiki citations) and enriched with the page
        type, service, and status from its frontmatter. Filters are applied
        on these values, so when -Type or -Service is given the backend is
        asked for more candidates (5x Limit, at least 50) and the first
        Limit matches are returned.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][ValidateSet('query', 'search')][string]$Mode,
        [Parameter(Mandatory = $true)][string]$Text,
        [string]$Collection,
        [int]$Limit = 10,
        [string[]]$Type,
        [string]$Service
    )
    $filtered = ($Type -and $Type.Count -gt 0) -or $Service
    $candidates = $Limit
    if ($filtered) { $candidates = [Math]::Max($Limit * 5, 50) }

    $context = Get-KraangWikiContext
    $utf8 = New-Object System.Text.UTF8Encoding $false
    $returned = 0
    foreach ($hit in @(Invoke-KraangSearchBackend -Mode $Mode -Text $Text -Collection $Collection -Limit $candidates)) {
        $collectionName = $null
        $path = $hit.Uri
        $fullPath = $null
        if ($hit.Uri -match '^qmd://([^/]+)/(.*)$') {
            $collectionName = $Matches[1]
            $relative = $Matches[2]
            # Collection-relative form, accepted by Get-KraangDocument.
            $path = "$collectionName/$relative"
            if ($context.Collections.ContainsKey($collectionName)) {
                $fullPath = [System.IO.Path]::GetFullPath((Join-Path $context.Collections[$collectionName].Root ($relative.Replace('/', '\'))))
            }
        }

        $data = @{}
        if ($fullPath -and (Test-Path -LiteralPath $fullPath)) {
            $frontmatter = ConvertFrom-KraangFrontmatter -Lines ([System.IO.File]::ReadAllLines($fullPath, $utf8))
            if ($frontmatter) { $data = $frontmatter.Data }
        }
        $pageType = $null
        $pageService = $null
        $pageStatus = $null
        if ($data.Contains('type')) { $pageType = [string]$data['type'] }
        if ($data.Contains('service')) { $pageService = [string]$data['service'] }
        elseif ($data.Contains('service_area')) { $pageService = [string]$data['service_area'] }
        if ($data.Contains('status')) { $pageStatus = [string]$data['status'] }

        if ($Type -and $Type.Count -gt 0 -and $Type -notcontains $pageType) { continue }
        if ($Service -and -not ($pageService -and $pageService -like $Service)) { continue }

        [pscustomobject]@{
            PSTypeName = $script:SearchResultTypeName
            Score      = $hit.Score
            Path       = $path
            Title      = $hit.Title
            Line       = $hit.Line
            Collection = $collectionName
            Type       = $pageType
            Service    = $pageService
            Status     = $pageStatus
            Uri        = $hit.Uri
            FullPath   = $fullPath
            Snippet    = $hit.Snippet
            Context    = $hit.Context
            DocId      = $hit.DocId
        }
        $returned++
        if ($returned -ge $Limit) { break }
    }
}
