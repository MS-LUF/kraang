function Publish-KraangWiki {
    <#
    .SYNOPSIS
        Builds the publishable copy of the wiki for an Azure DevOps code wiki.

    .DESCRIPTION
        Wiki pages cite their sources with qmd:// links, which only resolve
        inside the Kraang CLI. This command writes a copy of the wiki to
        OutputPath where (decision #5):

          - qmd://raw/... citations and frontmatter sources entries point
            to Microsoft Learn (sources with a LearnUrl template in
            kraang.config.psd1) or to the upstream file on GitHub (folders,
            sources without a template);
          - qmd://wiki/... citations and [[wikilinks]] are relative Markdown
            links, labeled with the alias or the target page title;
          - code blocks and inline code are unchanged;
          - a root .order file lists the index, the page folders, then the
            tracker and the log;
          - NOTICE.md (license attribution of the sources, backlog KB-8) is
            published as notice.md, last in the navigation.

        The source pages keep their qmd:// form; only the copy changes.
        Nothing is written when the wiki check (Test-KraangWiki) reports an
        error - which includes the public/private guard - or when a
        reference cannot be published. OutputPath is emptied first (a .git
        entry is kept) and must lie outside the repository.

    .PARAMETER OutputPath
        Folder that receives the published wiki, typically a worktree of the
        publish branch (see scripts/Publish-KraangWiki.ps1).

    .PARAMETER RepoRoot
        Repository root. Defaults to the repository the module is loaded from.

    .PARAMETER ConfigPath
        Configuration file. Defaults to kraang.config.psd1 under RepoRoot.

    .OUTPUTS
        [pscustomobject] OutputPath, Pages, Files, Citations, Links.

    .EXAMPLE
        Publish-KraangWiki -OutputPath "$env:TEMP\kraang-wiki"

        Builds the published wiki in a temporary folder for review.

    .EXAMPLE
        Publish-KraangWiki -OutputPath "$env:TEMP\kraang-wiki" -WhatIf

        Runs every check without writing anything.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$OutputPath,

        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot = $script:KraangRepoRoot,

        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath
    )
    $RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    if (-not $ConfigPath) { $ConfigPath = Join-Path $RepoRoot 'kraang.config.psd1' }
    $config = Get-KraangConfig -Path $ConfigPath

    $OutputPath = [System.IO.Path]::GetFullPath($OutputPath).TrimEnd('\')
    $repoPrefix = $RepoRoot.TrimEnd('\') + '\'
    if ($OutputPath.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        $repoPrefix.StartsWith($OutputPath + '\', [StringComparison]::OrdinalIgnoreCase) -or
        $OutputPath -eq $RepoRoot.TrimEnd('\')) {
        throw "OutputPath must lie outside the repository: $OutputPath"
    }

    $errors = @(Test-KraangWiki -RepoRoot $RepoRoot -Config $config | Where-Object { $_.Severity -eq 'Error' })
    if ($errors.Count -gt 0) {
        $first = ($errors | Select-Object -First 10 | ForEach-Object { "$($_.Page):$($_.Line) $($_.Rule) $($_.Message)" }) -join [Environment]::NewLine
        throw "The wiki check reports $($errors.Count) error(s); fix them before publishing:$([Environment]::NewLine)$first"
    }

    $context = Get-KraangWikiContext -RepoRoot $RepoRoot -Config $config
    $pages = @(Get-KraangWikiPageSet -WikiRoot $context.WikiRoot)
    $sources = @{}
    if ($config.ContainsKey('Sources') -and $config.Sources) { $sources = $config.Sources }
    $index = [pscustomobject]@{
        ById           = @{}
        ByName         = @{}
        ByRelativePath = @{}
        Titles         = @{}
        Sources        = $sources
        RawRoot        = [System.IO.Path]::GetFullPath((Resolve-KraangPath -Path $config.RawRoot -BasePath $RepoRoot))
    }
    foreach ($page in $pages) {
        $index.ById[$page.Id] = $page
        $index.ByRelativePath[$page.RelativePath] = $page
        if (-not $index.ByName.ContainsKey($page.Name)) { $index.ByName[$page.Name] = New-Object System.Collections.Generic.List[object] }
        $index.ByName[$page.Name].Add($page)
        $title = $page.Name
        $start = 0
        if ($page.Frontmatter) { $start = $page.Frontmatter.BodyStart }
        for ($i = $start; $i -lt $page.Lines.Count; $i++) {
            if ($page.Lines[$i] -match '^#\s+(.+?)\s*$') { $title = $Matches[1]; break }
        }
        $index.Titles[$page.Id] = $title
    }

    $published = @()
    $problems = New-Object System.Collections.Generic.List[string]
    foreach ($page in $pages) {
        $result = ConvertTo-KraangPublishedPage -Page $page -Context $context -Index $index
        foreach ($problem in $result.Problems) { $problems.Add("$($page.RelativePath) $problem") }
        $published += [pscustomobject]@{ RelativePath = $page.RelativePath; Text = $result.Text; Citations = $result.Citations; Links = $result.Links }
    }
    if ($problems.Count -gt 0) {
        throw ("{0} reference(s) cannot be published:{1}{2}" -f $problems.Count, [Environment]::NewLine,
            (($problems | Select-Object -First 20) -join [Environment]::NewLine))
    }

    $summary = [pscustomobject]@{
        OutputPath = $OutputPath
        Pages      = $published.Count
        Files      = 0
        Citations  = ($published | Measure-Object -Property Citations -Sum).Sum
        Links      = ($published | Measure-Object -Property Links -Sum).Sum
    }
    if (-not $PSCmdlet.ShouldProcess($OutputPath, 'Replace the content with the published wiki')) { return $summary }

    if (-not (Test-Path -LiteralPath $OutputPath)) { New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null }
    Get-ChildItem -LiteralPath $OutputPath -Force | Where-Object { $_.Name -ne '.git' } |
        Remove-Item -Recurse -Force

    $utf8 = New-Object System.Text.UTF8Encoding $false
    foreach ($page in $published) {
        $target = Join-Path $OutputPath ($page.RelativePath.Replace('/', '\'))
        $directory = Split-Path $target -Parent
        if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        [System.IO.File]::WriteAllText($target, $page.Text, $utf8)
    }
    # Images and other attachments are copied as they are.
    $wikiPrefix = $context.WikiRoot.TrimEnd('\') + '\'
    foreach ($file in @(Get-ChildItem -LiteralPath $context.WikiRoot -Recurse -File | Where-Object { $_.Extension -ne '.md' -and $_.Name -ne '.gitkeep' })) {
        $target = Join-Path $OutputPath $file.FullName.Substring($wikiPrefix.Length)
        $directory = Split-Path $target -Parent
        if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        $summary.Files++
    }

    # License attribution travels with the published content (KB-8).
    $notice = Join-Path $RepoRoot 'NOTICE.md'
    if ((Test-Path -LiteralPath $notice) -and -not (Test-Path -LiteralPath (Join-Path $OutputPath 'notice.md'))) {
        $noticeText = [System.IO.File]::ReadAllText($notice).Replace("`r`n", "`n")
        [System.IO.File]::WriteAllText((Join-Path $OutputPath 'notice.md'), $noticeText, $utf8)
        $summary.Files++
    }

    # Navigation order of the code wiki root: index first, folders, then
    # the operational pages.
    $order = New-Object System.Collections.Generic.List[string]
    foreach ($name in @('index', 'entities', 'concepts', 'patterns', 'comparisons', 'sources', 'ingest-tracker', 'log', 'notice')) {
        if ((Test-Path -LiteralPath (Join-Path $OutputPath "$name.md")) -or (Test-Path -LiteralPath (Join-Path $OutputPath $name))) { $order.Add($name) }
    }
    [System.IO.File]::WriteAllText((Join-Path $OutputPath '.order'), (($order -join "`n") + "`n"), $utf8)
    $summary.Files += $published.Count + 1
    return $summary
}
