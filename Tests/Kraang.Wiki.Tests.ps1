#Requires -Version 5.1
# Pester 5 tests for the wiki functions of the Kraang module
# (Get-KraangWikiReference, Test-KraangWiki - backlog KB-1).
# Each test builds a small sandbox repository under TestDrive.
# Run with: Invoke-Pester ./Tests

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\scripts\Kraang\Kraang.psd1') -Force

    function Write-TestFile {
        param(
            [Parameter(Mandatory = $true)][string]$Path,
            [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content
        )
        $dir = Split-Path $Path -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding $false))
    }

    function Initialize-TestRepository {
        # A clean repository: config, raw files, and four wiki pages that
        # pass every check.
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $repo = Join-Path $root 'repo'
        Write-TestFile -Path (Join-Path $repo 'kraang.config.psd1') -Content @'
@{
    RawRoot         = 'raw/articles'
    WikiRoot        = 'wiki'
    StateRoot       = '.kraang/state'
    PrivateRepoRoot = '..\private-repo'
    Collections     = @{ wiki = 'wiki'; raw = 'raw' }
    Sources         = @{ area = @{ Repo = 'owner/repo'; Branch = 'main'; PathPrefix = 'docs/' } }
}
'@
        Write-TestFile -Path (Join-Path $repo 'raw\articles\area\a.md') -Content '# A'
        Write-TestFile -Path (Join-Path $repo 'raw\articles\area\sub\b.md') -Content '# B'
        Write-TestFile -Path (Join-Path $repo 'wiki\index.md') -Content @'
# Index

- [[entities/thing]]
- [[idea]]
- [[sources/area]]
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\entities\thing.md') -Content @'
---
type: entity
service: Thing
status: active
sources:
  - raw/articles/area/
updated: 2026-12-09
---

# Thing

See [A](qmd://raw/articles/area/a.md) and [[idea]].
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\concepts\idea.md') -Content @'
---
type: concept
service: Thing
status: active
sources:
  - raw/articles/area/sub/b.md
updated: 2026-12-09
---

# Idea

| Link | Note |
|---|---|
| [[entities/thing\|the thing]] | alias inside a table |

Back to [[thing#Thing]]. Inline code is ignored: `qmd://raw/missing.md` and `[[nope]]`.

```text
[[also-ignored]] qmd://raw/ignored.md
```
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\sources\area.md') -Content @'
---
type: source-summary
service_area: area
upstream_repo: owner/repo
upstream_path: docs/
synced_files: 2
status: active
updated: 2026-12-09
---

# Source Summary - area
'@
        return $repo
    }

    function Get-TestFinding {
        param([Parameter(Mandatory = $true)][string]$Repo, [string]$MarkerPath)
        $parameters = @{ RepoRoot = $Repo }
        if ($MarkerPath) { $parameters['MarkerPath'] = $MarkerPath }
        return @(Test-KraangWiki @parameters)
    }
}

Describe 'Test-KraangWiki' {
    BeforeEach {
        $script:repo = Initialize-TestRepository
        $script:idea = Join-Path $script:repo 'wiki\concepts\idea.md'
        $script:thing = Join-Path $script:repo 'wiki\entities\thing.md'
    }

    It 'reports nothing on a clean wiki (aliases, headings, code ignored)' {
        Get-TestFinding -Repo $script:repo | Should -BeNullOrEmpty
    }

    It 'reports <Rule> when <Case>' -ForEach @(
        @{ Case = 'a content page has no frontmatter'; Rule = 'frontmatter-missing'
           Page = 'idea'; Find = '(?s)^---.*?---\r?\n'; Replace = '' }
        @{ Case = 'a required key is missing'; Rule = 'frontmatter-key'
           Page = 'idea'; Find = 'service: Thing\r?\n'; Replace = '' }
        @{ Case = 'the type does not match the folder'; Rule = 'frontmatter-value'
           Page = 'thing'; Find = 'type: entity'; Replace = 'type: concept' }
        @{ Case = 'the type is unknown'; Rule = 'frontmatter-value'
           Page = 'thing'; Find = 'type: entity'; Replace = 'type: widget' }
        @{ Case = 'the status is unknown'; Rule = 'frontmatter-value'
           Page = 'thing'; Find = 'status: active'; Replace = 'status: done' }
        @{ Case = 'the date is not yyyy-MM-dd'; Rule = 'frontmatter-value'
           Page = 'thing'; Find = 'updated: 2026-12-09'; Replace = 'updated: 09/12/2026' }
        @{ Case = 'the frontmatter is not closed'; Rule = 'frontmatter-syntax'
           Page = 'thing'; Find = '(?m)^---\r?\n\r?\n# Thing'; Replace = "`n# Thing" }
        @{ Case = 'a sources entry does not exist'; Rule = 'source-missing'
           Page = 'idea'; Find = 'sub/b.md'; Replace = 'sub/gone.md' }
        @{ Case = 'a cited file does not exist'; Rule = 'citation-broken'
           Page = 'thing'; Find = 'area/a.md'; Replace = 'area/gone.md' }
        @{ Case = 'a citation uses an unknown collection'; Rule = 'citation-collection'
           Page = 'thing'; Find = 'qmd://raw/'; Replace = 'qmd://nope/' }
        @{ Case = 'a wiki link matches no page'; Rule = 'wikilink-broken'
           Page = 'thing'; Find = '\[\[idea\]\]'; Replace = '[[no-such-page]]' }
        @{ Case = 'a folder-qualified wiki link matches no page'; Rule = 'wikilink-broken'
           Page = 'thing'; Find = '\[\[idea\]\]'; Replace = '[[entities/idea]]' }
        @{ Case = 'a page cites a private collection'; Rule = 'private-reference'
           Page = 'thing'; Find = 'qmd://raw/articles/area/a.md'; Replace = 'qmd://wiki-private/jea/dns.md' }
        @{ Case = 'a page contains a path into the private repository'; Rule = 'private-reference'
           Page = 'thing'; Find = '# Thing'; Replace = '# Thing (see ..\kraang-private\wiki\jea)' }
    ) {
        $path = $script:idea
        if ($Page -eq 'thing') { $path = $script:thing }
        $content = [System.IO.File]::ReadAllText($path)
        $updated = [regex]::Replace($content, $Find, $Replace)
        $updated | Should -Not -Be $content -Because 'the test case must change the page'
        Write-TestFile -Path $path -Content $updated

        $findings = @(Get-TestFinding -Repo $script:repo)
        @($findings | Where-Object { $_.Rule -eq $Rule -and $_.Severity -eq 'Error' }).Count | Should -BeGreaterThan 0
    }

    It 'reports an unknown service_area on a source summary' {
        $path = Join-Path $script:repo 'wiki\sources\area.md'
        Write-TestFile -Path $path -Content ([System.IO.File]::ReadAllText($path).Replace('service_area: area', 'service_area: elsewhere'))
        $findings = @(Get-TestFinding -Repo $script:repo)
        @($findings | Where-Object { $_.Rule -eq 'frontmatter-value' -and $_.Message -like '*service_area*' }).Count | Should -Be 1
    }

    It 'reports an ambiguous wiki link and accepts its folder-qualified form' {
        Write-TestFile -Path (Join-Path $script:repo 'wiki\sources\thing.md') -Content @'
---
type: source-summary
service_area: area
upstream_repo: owner/repo
upstream_path: docs/
synced_files: 2
status: active
updated: 2026-12-09
---

Linked from [[entities/thing]] and [[idea]].
'@
        # concepts/idea.md links [[thing#Thing]]: now ambiguous.
        $findings = @(Get-TestFinding -Repo $script:repo)
        $ambiguous = @($findings | Where-Object { $_.Rule -eq 'wikilink-ambiguous' })
        $ambiguous.Count | Should -Be 1
        $ambiguous[0].Page | Should -Be 'concepts/idea.md'

        Write-TestFile -Path $script:idea -Content ([System.IO.File]::ReadAllText($script:idea).Replace('[[thing#Thing]]', '[[entities/thing#Thing]]'))
        @(Get-TestFinding -Repo $script:repo | Where-Object { $_.Rule -like 'wikilink-*' }).Count | Should -Be 0
    }

    It 'allows a plain mention of the private repository name' {
        Write-TestFile -Path (Join-Path $script:repo 'wiki\log.md') -Content '| 2026-12-09 | setup | `kraang-private` repo scaffolded. |'
        Get-TestFinding -Repo $script:repo | Should -BeNullOrEmpty
    }

    It 'reports matches of custom private markers, from -MarkerPath or the private repository' {
        Write-TestFile -Path $script:thing -Content ([System.IO.File]::ReadAllText($script:thing).Replace('# Thing', '# Thing uses Contoso.Internal.Tools'))

        $markers = Join-Path $TestDrive 'markers.txt'
        Write-TestFile -Path $markers -Content "# internal module names`r`nContoso\.Internal\.\w+`r`n"
        @(Get-TestFinding -Repo $script:repo -MarkerPath $markers | Where-Object { $_.Rule -eq 'private-reference' }).Count | Should -Be 1

        # Default location: <PrivateRepoRoot>/.kraang/public-guard-markers.txt
        $privateMarkers = Join-Path (Split-Path $script:repo -Parent) 'private-repo\.kraang\public-guard-markers.txt'
        Write-TestFile -Path $privateMarkers -Content 'contoso\.internal'
        @(Get-TestFinding -Repo $script:repo | Where-Object { $_.Rule -eq 'private-reference' }).Count | Should -Be 1
    }

    It 'reports an invalid marker expression instead of failing' {
        $markers = Join-Path $TestDrive 'bad-markers.txt'
        Write-TestFile -Path $markers -Content '(unclosed'
        @(Get-TestFinding -Repo $script:repo -MarkerPath $markers | Where-Object { $_.Rule -eq 'marker-invalid' }).Count | Should -Be 1
    }

    It 'warns about a page no other page links to' {
        Write-TestFile -Path (Join-Path $script:repo 'wiki\patterns\lonely.md') -Content @'
---
type: pattern
service: Thing
status: active
sources:
  - raw/articles/area/a.md
updated: 2026-12-09
---

# Lonely
'@
        $findings = @(Get-TestFinding -Repo $script:repo)
        $findings.Count | Should -Be 1
        $findings[0].Rule | Should -Be 'orphan-page'
        $findings[0].Severity | Should -Be 'Warning'
    }

    It 'reports a missing wiki root' {
        Remove-Item -Path (Join-Path $script:repo 'wiki') -Recurse -Force
        (Get-TestFinding -Repo $script:repo)[0].Rule | Should -Be 'wiki-missing'
    }
}

Describe 'Get-KraangWikiReference' {
    BeforeAll {
        $script:refRepo = Initialize-TestRepository
        $script:references = @(Get-KraangWikiReference -RepoRoot $script:refRepo)
    }

    It 'resolves citations to full paths through the qmd collection roots' {
        $citation = @($script:references | Where-Object { $_.Kind -eq 'citation' })
        $citation.Count | Should -Be 1
        $citation[0].Page | Should -Be 'entities/thing.md'
        $citation[0].Line | Should -Be 12
        $citation[0].ResolvedPath | Should -Be (Join-Path $script:refRepo 'raw\articles\area\a.md')
    }

    It 'returns frontmatter sources entries with their line and folder flag' {
        $folder = @($script:references | Where-Object { $_.Kind -eq 'source' -and $_.Page -eq 'entities/thing.md' })
        $folder[0].IsFolder | Should -BeTrue
        $folder[0].Line | Should -Be 6
        $file = @($script:references | Where-Object { $_.Kind -eq 'source' -and $_.Page -eq 'concepts/idea.md' })
        $file[0].IsFolder | Should -BeFalse
        $file[0].ResolvedPath | Should -Be (Join-Path $script:refRepo 'raw\articles\area\sub\b.md')
    }

    It 'returns wiki links without aliases or headings, and skips code' {
        $links = @($script:references | Where-Object { $_.Kind -eq 'wikilink' } | ForEach-Object { $_.Target }) | Sort-Object
        $links | Should -Be @('entities/thing', 'entities/thing', 'idea', 'idea', 'sources/area', 'thing')
    }

    It 'returns nothing when the configured wiki root does not exist' {
        $empty = Initialize-TestRepository
        Remove-Item -Path (Join-Path $empty 'wiki') -Recurse -Force
        @(Get-KraangWikiReference -RepoRoot $empty).Count | Should -Be 0
    }
}
