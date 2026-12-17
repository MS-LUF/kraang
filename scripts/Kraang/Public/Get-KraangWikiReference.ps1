function Get-KraangWikiReference {
    <#
    .SYNOPSIS
        Lists every reference made by the wiki: qmd:// citations,
        frontmatter sources entries, and [[wikilinks]].

    .DESCRIPTION
        Reads all Markdown pages under the configured WikiRoot and returns
        one object per reference, with the page and line it appears on. For
        citations and sources entries, ResolvedPath is the full file-system
        path the reference points to (through the qmd collection roots for
        citations, from the repository root for sources entries). IsFolder
        marks references to a folder (trailing slash); IsPrivate marks
        citations into a private collection (wiki-private, raw-private).

        Used by Test-KraangWiki and by Sync-KraangSource to list the wiki
        pages affected by upstream changes. Returns nothing when the wiki
        root does not exist.

    .PARAMETER RepoRoot
        Repository root. Defaults to the repository the module is loaded from.

    .PARAMETER Config
        Configuration hashtable (as returned by Get-KraangConfig). Defaults
        to kraang.config.psd1 under RepoRoot.

    .OUTPUTS
        [pscustomobject] Page, Line, Kind (citation | source | wikilink),
        Target, Collection, ResolvedPath, IsFolder, IsPrivate.

    .EXAMPLE
        Get-KraangWikiReference | Where-Object Kind -eq 'citation' | Group-Object Page

        Counts citations per wiki page.

    .EXAMPLE
        Get-KraangWikiReference | Where-Object { $_.ResolvedPath -like '*\jea\*' } | Select-Object Page, Line, Target

        Finds the pages citing JEA source files.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$RepoRoot,
        [hashtable]$Config
    )
    $context = Get-KraangWikiContext -RepoRoot $RepoRoot -Config $Config
    if (-not $context.WikiRoot) { return }
    foreach ($page in @(Get-KraangWikiPageSet -WikiRoot $context.WikiRoot)) {
        Get-KraangPageReference -Page $page -Context $context
    }
}
