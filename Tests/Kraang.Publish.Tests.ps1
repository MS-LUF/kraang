#Requires -Version 5.1
# Pester 5 tests for Publish-KraangWiki (backlog KB-3) and the
# Publish-KraangWiki.ps1 entry point, on sandbox repositories in TestDrive.
# Run with: Invoke-Pester ./Tests

BeforeAll {
    $script:projectRoot = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:projectRoot 'scripts\Kraang\Kraang.psd1') -Force

    function Write-TestFile {
        param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content)
        $directory = Split-Path $Path -Parent
        if (-not (Test-Path $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding $false))
    }

    function Initialize-TestRepository {
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $repo = Join-Path $root 'repo'
        Write-TestFile -Path (Join-Path $repo 'kraang.config.psd1') -Content @'
@{
    RawRoot     = 'raw/articles'
    WikiRoot    = 'wiki'
    StateRoot   = '.kraang/state'
    Collections = @{ wiki = 'wiki'; raw = 'raw' }
    Sources     = @{
        learn = @{ Repo = 'Owner/docs'; Branch = 'main'; PathPrefix = 'docs/'; LearnUrl = 'https://learn.example.com/area/{path}?view=v1'; LearnStripPrefix = 'api/' }
        plain = @{ Repo = 'Owner/plain'; Branch = 'live'; PathPrefix = 'content/' }
    }
}
'@
        foreach ($file in @('learn\api\get-user.md', 'learn\guide\index.md', 'learn\guide\sub dir.md', 'plain\notes\a.md')) {
            Write-TestFile -Path (Join-Path $repo "raw\articles\$file") -Content '# x'
        }
        Write-TestFile -Path (Join-Path $repo 'wiki\index.md') -Content "# Index`n`n- [[entities/thing]]`n- [[idea|The idea]]`n- [[sources/learn]]`n"
        Write-TestFile -Path (Join-Path $repo 'wiki\entities\thing.md') -Content @'
---
type: entity
service: Thing
status: active
sources:
  - raw/articles/learn/guide/
  - raw/articles/plain/notes/a.md
updated: 2026-12-09
---

# The Thing

Get a user ([API](qmd://raw/articles/learn/api/get-user.md)), read the
guide: qmd://raw/articles/learn/guide/index.md. Spaces: [x](qmd://raw/articles/learn/guide/sub%20dir.md).
Folder: [notes](qmd://raw/articles/plain/notes/). Plain file: [a](qmd://raw/articles/plain/notes/a.md).
Wiki citation: [idea](qmd://wiki/concepts/idea.md). See [[idea#Key points]].

Inline code stays: `qmd://raw/articles/learn/api/get-user.md` and `[[idea]]`.

```text
qmd://raw/articles/learn/api/get-user.md [[idea]]
```
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\concepts\idea.md') -Content @'
---
type: concept
service: Thing
status: active
sources:
  - raw/articles/learn/api/get-user.md
updated: 2026-12-09
---

# The idea

| Link | Note |
|---|---|
| [[entities/thing\|the thing]] | escaped pipe in a table |
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\sources\learn.md') -Content @'
---
type: source-summary
service_area: learn
upstream_repo: Owner/docs
upstream_path: docs/
synced_files: 3
status: active
updated: 2026-12-09
---

# Source summary

Back to [[entities/thing]].
'@
        Write-TestFile -Path (Join-Path $repo 'wiki\entities\.gitkeep') -Content ''
        Write-TestFile -Path (Join-Path $repo 'wiki\images\diagram.png') -Content 'png'
        return $repo
    }
}

Describe 'Publish-KraangWiki' {
    BeforeEach {
        $script:repo = Initialize-TestRepository
        $script:out = Join-Path (Split-Path $script:repo -Parent) 'published'
    }

    It 'publishes every page and reports the rewrite counts' {
        $summary = Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo
        $summary.Pages | Should -Be 4
        $summary.Citations | Should -Be 9
        $summary.Links | Should -Be 6
        Test-Path (Join-Path $script:out 'entities\thing.md') | Should -BeTrue
    }

    It 'rewrites citations and sources entries to Learn or GitHub URLs' {
        Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo | Out-Null
        $text = [System.IO.File]::ReadAllText((Join-Path $script:out 'entities\thing.md'))
        $text | Should -Match ([regex]::Escape('([API](https://learn.example.com/area/get-user?view=v1))'))
        $text | Should -Match ([regex]::Escape('guide: https://learn.example.com/area/guide/?view=v1.'))
        $text | Should -Match ([regex]::Escape('[x](https://learn.example.com/area/guide/sub%20dir?view=v1)'))
        $text | Should -Match ([regex]::Escape('[notes](https://github.com/Owner/plain/tree/live/content/notes)'))
        $text | Should -Match ([regex]::Escape('[a](https://github.com/Owner/plain/blob/live/content/notes/a.md)'))
        $text | Should -Match ([regex]::Escape('  - https://github.com/Owner/docs/tree/main/docs/guide'))
        $text | Should -Match ([regex]::Escape('  - https://github.com/Owner/plain/blob/live/content/notes/a.md'))
    }

    It 'rewrites wiki links and wiki citations to relative Markdown links' {
        Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo | Out-Null
        $thing = [System.IO.File]::ReadAllText((Join-Path $script:out 'entities\thing.md'))
        $thing | Should -Match ([regex]::Escape('[idea](../concepts/idea.md)'))
        $thing | Should -Match ([regex]::Escape('See [The idea](../concepts/idea.md#key-points).'))
        $index = [System.IO.File]::ReadAllText((Join-Path $script:out 'index.md'))
        $index | Should -Match ([regex]::Escape('- [The Thing](entities/thing.md)'))
        $index | Should -Match ([regex]::Escape('- [The idea](concepts/idea.md)'))
        $idea = [System.IO.File]::ReadAllText((Join-Path $script:out 'concepts\idea.md'))
        $idea | Should -Match ([regex]::Escape('| [the thing](../entities/thing.md) |'))
    }

    It 'leaves inline code and fenced code untouched' {
        Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo | Out-Null
        $text = [System.IO.File]::ReadAllText((Join-Path $script:out 'entities\thing.md'))
        $text | Should -Match ([regex]::Escape('`qmd://raw/articles/learn/api/get-user.md` and `[[idea]]`'))
        $text | Should -Match ([regex]::Escape("qmd://raw/articles/learn/api/get-user.md [[idea]]`n"))
    }

    It 'writes the navigation order, copies attachments, skips .gitkeep, and keeps .git' {
        New-Item -ItemType Directory -Path (Join-Path $script:out '.git') -Force | Out-Null
        Write-TestFile -Path (Join-Path $script:out 'stale.md') -Content 'old'
        Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo | Out-Null
        [System.IO.File]::ReadAllText((Join-Path $script:out '.order')) | Should -BeExactly "index`nentities`nconcepts`nsources`n"
        Test-Path (Join-Path $script:out 'images\diagram.png') | Should -BeTrue
        Test-Path (Join-Path $script:out 'entities\.gitkeep') | Should -BeFalse
        Test-Path (Join-Path $script:out '.git') | Should -BeTrue
        Test-Path (Join-Path $script:out 'stale.md') | Should -BeFalse -Because 'the output is replaced'
    }

    It 'publishes NOTICE.md as notice.md, last in the navigation' {
        Write-TestFile -Path (Join-Path $script:repo 'NOTICE.md') -Content "# Notices`r`n`r`nCC BY 4.0`r`n"
        Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo | Out-Null
        [System.IO.File]::ReadAllText((Join-Path $script:out 'notice.md')) | Should -BeExactly "# Notices`n`nCC BY 4.0`n"
        [System.IO.File]::ReadAllText((Join-Path $script:out '.order')) | Should -BeExactly "index`nentities`nconcepts`nsources`nnotice`n"
    }

    It 'refuses to publish when the wiki check reports an error' {
        $page = Join-Path $script:repo 'wiki\entities\thing.md'
        Write-TestFile -Path $page -Content ([System.IO.File]::ReadAllText($page).Replace('[[idea#Key points]]', '[[no-such-page]]'))
        { Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo } | Should -Throw '*wiki check reports 1 error*'
        Test-Path $script:out | Should -BeFalse
    }

    It 'refuses a citation without a public URL' {
        $config = Join-Path $script:repo 'kraang.config.psd1'
        Write-TestFile -Path $config -Content ([System.IO.File]::ReadAllText($config).Replace("plain = @{ Repo = 'Owner/plain'; Branch = 'live'; PathPrefix = 'content/' }", "plain = @{ Type = 'Folder'; Path = 'C:\nowhere' }"))
        { Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo } | Should -Throw '*cannot be published*qmd://raw/articles/plain/notes/*'
        Test-Path $script:out | Should -BeFalse
    }

    It 'refuses an output path inside the repository' {
        { Publish-KraangWiki -OutputPath (Join-Path $script:repo 'publish') -RepoRoot $script:repo } | Should -Throw '*outside the repository*'
    }

    It 'writes nothing with -WhatIf' {
        $summary = Publish-KraangWiki -OutputPath $script:out -RepoRoot $script:repo -WhatIf
        $summary.Pages | Should -Be 4
        Test-Path $script:out | Should -BeFalse
    }
}

Describe 'Publish-KraangWiki.ps1' {
    It 'builds into -OutputPath without any git operation' {
        $script = Join-Path $script:projectRoot 'scripts\Publish-KraangWiki.ps1'
        Mock Publish-KraangWiki { [pscustomobject]@{ Pages = 1 } }
        $out = Join-Path $TestDrive 'out'
        & $script -OutputPath $out | Out-Null
        Should -Invoke Publish-KraangWiki -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $out -and $RepoRoot -eq $script:projectRoot }
    }

    It 'defaults to the wiki branch on origin, preview only' {
        $command = Get-Command (Join-Path $script:projectRoot 'scripts\Publish-KraangWiki.ps1')
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($command.Source, [ref]$null, [ref]$null)
        $defaults = @{}
        foreach ($parameter in $ast.ParamBlock.Parameters) {
            if ($parameter.DefaultValue) { $defaults[$parameter.Name.VariablePath.UserPath] = $parameter.DefaultValue.Extent.Text }
        }
        $defaults['Branch'] | Should -Be "'wiki'"
        $defaults['Remote'] | Should -Be "'origin'"
        $command.Parameters['Push'].SwitchParameter | Should -BeTrue
    }
}
