#Requires -Version 5.1
# Pester 5 tests for the Kraang module (scripts/Kraang): config, qmd calls, search results, shell.
# Run with: Invoke-Pester ./Tests
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
    Justification = 'Pester mock scriptblocks execute in the module session state; a global queue is the standard way to feed scripted input into a mocked Read-Host.')]
param()

BeforeAll {
    $modulePath = Join-Path $PSScriptRoot '..\scripts\Kraang\Kraang.psd1'
    Import-Module $modulePath -Force
}

Describe 'Get-KraangConfig' {
    It 'returns a hashtable with the expected top-level keys' {
        $config = InModuleScope Kraang { Get-KraangConfig }
        $config | Should -BeOfType [hashtable]
        foreach ($key in @('RawRoot', 'WikiRoot', 'StateRoot', 'PrivateRepoRoot', 'Collections', 'Sources')) {
            $config.ContainsKey($key) | Should -BeTrue -Because "config must define $key"
        }
    }

    It 'defines well-formed source entries' {
        $config = InModuleScope Kraang { Get-KraangConfig }
        $config.Sources.Count | Should -BeGreaterThan 0
        foreach ($name in $config.Sources.Keys) {
            $source = $config.Sources[$name]
            $source.Repo | Should -Match '^[\w.-]+/[\w.-]+$' -Because "$name must be owner/repo"
            $source.Branch | Should -Not -BeNullOrEmpty -Because "$name must track a branch"
            $source.PathPrefix | Should -Match '/$' -Because "$name PathPrefix must end with a slash"
        }
    }

    It 'registers only public collections (private ones are derived at runtime)' {
        $config = InModuleScope Kraang { Get-KraangConfig }
        foreach ($name in $config.Collections.Keys) {
            $name | Should -BeIn @('wiki', 'raw')
        }
    }

    It 'loads a config file given with -Path' {
        $path = Join-Path $TestDrive 'data.config.psd1'
        Set-Content -Path $path -Encoding Ascii -Value "@{ RawRoot = 'raw/' + 'articles'; Flag = `$true; List = @(1, 2) }"
        $config = Get-KraangConfig -Path $path
        $config.RawRoot | Should -Be 'raw/articles'
        $config.Flag | Should -BeTrue
        $config.List.Count | Should -Be 2
    }

    It 'rejects a config file containing code without executing it' {
        $marker = Join-Path $TestDrive 'executed.txt'
        $path = Join-Path $TestDrive 'code.config.psd1'
        Set-Content -Path $path -Encoding Ascii -Value "@{ RawRoot = `$(New-Item -ItemType File -Path '$marker') }"
        { Get-KraangConfig -Path $path } | Should -Throw '*not a data-only file*'
        Test-Path $marker | Should -BeFalse -Because 'the config must be checked before it is evaluated'
    }

    It 'rejects a config file reading variables or environment variables' {
        $path = Join-Path $TestDrive 'env.config.psd1'
        Set-Content -Path $path -Encoding Ascii -Value "@{ Token = `$env:KRAANG_GITHUB_TOKEN; Home = `$HOME }"
        { Get-KraangConfig -Path $path } | Should -Throw '*not a data-only file*'
    }

    It 'throws when the file does not exist' {
        { Get-KraangConfig -Path (Join-Path $TestDrive 'missing.psd1') } | Should -Throw '*Config file not found*'
    }
}

