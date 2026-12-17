function ConvertTo-KraangPublishedPage {
    <#
    .SYNOPSIS
        Rewrites one wiki page for publication outside the CLI.

    .DESCRIPTION
        qmd:// links only resolve inside the Kraang CLI. For the published
        wiki (decision #5):
          - qmd://raw/... citations become web URLs (ConvertTo-KraangSourceUrl);
          - qmd://wiki/... citations become relative links to the page;
          - [[target]], [[target|alias]], [[target#heading]] become
            Markdown links, with the alias or the target page title as text;
          - frontmatter sources entries become web URLs.
        Fenced code blocks and inline code spans are left untouched.
        Returns Text (the page, LF line endings), Problems (references that
        cannot be published), Citations and Links (rewrite counts).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Page,
        [Parameter(Mandatory = $true)]$Context,
        [Parameter(Mandatory = $true)]$Index
    )
    $lines = [string[]]$Page.Lines.Clone()
    $state = @{ Problems = New-Object System.Collections.Generic.List[string]; Citations = 0; Links = 0 }

    # --- Frontmatter sources entries ---
    $frontmatter = $Page.Frontmatter
    if ($frontmatter -and $frontmatter.Data.Contains('sources')) {
        $entries = @($frontmatter.Data['sources'])
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $entry = [string]$entries[$i]
            $lineNumber = $frontmatter.LineOf["sources[$i]"]
            if (-not $entry -or -not $lineNumber) { continue }
            $full = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path ($entry.Replace('/', '\')) -BasePath $Context.RepoRoot))
            $url = Resolve-KraangPublishedRawUrl -FullPath $full -IsFolder:($entry.EndsWith('/')) -Index $Index
            if ($url) {
                $lines[$lineNumber - 1] = "  - $url"
                $state.Citations++
            }
            else { $state.Problems.Add("line ${lineNumber}: no public URL for sources entry $entry") }
        }
    }

    # --- Body ---
    $start = 0
    if ($frontmatter) { $start = $frontmatter.BodyStart }
    $inFence = $false
    for ($i = $start; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence -or ($lines[$i] -notmatch 'qmd://|\[\[')) { continue }

        # Odd segments are inline code spans, kept verbatim.
        $segments = [regex]::Split($lines[$i], '(`[^`]*`)')
        for ($s = 0; $s -lt $segments.Count; $s += 2) {
            $segments[$s] = ConvertTo-KraangPublishedText -Text $segments[$s] -Page $Page -Context $Context -Index $Index -State $state -LineNumber ($i + 1)
        }
        $lines[$i] = $segments -join ''
    }

    return [pscustomobject]@{
        Text      = ($lines -join "`n") + "`n"
        Problems  = $state.Problems.ToArray()
        Citations = $state.Citations
        Links     = $state.Links
    }
}
