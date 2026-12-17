function Test-KraangWiki {
    <#
    .SYNOPSIS
        Validates the wiki: frontmatter, citations, wiki links, and the
        public/private boundary.

    .DESCRIPTION
        Checks every Markdown page under the configured WikiRoot and returns
        one finding object per problem (nothing when the wiki is clean).

        Errors:
          frontmatter-missing     content page without frontmatter
          frontmatter-syntax      unsupported or unclosed YAML
          frontmatter-key         required key missing for the page type
          frontmatter-value       unknown type or status, type not matching
                                  the folder, date not yyyy-MM-dd, unknown
                                  service_area
          source-missing          frontmatter sources entry not found
          citation-broken         qmd:// citation to a missing file
          citation-collection     qmd:// citation to an unknown collection
          wikilink-broken         [[link]] to no page
          wikilink-ambiguous      [[link]] matching several pages: qualify it
                                  with its folder, e.g. [[sources/name]]
          private-reference       citation into wiki-private/raw-private, a
                                  path into the kraang-private repo, or a
                                  match of a custom private marker
        Warnings:
          orphan-page             content page no other page links to

        Custom private markers (internal module names, server names...) are
        read from MarkerPath, one case-insensitive regular expression per
        line, # for comments. By default the file is
        .kraang/public-guard-markers.txt in the private repository, so the
        marker list itself never lands in this public repository.

    .PARAMETER RepoRoot
        Repository root. Defaults to the repository the module is loaded from.

    .PARAMETER Config
        Configuration hashtable (as returned by Get-KraangConfig). Defaults
        to kraang.config.psd1 under RepoRoot.

    .PARAMETER MarkerPath
        File of custom private markers. Defaults to
        <PrivateRepoRoot>/.kraang/public-guard-markers.txt when it exists.

    .OUTPUTS
        [pscustomobject] Severity (Error | Warning), Rule, Page, Line,
        Message.

    .EXAMPLE
        Test-KraangWiki | Format-Table -AutoSize

        Lists all findings.

    .EXAMPLE
        if (@(Test-KraangWiki | Where-Object Severity -eq 'Error').Count) { throw 'Wiki check failed.' }

        Fails a build on wiki errors.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$RepoRoot,
        [hashtable]$Config,
        [string]$MarkerPath
    )
    $context = Get-KraangWikiContext -RepoRoot $RepoRoot -Config $Config
    if (-not $context.WikiRoot -or -not (Test-Path -LiteralPath $context.WikiRoot)) {
        New-KraangWikiFinding -Severity Error -Rule 'wiki-missing' -Page '.' -Line $null -Message "Wiki root not found: $($context.WikiRoot)"
        return
    }
    $pages = @(Get-KraangWikiPageSet -WikiRoot $context.WikiRoot)
    $areas = @()
    if ($context.Config.ContainsKey('Sources') -and $context.Config.Sources) { $areas = @($context.Config.Sources.Keys) }

    # Page lookup: by full id (folder/name) and by bare name.
    $byId = @{}
    $byName = @{}
    foreach ($page in $pages) {
        $byId[$page.Id] = $page
        if (-not $byName.ContainsKey($page.Name)) { $byName[$page.Name] = New-Object System.Collections.Generic.List[object] }
        $byName[$page.Name].Add($page)
    }

    # Custom private markers.
    if (-not $MarkerPath -and $context.PrivateRoot) {
        $MarkerPath = Join-Path $context.PrivateRoot '.kraang\public-guard-markers.txt'
    }
    $markers = @()
    if ($MarkerPath -and (Test-Path -LiteralPath $MarkerPath)) {
        foreach ($candidate in [System.IO.File]::ReadAllLines($MarkerPath)) {
            $candidate = $candidate.Trim()
            if (-not $candidate -or $candidate.StartsWith('#')) { continue }
            try {
                [void][regex]::new($candidate)
                $markers += $candidate
            }
            catch {
                New-KraangWikiFinding -Severity Error -Rule 'marker-invalid' -Page $MarkerPath -Line $null -Message "Invalid marker regular expression '$candidate'."
            }
        }
    }

    $linkedPages = @{}
    foreach ($page in $pages) {
        $isSystem = ($page.Folder -eq '') -and ($script:WikiSystemPages -contains $page.RelativePath)
        $frontmatter = $page.Frontmatter

        # --- Frontmatter ---
        if (-not $isSystem) {
            if (-not $frontmatter) {
                New-KraangWikiFinding -Severity Error -Rule 'frontmatter-missing' -Page $page.RelativePath -Line 1 -Message 'Content page has no frontmatter.'
            }
            else {
                foreach ($problem in $frontmatter.Errors) {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-syntax' -Page $page.RelativePath -Line $null -Message $problem
                }
                $data = $frontmatter.Data
                $type = [string]$data['type']
                if (-not $script:WikiRequiredKeys.ContainsKey($type)) {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-value' -Page $page.RelativePath -Line $frontmatter.LineOf['type'] `
                        -Message ("Unknown type '{0}'. Expected one of: {1}." -f $type, (($script:WikiRequiredKeys.Keys | Sort-Object) -join ', '))
                }
                else {
                    foreach ($key in $script:WikiRequiredKeys[$type]) {
                        if (-not $data.Contains($key) -or -not @($data[$key] | Where-Object { $_ }).Count) {
                            New-KraangWikiFinding -Severity Error -Rule 'frontmatter-key' -Page $page.RelativePath -Line $null -Message "Required key '$key' is missing or empty for type '$type'."
                        }
                    }
                }
                $topFolder = ($page.Folder -split '/')[0]
                if ($script:WikiFolderTypes.ContainsKey($topFolder) -and $type -and $script:WikiFolderTypes[$topFolder] -ne $type) {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-value' -Page $page.RelativePath -Line $frontmatter.LineOf['type'] `
                        -Message "Type '$type' does not match folder '$topFolder/' (expected '$($script:WikiFolderTypes[$topFolder])')."
                }
                if ($data.Contains('status') -and $script:WikiStatuses -notcontains [string]$data['status']) {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-value' -Page $page.RelativePath -Line $frontmatter.LineOf['status'] `
                        -Message ("Unknown status '{0}'. Expected one of: {1}." -f $data['status'], ($script:WikiStatuses -join ', '))
                }
                if ($data.Contains('updated') -and [string]$data['updated'] -notmatch '^\d{4}-\d{2}-\d{2}$') {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-value' -Page $page.RelativePath -Line $frontmatter.LineOf['updated'] `
                        -Message "Date '$($data['updated'])' is not in yyyy-MM-dd format."
                }
                if ($type -eq 'source-summary' -and $data.Contains('service_area') -and $areas -notcontains [string]$data['service_area']) {
                    New-KraangWikiFinding -Severity Error -Rule 'frontmatter-value' -Page $page.RelativePath -Line $frontmatter.LineOf['service_area'] `
                        -Message "service_area '$($data['service_area'])' is not a source area in kraang.config.psd1."
                }
            }
        }

        # --- References ---
        foreach ($reference in @(Get-KraangPageReference -Page $page -Context $context)) {
            switch ($reference.Kind) {
                'source' {
                    if (-not (Test-Path -LiteralPath $reference.ResolvedPath)) {
                        New-KraangWikiFinding -Severity Error -Rule 'source-missing' -Page $page.RelativePath -Line $reference.Line -Message "Sources entry not found: $($reference.Target)"
                    }
                }
                'citation' {
                    if ($reference.IsPrivate) {
                        New-KraangWikiFinding -Severity Error -Rule 'private-reference' -Page $page.RelativePath -Line $reference.Line `
                            -Message "Citation into a private collection: $($reference.Target). Public pages must never reference private content."
                    }
                    elseif ($null -eq $reference.ResolvedPath) {
                        New-KraangWikiFinding -Severity Error -Rule 'citation-collection' -Page $page.RelativePath -Line $reference.Line -Message "Unknown qmd collection in citation: $($reference.Target)"
                    }
                    elseif (-not (Test-Path -LiteralPath $reference.ResolvedPath)) {
                        New-KraangWikiFinding -Severity Error -Rule 'citation-broken' -Page $page.RelativePath -Line $reference.Line -Message "Cited file not found: $($reference.Target)"
                    }
                }
                'wikilink' {
                    $target = $reference.Target.Trim('/')
                    if ($target.EndsWith('.md')) { $target = $target.Substring(0, $target.Length - 3) }
                    if ($target.Contains('/')) {
                        if ($byId.ContainsKey($target)) { $linkedPages[$target] = $true }
                        else {
                            New-KraangWikiFinding -Severity Error -Rule 'wikilink-broken' -Page $page.RelativePath -Line $reference.Line -Message "No page matches [[$($reference.Target)]]."
                        }
                    }
                    elseif (-not $byName.ContainsKey($target)) {
                        New-KraangWikiFinding -Severity Error -Rule 'wikilink-broken' -Page $page.RelativePath -Line $reference.Line -Message "No page matches [[$($reference.Target)]]."
                    }
                    elseif ($byName[$target].Count -gt 1) {
                        $candidates = ($byName[$target] | ForEach-Object { $_.Id }) -join ', '
                        New-KraangWikiFinding -Severity Error -Rule 'wikilink-ambiguous' -Page $page.RelativePath -Line $reference.Line `
                            -Message "[[$($reference.Target)]] matches several pages ($candidates): qualify it with its folder."
                    }
                    else {
                        $linkedPages[$byName[$target][0].Id] = $true
                    }
                }
            }
        }

        # --- Private markers in the raw text (code included) ---
        for ($i = 0; $i -lt $page.Lines.Count; $i++) {
            $line = $page.Lines[$i]
            if ($line -match 'kraang-private[\\/]') {
                New-KraangWikiFinding -Severity Error -Rule 'private-reference' -Page $page.RelativePath -Line ($i + 1) -Message 'Path into the kraang-private repository.'
            }
            foreach ($marker in $markers) {
                if ($line -match "(?i)$marker") {
                    New-KraangWikiFinding -Severity Error -Rule 'private-reference' -Page $page.RelativePath -Line ($i + 1) -Message "Matches private marker '$marker'."
                }
            }
        }
    }

    # --- Orphans ---
    foreach ($page in $pages) {
        $isSystem = ($page.Folder -eq '') -and ($script:WikiSystemPages -contains $page.RelativePath)
        if (-not $isSystem -and -not $linkedPages.ContainsKey($page.Id)) {
            New-KraangWikiFinding -Severity Warning -Rule 'orphan-page' -Page $page.RelativePath -Line $null -Message 'No other page links to this page.'
        }
    }
}