Describe 'qmd argument construction' {
    BeforeEach {
        # Search commands parse qmd's JSON output: return an empty result.
        Mock Invoke-Qmd { '[]' } -ModuleName Kraang
    }

    It 'builds query arguments with a collection' {
        Invoke-KraangQuery -Query 'jea' -Collection wiki
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join '|') -eq 'query|--format|json|-n|10|-c|wiki|--|jea'
        }
    }

    It 'builds query arguments without a collection' {
        Invoke-KraangQuery -Query 'jea'
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join '|') -eq 'query|--format|json|-n|10|--|jea'
        }
    }

    It 'passes query text starting with a dash after --, not as an option' {
        Search-Kraang -Query '-WhatIf' -Collection raw
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join '|') -eq 'search|--format|json|-n|10|-c|raw|--|-WhatIf'
        }
    }

    It 'rejects an unknown collection name at binding time' {
        { Invoke-KraangQuery -Query 'x' -Collection 'bogus' } | Should -Throw
    }

    It 'builds search arguments with -Limit' {
        Search-Kraang -Query 'conditional access' -Collection raw -Limit 3
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join '|') -eq 'search|--format|json|-n|3|-c|raw|--|conditional access'
        }
    }

    It 'asks for more candidates when a frontmatter filter is set' {
        Search-Kraang -Query 'laps' -Limit 4 -Type concept
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join '|') -eq 'search|--format|json|-n|50|--|laps'
        }
    }

    It 'fails clearly on output that is not a JSON array' {
        Mock Invoke-Qmd { 'No collections registered' } -ModuleName Kraang
        { Search-Kraang -Query 'x' } | Should -Throw '*JSON array expected*'
    }

    It 'builds get arguments' {
        Get-KraangDocument -Path 'wiki/index.md'
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Arguments.Count -eq 2 -and $Arguments[0] -eq 'get' -and $Arguments[1] -eq 'wiki/index.md'
        }
    }

    It 'runs update then embed' {
        Update-KraangIndex
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'update' }
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'embed' }
    }

    It 'skips embed with -SkipEmbed' {
        Update-KraangIndex -SkipEmbed
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'update' }
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 0 -ParameterFilter { $Arguments[0] -eq 'embed' }
    }

    It 'honors -WhatIf on Update-KraangIndex (ShouldProcess)' {
        Update-KraangIndex -WhatIf
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 0
    }

    It 'runs status' {
        Get-KraangIndexStatus
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'status' }
    }
}

Describe 'Search results' {
    BeforeAll {
        # A sandbox wiki and raw tree; the collection roots point there.
        $global:KraangSearchTestRoot = Join-Path $TestDrive 'search'
        $files = @{
            'wiki\concepts\jea.md'       = "---`ntype: concept`nservice: PowerShell`nstatus: active`n---`n# JEA"
            'wiki\entities\entra.md'     = "---`ntype: entity`nservice: Microsoft Entra`nstatus: draft`n---`n# Entra"
            'wiki\sources\area.md'       = "---`ntype: source-summary`nservice_area: entra`nstatus: active`n---`n# Area"
            'raw\articles\area\using.md' = "---`ntitle: Using JEA`nms.date: 02/02/2023`n---`n# Using JEA"
        }
        foreach ($name in $files.Keys) {
            $path = Join-Path $global:KraangSearchTestRoot $name
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($path, $files[$name])
        }
        $global:KraangSearchTestJson = @'
[
  {"docid": "#a1", "score": 0.94, "file": "qmd://wiki/concepts/jea.md", "line": 5, "title": "JEA", "context": "wiki", "snippet": "@@ -4,2 @@ (3 before, 0 after)\n# JEA\nRole capabilities"},
  {"docid": "#a2", "score": 0.91, "file": "qmd://raw/articles/area/using.md", "line": 2, "title": "Using JEA", "context": "raw", "snippet": "title: Using JEA"},
  {"docid": "#a3", "score": 0.88, "file": "qmd://wiki/entities/entra.md", "line": 5, "title": "Entra", "context": "wiki", "snippet": "# Entra"},
  {"docid": "#a4", "score": 0.80, "file": "qmd://wiki/sources/area.md", "line": 5, "title": "Area", "context": "wiki", "snippet": "# Area"}
]
'@
    }

    BeforeEach {
        Mock Invoke-Qmd -ModuleName Kraang -ParameterFilter { $Arguments[0] -in 'query', 'search' } {
            $global:KraangSearchTestJson -split "`n"
        }
        Mock Get-KraangWikiContext -ModuleName Kraang {
            [pscustomobject]@{
                Collections = @{
                    wiki = @{ Root = (Join-Path $global:KraangSearchTestRoot 'wiki'); Private = $false }
                    raw  = @{ Root = (Join-Path $global:KraangSearchTestRoot 'raw'); Private = $false }
                }
            }
        }
    }

    AfterAll {
        Remove-Variable -Name KraangSearchTestRoot, KraangSearchTestJson -Scope Global -ErrorAction SilentlyContinue
    }

    It 'returns Kraang.SearchResult objects with local path and frontmatter' {
        $results = @(Search-Kraang -Query 'jea')
        $results.Count | Should -Be 4
        $first = $results[0]
        $first.PSObject.TypeNames[0] | Should -Be 'Kraang.SearchResult'
        $first.Path | Should -Be 'wiki/concepts/jea.md'
        $first.Collection | Should -Be 'wiki'
        $first.Score | Should -Be 0.94
        $first.Line | Should -Be 5
        $first.Type | Should -Be 'concept'
        $first.Service | Should -Be 'PowerShell'
        $first.Status | Should -Be 'active'
        $first.FullPath | Should -Be (Join-Path $global:KraangSearchTestRoot 'wiki\concepts\jea.md')
        $results[1].Type | Should -BeNullOrEmpty -Because 'raw files carry no wiki page type'
        $results[3].Service | Should -Be 'entra' -Because 'source summaries use service_area'
    }

    It 'stops at -Limit' {
        @(Invoke-KraangQuery -Query 'jea' -Limit 2).Count | Should -Be 2
    }

    It 'filters on -Type' {
        $results = @(Search-Kraang -Query 'jea' -Type concept, entity)
        @($results | ForEach-Object { $_.Path }) | Should -Be @('wiki/concepts/jea.md', 'wiki/entities/entra.md')
    }

    It 'filters on -Service with wildcards, case-insensitively' {
        $results = @(Search-Kraang -Query 'jea' -Service '*entra*')
        @($results | ForEach-Object { $_.Path }) | Should -Be @('wiki/entities/entra.md', 'wiki/sources/area.md')
    }

    It 'pipes results into Get-KraangDocument by Path' {
        Mock Invoke-Qmd -ModuleName Kraang -ParameterFilter { $Arguments[0] -eq 'get' } {}
        Search-Kraang -Query 'jea' -Limit 2 | Get-KraangDocument
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'get' -and $Arguments[1] -eq 'wiki/concepts/jea.md' }
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'get' -and $Arguments[1] -eq 'raw/articles/area/using.md' }
    }

    It 'renders numbered results with snippets for the shell' {
        $results = @(Search-Kraang -Query 'jea' -Limit 1)
        $lines = @(InModuleScope Kraang -Parameters @{ Result = $results } {
                param($Result)
                Format-KraangSearchResult -Result $Result
            })
        $lines[0] | Should -Be '[1] 0.94  wiki/concepts/jea.md:5  JEA'
        $lines[1] | Should -Be '      # JEA' -Because 'the @@ diff header is dropped'
        $lines.Count | Should -Be 3
    }
}

