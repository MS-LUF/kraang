function Invoke-KraangQuery {
    <#
    .SYNOPSIS
        Runs a hybrid search (query expansion + BM25 + vector + LLM reranking).

    .DESCRIPTION
        Sends a natural-language question to the search engine (qmd), which
        expands it into several sub-queries, searches with BM25 and vectors,
        and reranks the results with a local LLM. Slower than Search-Kraang
        but returns the most relevant passages for conceptual questions.

        Returns Kraang.SearchResult objects (default view: Score, Path,
        Title) with Line, Collection, Type, Service, Status (from the page
        frontmatter), Uri, FullPath, Snippet, Context, and DocId. Results
        pipe into Get-KraangDocument.

    .PARAMETER Query
        The natural-language question or search text.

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
        Invoke-KraangQuery -Query 'how does JEA constrain a session' -Collection wiki

    .EXAMPLE
        Invoke-KraangQuery 'conditional access for admins' -Type concept -Service '*Entra*' | Select-Object -First 1 | Get-KraangDocument

        Finds the best Entra concept page and displays it.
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
    Find-KraangSearchResult -Mode 'query' -Text $Query -Collection $Collection -Limit $Limit -Type $Type -Service $Service
}
