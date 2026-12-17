function Search-Kraang {
    <#
    .SYNOPSIS
        Runs a fast keyword search (BM25, no LLM).

    .DESCRIPTION
        Sends exact terms to the BM25 index of the search engine (qmd). Much
        faster than Invoke-KraangQuery and well suited to event IDs, error
        codes, and cmdlet names, at the cost of no semantic understanding or
        reranking.

        Returns Kraang.SearchResult objects (default view: Score, Path,
        Title) with Line, Collection, Type, Service, Status (from the page
        frontmatter), Uri, FullPath, Snippet, Context, and DocId. Results
        pipe into Get-KraangDocument.

    .PARAMETER Query
        The exact terms to search for.

    .PARAMETER Collection
        Restricts the search to one qmd collection: wiki, raw, wiki-private,
        or raw-private. Searches all collections when omitted.

    .PARAMETER Limit
        Maximum number of results (default 10).

    .PARAMETER Type
        Keeps only wiki pages of these types (frontmatter type): entity,
        concept, comparison, pattern, source-summary.

    .PARAMETER Service
        Keeps only pages whose frontmatter service (or service_area for
        source summaries) matches this value; wildcards allowed, case
        insensitive.

    .OUTPUTS
        [pscustomobject] Kraang.SearchResult.

    .EXAMPLE
        Search-Kraang -Query 'event 12000 web application proxy' -Collection raw

    .EXAMPLE
        Search-Kraang 'LAPS' -Type concept, pattern | Format-List Path, Title, Snippet
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Query,

        [ValidateSet('wiki', 'raw', 'wiki-private', 'raw-private')]
        [string]$Collection,

        [ValidateRange(1, 200)]
        [int]$Limit = 10,

        [ValidateSet('entity', 'concept', 'comparison', 'pattern', 'source-summary')]
        [string[]]$Type,

        [ValidateNotNullOrEmpty()]
        [string]$Service
    )
    Find-KraangSearchResult -Mode 'search' -Text $Query -Collection $Collection -Limit $Limit -Type $Type -Service $Service
}