Describe 'Resolve-QmdInvocation' {
    BeforeEach {
        InModuleScope Kraang { $script:QmdInvocation = $null }
    }

    AfterAll {
        InModuleScope Kraang { $script:QmdInvocation = $null }
    }

    It 'throws a setup hint when nothing can be resolved' {
        Mock Get-Command { $null } -ModuleName Kraang
        { InModuleScope Kraang { Resolve-QmdInvocation } } | Should -Throw '*qmd not found*'
    }

    It 'returns the cached invocation without probing node/npm again' {
        $fakeNode = Join-Path $TestDrive 'node.exe'
        $fakeEntry = Join-Path $TestDrive 'qmd.js'
        New-Item -ItemType File -Path $fakeNode, $fakeEntry -Force | Out-Null
        InModuleScope Kraang -Parameters @{ Node = $fakeNode; Entry = $fakeEntry } {
            param($Node, $Entry)
            $script:QmdInvocation = @{ FilePath = $Node; ArgumentPrefix = @($Entry) }
        }
        Mock Get-Command { throw 'must not be called' } -ModuleName Kraang

        $result = InModuleScope Kraang { Resolve-QmdInvocation }

        $result.FilePath | Should -Be $fakeNode
        Should -Invoke Get-Command -ModuleName Kraang -Times 0
    }

    It 're-resolves when the cached entry point no longer exists' {
        InModuleScope Kraang -Parameters @{ Root = $TestDrive } {
            param($Root)
            $script:QmdInvocation = @{ FilePath = (Join-Path $Root 'gone-node.exe'); ArgumentPrefix = @() }
        }
        Mock Get-Command { $null } -ModuleName Kraang

        { InModuleScope Kraang { Resolve-QmdInvocation } } | Should -Throw '*qmd not found*'
        InModuleScope Kraang { $script:QmdInvocation } | Should -BeNullOrEmpty
    }
}

Describe 'Get-QmdCollectionListText' {
    It 'returns stdout and stderr as text without throwing on stderr output' {
        # A fake qmd that writes to stderr: on Windows PowerShell 5.1, 2>&1
        # under ErrorActionPreference Stop used to make this throw.
        $global:KraangFakeQmd = Join-Path $TestDrive 'fake-qmd.cmd'
        Set-Content -Path $global:KraangFakeQmd -Value @('@echo raw (qmd://raw/)', '@echo node warning 1>&2') -Encoding Ascii
        Mock Resolve-QmdInvocation { @{ FilePath = $global:KraangFakeQmd; ArgumentPrefix = @() } } -ModuleName Kraang

        try {
            $text = InModuleScope Kraang { Get-QmdCollectionListText }
        }
        finally {
            Remove-Variable -Name KraangFakeQmd -Scope Global -ErrorAction SilentlyContinue
        }

        $text | Should -BeOfType [string]
        $text | Should -Match 'raw \(qmd://raw/\)'
        $text | Should -Match 'node warning'
    }
}

Describe 'Resolve-KraangPath' {
    It 'roots a relative path at the base path' {
        $result = InModuleScope Kraang { Resolve-KraangPath -Path 'wiki' -BasePath 'C:\repo' }
        $result | Should -Be 'C:\repo\wiki'
    }

    It 'keeps an absolute path unchanged' {
        $result = InModuleScope Kraang { Resolve-KraangPath -Path 'D:\other\wiki' -BasePath 'C:\repo' }
        $result | Should -Be 'D:\other\wiki'
    }
}

Describe 'Initialize-KraangIndex' {
    BeforeEach {
        # $global: for the same reason as in Start-KraangShell below: mock
        # bodies execute in the module session state.
        $global:KraangInitTest = @{
            PublicWiki  = Join-Path $TestDrive 'public-wiki'
            PrivateRoot = Join-Path $TestDrive 'private-repo'
        }
        New-Item -ItemType Directory -Force -Path $global:KraangInitTest.PublicWiki,
            (Join-Path $global:KraangInitTest.PrivateRoot 'wiki') | Out-Null
        Mock Get-KraangConfig {
            @{
                Collections     = @{ wiki = $global:KraangInitTest.PublicWiki }
                PrivateRepoRoot = $global:KraangInitTest.PrivateRoot
            }
        } -ModuleName Kraang
        Mock Get-QmdCollectionListText { '' } -ModuleName Kraang
        Mock Invoke-Qmd {} -ModuleName Kraang
        Mock Write-Host {} -ModuleName Kraang
    }

    AfterEach {
        Remove-Variable -Name KraangInitTest -Scope Global -ErrorAction SilentlyContinue
    }

    It 'registers collections configured with absolute paths' {
        Initialize-KraangIndex -SkipEmbed
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Arguments[0] -eq 'collection' -and $Arguments[2] -eq $global:KraangInitTest.PublicWiki -and $Arguments[4] -eq 'wiki'
        }
    }

    It 'registers a private collection from an absolute PrivateRepoRoot and adds its context' {
        Initialize-KraangIndex -SkipEmbed
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Arguments[0] -eq 'collection' -and $Arguments[4] -eq 'wiki-private' -and
            $Arguments[2] -eq (Join-Path $global:KraangInitTest.PrivateRoot 'wiki')
        }
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Arguments[0] -eq 'context' -and $Arguments[2] -eq 'qmd://wiki-private/'
        }
        # raw/ does not exist in the private repo: no collection, no context.
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 0 -ParameterFilter {
            ($Arguments -contains 'raw-private') -or ($Arguments -contains 'qmd://raw-private/')
        }
    }

    It 'skips collections that are already registered' {
        Mock Get-QmdCollectionListText { "wiki (qmd://wiki/)`r`nwiki-private (qmd://wiki-private/)" } -ModuleName Kraang
        Initialize-KraangIndex -SkipEmbed
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 0 -ParameterFilter { $Arguments[0] -eq 'collection' }
        Should -Invoke Invoke-Qmd -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq 'update' }
    }
}

Describe 'Start-KraangShell' {
    BeforeEach {
        # $global: is required here: Pester mock scriptblocks execute in the
        # module session state, so $script: would not reach the test file.
        $global:KraangShellTestInput = New-Object System.Collections.Queue
        Mock Read-Host -ModuleName Kraang {
            if ($global:KraangShellTestInput.Count -gt 0) { $global:KraangShellTestInput.Dequeue() }
        }
        Mock Write-Host {} -ModuleName Kraang
        Mock Invoke-KraangQuery {} -ModuleName Kraang
        Mock Search-Kraang {} -ModuleName Kraang
        Mock Get-KraangDocument {} -ModuleName Kraang
    }

    AfterEach {
        Remove-Variable -Name KraangShellTestInput -Scope Global -ErrorAction SilentlyContinue
    }

    It 'exits on /exit' {
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'Kraang out*' }
    }

    It 'exits on end of input (Ctrl+Z+Enter)' {
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'Kraang out*' }
    }

    It 'exits on bare quit' {
        $global:KraangShellTestInput.Enqueue('quit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'Kraang out*' }
    }

    It 'ignores empty input lines' {
        $global:KraangShellTestInput.Enqueue('')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Invoke-KraangQuery -ModuleName Kraang -Times 0
    }

    It 'runs free text as an implicit query on the default collection' {
        $global:KraangShellTestInput.Enqueue('hello world')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Invoke-KraangQuery -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Query -eq 'hello world' -and $Collection -eq 'wiki'
        }
    }

    It 'scopes queries to the collection set with /collection' {
        $global:KraangShellTestInput.Enqueue('/collection raw')
        $global:KraangShellTestInput.Enqueue('hello')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Invoke-KraangQuery -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Query -eq 'hello' -and $Collection -eq 'raw'
        }
    }

    It 'queries without a collection filter after /collection all' {
        $global:KraangShellTestInput.Enqueue('/collection all')
        $global:KraangShellTestInput.Enqueue('hello')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Invoke-KraangQuery -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Query -eq 'hello' -and [string]::IsNullOrEmpty($Collection)
        }
    }

    It 'ends the session (no endless reprompt) when Read-Host fails' {
        Mock Read-Host { throw 'no console' } -ModuleName Kraang
        Start-KraangShell
        Should -Invoke Read-Host -ModuleName Kraang -Times 1 -Exactly
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'error: cannot read input*' }
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'Kraang out*' }
    }

    It 'restores the console output encoding on <Case>' -ForEach @(
        @{ Case = 'exit'; Stop = $false }
        # A terminating error escaping the loop (as Ctrl+C does) must still
        # run the cleanup.
        @{ Case = 'a terminating error'; Stop = $true }
    ) {
        # Start from a non-UTF-8 code page, otherwise the test proves nothing.
        $original = [Console]::OutputEncoding
        try { [Console]::OutputEncoding = [System.Text.Encoding]::ASCII }
        catch { Set-ItResult -Skipped -Because 'this host has no console encoding to set'; return }
        try {
            if ($Stop) {
                Mock Write-Host { if ($Object -like 'I am Kraang*') { throw 'stopped' } } -ModuleName Kraang
                { Start-KraangShell } | Should -Throw 'stopped'
            }
            else {
                $global:KraangShellTestInput.Enqueue('/exit')
                Start-KraangShell
            }
            [Console]::OutputEncoding.CodePage | Should -Be ([System.Text.Encoding]::ASCII.CodePage)
        }
        finally {
            [Console]::OutputEncoding = $original
        }
    }

    It 'rejects an unknown collection name' {
        $global:KraangShellTestInput.Enqueue('/collection bogus')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like "unknown collection 'bogus'*" }
    }

    It 'warns on an unknown slash command' {
        $global:KraangShellTestInput.Enqueue('/bogus')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'unknown command: /bogus*' }
    }

    It 'shows usage when a required argument is missing' {
        $global:KraangShellTestInput.Enqueue('/get')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -eq 'usage: /get <path|n>' }
    }

    It 'keeps the session alive when a command fails' {
        Mock Invoke-KraangQuery { throw 'boom' } -ModuleName Kraang
        $global:KraangShellTestInput.Enqueue('hello')
        $global:KraangShellTestInput.Enqueue('/help')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -eq 'error: boom' }
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'Commands:*' }
    }

    It 'opens a result of the last search by its number (/get N)' {
        Mock Search-Kraang -ModuleName Kraang {
            [pscustomobject]@{ Score = 0.9; Path = 'wiki/a.md'; Line = 1; Title = 'A'; Snippet = '' }
            [pscustomobject]@{ Score = 0.8; Path = 'raw/b.md'; Line = 2; Title = 'B'; Snippet = '' }
        }
        $global:KraangShellTestInput.Enqueue('/search thing')
        $global:KraangShellTestInput.Enqueue('/get 2')
        $global:KraangShellTestInput.Enqueue('/get 3')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -eq '[2] 0.80  raw/b.md:2  B' }
        Should -Invoke Get-KraangDocument -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $Path -eq 'raw/b.md' }
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -like 'no result `[3`]*' }
    }

    It 'reports when /last has nothing to replay' {
        $global:KraangShellTestInput.Enqueue('/last')
        $global:KraangShellTestInput.Enqueue('/exit')
        Start-KraangShell
        Should -Invoke Write-Host -ModuleName Kraang -ParameterFilter { $Object -eq 'no previous query or search result' }
    }
}
