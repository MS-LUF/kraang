#Requires -Version 5.1
# Pester 5 tests for the sync pipeline: Sync-KraangSource and its private
# helpers (module Kraang), and the Sync-KraangRaw.ps1 wrapper.
# Every sync runs against a sandbox repository under TestDrive, through
# -RepoRoot, so the real repository (and its pending-changes.md) is never
# written. GitHub calls are mocked.
# Run with: Invoke-Pester ./Tests
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
    Justification = 'Pester mock scriptblocks execute in the module session state; globals carry test state into them.')]
param()

BeforeAll {
    $script:projectRoot = Split-Path $PSScriptRoot -Parent
    $script:syncPs1 = Join-Path $script:projectRoot 'scripts\Sync-KraangRaw.ps1'
    Import-Module (Join-Path $script:projectRoot 'scripts\Kraang\Kraang.psd1') -Force

    function Get-TestHttpException {
        # An exception shaped like the ones Invoke-RestMethod/Invoke-WebRequest
        # throw on 5.1 and 7: a Response property carrying StatusCode.
        param([Parameter(Mandatory = $true)][int]$StatusCode)
        $exception = New-Object System.Exception "HTTP $StatusCode"
        $exception | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = $StatusCode })
        return $exception
    }

    function Initialize-TestRepository {
        # A sandbox repository with a config; returns its root.
        param(
            [string]$RawRoot = 'raw/articles',
            [string]$StateRoot = '.kraang/state',
            [string]$Sources = "@{ area = @{ Repo = 'owner/repo'; Branch = 'main'; PathPrefix = 'docs/' } }"
        )
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        $config = @"
@{
    RawRoot     = '$RawRoot'
    StateRoot   = '$StateRoot'
    WikiRoot    = 'wiki'
    Collections = @{ wiki = 'wiki'; raw = 'raw' }
    Sources     = $Sources
}
"@
        [System.IO.File]::WriteAllText((Join-Path $root 'kraang.config.psd1'), $config)
        return $root
    }

    function Read-TestState {
        param([Parameter(Mandatory = $true)][string]$Path)
        InModuleScope Kraang -Parameters @{ Path = $Path } { param($Path) Read-SyncState -Path $Path }
    }
}

Describe 'Write-SyncState' {
    It 'writes JSON sorted case-insensitively by code point, as UTF-8 without BOM, with CRLF' {
        $path = Join-Path $TestDrive 'state.json'
        InModuleScope Kraang -Parameters @{ Path = $path } {
            param($Path)
            Write-SyncState -Path $Path -State @{ 'b.md' = '2'; 'a.md' = '0'; 'a_b.md' = '1'; 'Z.md' = '3' }
        }

        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes[0] | Should -Be ([byte][char]'{') -Because 'the file must not start with a BOM'
        # '.' (0x2E) < '_' (0x5F): culture-aware sorting orders these
        # differently on Windows PowerShell 5.1 (NLS) and PowerShell 7 (ICU).
        $expected = "{`r`n" +
            "  `"a.md`": `"0`",`r`n" +
            "  `"a_b.md`": `"1`",`r`n" +
            "  `"b.md`": `"2`",`r`n" +
            "  `"Z.md`": `"3`"`r`n" +
            "}`r`n"
        [System.Text.Encoding]::UTF8.GetString($bytes) | Should -BeExactly $expected
    }

    It 'round-trips keys with JSON special characters through Read-SyncState' {
        $path = Join-Path $TestDrive 'special.json'
        InModuleScope Kraang -Parameters @{ Path = $path } {
            param($Path)
            Write-SyncState -Path $Path -State @{ 'dir/quote"name.md' = 'abc'; 'back\slash.md' = 'def' }
        }
        $state = Read-TestState -Path $path
        $state['dir/quote"name.md'] | Should -Be 'abc'
        $state['back\slash.md'] | Should -Be 'def'
    }

    It 'reproduces every committed state file byte-for-byte' {
        # Guards against format drift: a state file must only change in git
        # when its content changes, whichever shell ran the sync.
        $stateDirectory = Join-Path $script:projectRoot '.kraang\state'
        $stateFiles = @()
        if (Test-Path -LiteralPath $stateDirectory) { $stateFiles = @(Get-ChildItem -Path $stateDirectory -Filter '*.json') }
        if ($stateFiles.Count -eq 0) {
            # A fresh copy of the template has not synced anything yet.
            Set-ItResult -Skipped -Because 'no sync state is committed yet'
            return
        }
        foreach ($file in $stateFiles) {
            $copy = Join-Path $TestDrive $file.Name
            InModuleScope Kraang -Parameters @{ Source = $file.FullName; Copy = $copy } {
                param($Source, $Copy)
                Write-SyncState -Path $Copy -State (Read-SyncState -Path $Source)
            }
            $actual = [System.IO.File]::ReadAllBytes($copy)
            $original = [System.IO.File]::ReadAllBytes($file.FullName)
            ($actual.Length -eq $original.Length -and
                [System.Linq.Enumerable]::SequenceEqual($actual, $original)) |
                Should -BeTrue -Because "$($file.Name) must be rewritten unchanged"
        }
    }
}

Describe 'HTTP retry helpers' {
    BeforeEach {
        Mock Start-Sleep {} -ModuleName Kraang
        Mock Write-Warning {} -ModuleName Kraang
    }

    It 'reads no status code from an exception without a response, even under strict mode' {
        $record = New-Object System.Management.Automation.ErrorRecord(
            (New-Object System.IO.IOException 'connection reset'), 'id', 'ConnectionError', $null)
        $status = InModuleScope Kraang -Parameters @{ Record = $record } {
            param($Record)
            Set-StrictMode -Version Latest
            Get-HttpStatusCode -ErrorRecord $Record
        }
        $status | Should -BeNullOrEmpty
    }

    It 'retries transient failures (5xx) and returns the eventual result' {
        $outcome = InModuleScope Kraang -Parameters @{ Failure = (Get-TestHttpException -StatusCode 503) } {
            param($Failure)
            $counter = @{ Attempts = 0 }
            $value = Invoke-WithRetry -Description 'test call' -ArgumentList $Failure -Action {
                param($Exception)
                $counter.Attempts++
                if ($counter.Attempts -lt 3) { throw $Exception }
                'done'
            }
            @{ Value = $value; Attempts = $counter.Attempts }
        }
        $outcome.Value | Should -Be 'done'
        $outcome.Attempts | Should -Be 3
        Should -Invoke Start-Sleep -ModuleName Kraang -Times 2 -Exactly
    }

    It 'gives up after MaxAttempts transient failures' {
        $attempts = InModuleScope Kraang -Parameters @{ Failure = (Get-TestHttpException -StatusCode 429) } {
            param($Failure)
            $counter = @{ Attempts = 0 }
            try { Invoke-WithRetry -Description 'test call' -MaxAttempts 3 -ArgumentList $Failure -Action { param($Exception) $counter.Attempts++; throw $Exception } }
            catch { $counter.Attempts }
        }
        $attempts | Should -Be 3
    }

    It 'does not retry non-transient failures (404)' {
        $attempts = InModuleScope Kraang -Parameters @{ Failure = (Get-TestHttpException -StatusCode 404) } {
            param($Failure)
            $counter = @{ Attempts = 0 }
            try { Invoke-WithRetry -Description 'test call' -ArgumentList $Failure -Action { param($Exception) $counter.Attempts++; throw $Exception } }
            catch { $counter.Attempts }
        }
        $attempts | Should -Be 1
        Should -Invoke Start-Sleep -ModuleName Kraang -Times 0
    }

    It 'sends the token from KRAANG_GITHUB_TOKEN as a Bearer header' {
        $previous = $env:KRAANG_GITHUB_TOKEN
        try {
            $env:KRAANG_GITHUB_TOKEN = 'test-token'
            (InModuleScope Kraang { Get-GitHubHeader })['Authorization'] | Should -Be 'Bearer test-token'
            $env:KRAANG_GITHUB_TOKEN = $null
            (InModuleScope Kraang { Get-GitHubHeader }).ContainsKey('Authorization') | Should -BeFalse
        }
        finally { $env:KRAANG_GITHUB_TOKEN = $previous }
    }
}

Describe 'ConvertTo-RawUrlPath' {
    It 'percent-encodes each path segment and keeps the slashes' {
        InModuleScope Kraang { ConvertTo-RawUrlPath -Path 'docs/sub dir/a#b%c.md' } | Should -BeExactly 'docs/sub%20dir/a%23b%25c.md'
    }
}

Describe 'Get-WikiImpactLine' {
    BeforeAll {
        $script:AreaRoot = 'C:\repo\raw\articles\area'
        function Get-TestReference {
            param([string]$Page, [string]$Kind, [string]$Path, [int]$Line = 1, [switch]$Folder, [switch]$Private)
            [pscustomobject]@{
                Page = $Page; Line = $Line; Kind = $Kind; Target = $Path; Collection = 'raw'
                ResolvedPath = (Join-Path $script:AreaRoot $Path); IsFolder = [bool]$Folder; IsPrivate = [bool]$Private
            }
        }
        function Get-TestImpact {
            param([object[]]$Reference, [string[]]$Added = @(), [string[]]$Changed = @(), [string[]]$Removed = @())
            InModuleScope Kraang -Parameters @{ Reference = $Reference; AreaRoot = $script:AreaRoot; Added = $Added; Changed = $Changed; Removed = $Removed } {
                param($Reference, $AreaRoot, $Added, $Changed, $Removed)
                Get-WikiImpactLine -Reference $Reference -AreaRoot $AreaRoot -Added $Added -Changed $Changed -Removed $Removed
            }
        }
    }

    It 'lists pages citing a changed file, with the citation line' {
        $references = @(Get-TestReference -Page 'concepts/jea.md' -Kind citation -Path 'jea\overview.md' -Line 16)
        $lines = Get-TestImpact -Reference $references -Changed @('jea/overview.md')
        $lines | Should -Contain '- concepts/jea.md'
        $lines | Should -Contain '  - changed: jea/overview.md (cited on line 16)'
    }

    It 'flags a removed cited or listed file as broken' {
        $references = @(
            Get-TestReference -Page 'concepts/jea.md' -Kind citation -Path 'jea\old.md' -Line 20
            Get-TestReference -Page 'entities/ps.md' -Kind source -Path 'jea\old.md' -Line 6
        )
        $lines = Get-TestImpact -Reference $references -Removed @('jea/old.md')
        $lines | Should -Contain '  - removed: jea/old.md (cited on line 20) - BROKEN, update the page'
        $lines | Should -Contain '  - removed: jea/old.md (listed in sources) - BROKEN, update the page'
    }

    It 'summarizes files under a cited or listed folder as counts, once per file' {
        $references = @(
            Get-TestReference -Page 'entities/ps.md' -Kind source -Path 'jea\' -Folder
            Get-TestReference -Page 'entities/ps.md' -Kind citation -Path 'jea\roles\' -Folder
        )
        $lines = Get-TestImpact -Reference $references -Added @('jea/a.md', 'jea/roles/b.md', 'other/c.md') -Removed @('jea/roles/d.md')
        $lines | Should -Contain '- entities/ps.md'
        $lines | Should -Contain '  - under its cited or listed folders: 2 added, 1 removed'
    }

    It 'ignores private references and says when no page is affected' {
        $references = @(Get-TestReference -Page 'concepts/x.md' -Kind citation -Path 'a.md' -Private)
        $lines = Get-TestImpact -Reference $references -Changed @('a.md')
        $lines | Should -Contain 'None: no wiki page cites these files or their folders.'
    }
}

Describe 'Sync-KraangSource' {
    BeforeEach {
        $script:repo = Initialize-TestRepository
        $script:report = Join-Path $script:repo 'pending-changes.md'
        $script:statePath = Join-Path $script:repo '.kraang\state\area.json'

        Mock Write-Host {} -ModuleName Kraang
        Mock Write-Warning {} -ModuleName Kraang
        Mock Start-Sleep {} -ModuleName Kraang
        Mock Get-BranchHead -ModuleName Kraang { [pscustomobject]@{ CommitSha = 'c0ffee'; TreeSha = 'tree1' } }
        Mock Get-PrefixSubtreeBlob -ModuleName Kraang {
            @(
                [pscustomobject]@{ path = 'a.md'; sha = '1' }
                [pscustomobject]@{ path = 'sub/b.md'; sha = '2' }
                [pscustomobject]@{ path = 'c.md'; sha = '3' }
            )
        }
        Mock Invoke-WebRequest -ModuleName Kraang { Set-Content -Path $OutFile -Value 'content' }
    }

    It 'downloads new files, records their SHA, and returns a result object' {
        $result = Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo
        $result.PSObject.TypeNames[0] | Should -Be 'Kraang.SyncResult'
        $result.Added | Should -Be 3
        $result.Status | Should -Be 'ok'
        $result.Error | Should -BeNullOrEmpty
        Test-Path (Join-Path $script:repo 'raw\articles\area\sub\b.md') | Should -BeTrue
        $state = Read-TestState -Path $script:statePath
        $state.Count | Should -Be 3
        $state['sub/b.md'] | Should -Be '2'
    }

    It 'records the synced commit in the lock file (KB-7)' {
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        $lockPath = Join-Path $script:repo '.kraang\state\area.lock.json'
        $lock = Read-TestState -Path $lockPath
        $lock['Type'] | Should -Be 'GitHub'
        $lock['Commit'] | Should -Be 'c0ffee'
        $lock['Status'] | Should -Be 'complete'
        $lock['Files'] | Should -Be '3'
        $text = [System.IO.File]::ReadAllText($lockPath)
        # Raw text: ConvertFrom-Json on PowerShell 7 turns the value into a DateTime.
        $text | Should -Match '"SyncedAt": "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"'
        $text | Should -Match '^\{\r\n  "Branch": '
        $text.IndexOf('"Commit"') | Should -BeLessThan $text.IndexOf('"Files"') -Because 'keys are sorted ordinally'
    }

    It 'keeps the lock when nothing changed, even if the upstream commit moved' {
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        $lockPath = Join-Path $script:repo '.kraang\state\area.lock.json'
        $before = [System.IO.File]::ReadAllText($lockPath)
        Mock Get-BranchHead -ModuleName Kraang { [pscustomobject]@{ CommitSha = 'beef42'; TreeSha = 'tree2' } }
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        [System.IO.File]::ReadAllText($lockPath) | Should -BeExactly $before
    }

    It 'writes a missing lock on a sync without changes, but not on a dry run' {
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        $lockPath = Join-Path $script:repo '.kraang\state\area.lock.json'
        Remove-Item $lockPath
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo -DryRun | Out-Null
        Test-Path $lockPath | Should -BeFalse
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        (Read-TestState -Path $lockPath)['Status'] | Should -Be 'complete'
    }

    It 'marks the lock incomplete when a sync stops midway' {
        Mock Invoke-WebRequest -ModuleName Kraang { if ($OutFile -like '*c.md') { throw 'network down' }; Set-Content -Path $OutFile -Value 'content' }
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null
        $lock = Read-TestState -Path (Join-Path $script:repo '.kraang\state\area.lock.json')
        $lock['Status'] | Should -Be 'incomplete'
        $lock['Commit'] | Should -Be 'c0ffee'
    }

    It 'lists the tree of the pinned commit and downloads from that commit, URL-encoded' {
        Mock Get-PrefixSubtreeBlob -ModuleName Kraang { @([pscustomobject]@{ path = 'sub dir/a#b.md'; sha = '1' }) }

        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo | Out-Null

        Should -Invoke Get-PrefixSubtreeBlob -ModuleName Kraang -Times 1 -Exactly -ParameterFilter { $RootTreeSha -eq 'tree1' }
        Should -Invoke Invoke-WebRequest -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $actual = "$Uri"
            if ($Uri -is [uri]) { $actual = $Uri.OriginalString }
            $actual -eq 'https://raw.githubusercontent.com/owner/repo/c0ffee/docs/sub%20dir/a%23b.md'
        }
        Get-Content -Path $script:report -Raw | Should -Match 'Upstream: owner/repo@c0ffee'
    }

    It 'disables the progress bar for its downloads (very slow on PS 5.1)' {
        # Preference variables are dynamically scoped: an assignment in
        # Sync-KraangSource applies to the downloads its helpers run. Mocks
        # do not run in that scope chain, hence a check on the source.
        $file = Join-Path $script:projectRoot 'scripts\Kraang\Public\Sync-KraangSource.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $assignment = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                    $node.Left.Extent.Text -eq '$ProgressPreference'
                }, $true))
        $assignment.Count | Should -Be 1
        $assignment[0].Right.Extent.Text | Should -Be "'SilentlyContinue'"
    }

    It 'returns a failed result and keeps completed downloads when a download keeps failing' {
        # The third distinct file always fails (retries included), whatever
        # order the files are processed in.
        $global:KraangSyncTestSeen = @{}
        Mock Invoke-WebRequest -ModuleName Kraang {
            if (-not $global:KraangSyncTestSeen.ContainsKey($OutFile)) { $global:KraangSyncTestSeen[$OutFile] = $global:KraangSyncTestSeen.Count + 1 }
            if ($global:KraangSyncTestSeen[$OutFile] -eq 3) { throw 'network down' }
            Set-Content -Path $OutFile -Value 'content'
        }
        try {
            $result = Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo
        }
        finally { Remove-Variable -Name KraangSyncTestSeen -Scope Global -ErrorAction SilentlyContinue }

        $result.Status | Should -Be 'failed'
        $result.Error | Should -BeLike '*network down*'
        (Read-TestState -Path $script:statePath).Count | Should -Be 2 -Because 'the two files downloaded before the failure must be kept'
        Should -Invoke Start-Sleep -ModuleName Kraang -Times 3 -Exactly -Because 'a network error is retried before giving up'
        Get-Content -Path $script:report -Raw | Should -Match '- FAILED: .*network down'
    }

    It 'deletes files removed upstream, prunes empty folders, and drops them from the state' {
        InModuleScope Kraang -Parameters @{ Path = $script:statePath } {
            param($Path)
            Write-SyncState -Path $Path -State @{ 'a.md' = '1'; 'sub/b.md' = '2'; 'c.md' = '3'; 'old.md' = '9'; 'gone/deep/x.md' = '8' }
        }
        $areaRoot = Join-Path $script:repo 'raw\articles\area'
        $oldFile = Join-Path $areaRoot 'old.md'
        $deepFile = Join-Path $areaRoot 'gone\deep\x.md'
        New-Item -ItemType File -Path $oldFile, $deepFile -Force | Out-Null

        $result = Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo

        $result.Removed | Should -Be 2
        Test-Path $oldFile | Should -BeFalse
        Test-Path (Join-Path $areaRoot 'gone') | Should -BeFalse -Because 'emptied folders are pruned'
        Test-Path $areaRoot | Should -BeTrue -Because 'pruning stops at the area root'
        (Read-TestState -Path $script:statePath).ContainsKey('old.md') | Should -BeFalse
        Should -Invoke Invoke-WebRequest -ModuleName Kraang -Times 0
    }

    It 'honors absolute RawRoot and StateRoot paths' {
        $rawRoot = Join-Path $TestDrive 'elsewhere\raw'
        $stateRoot = Join-Path $TestDrive 'elsewhere\state'
        $repo = Initialize-TestRepository -RawRoot $rawRoot -StateRoot $stateRoot

        Sync-KraangSource -ServiceArea 'area' -RepoRoot $repo | Out-Null

        Test-Path (Join-Path $rawRoot 'area\a.md') | Should -BeTrue
        Test-Path (Join-Path $stateRoot 'area.json') | Should -BeTrue
    }

    It 'changes nothing on disk except the report with -DryRun' {
        Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo -DryRun | Out-Null
        Should -Invoke Invoke-WebRequest -ModuleName Kraang -Times 0
        Test-Path $script:statePath | Should -BeFalse
        Get-Content -Path $script:report -Raw | Should -Match '- added:   a\.md'
    }

    It 'lists the wiki pages citing changed files in the report and counts them' {
        $page = Join-Path $script:repo 'wiki\concepts\thing.md'
        New-Item -ItemType Directory -Path (Split-Path $page -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($page, "# Thing`n`nSee [A](qmd://raw/articles/area/a.md).`n")

        $result = Sync-KraangSource -ServiceArea 'area' -RepoRoot $script:repo -DryRun

        $result.WikiPages | Should -Be 1
        $report = Get-Content -Path $script:report -Raw
        $report | Should -Match '### Wiki pages to review'
        $report | Should -Match '- concepts/thing\.md'
        $report | Should -Match '- added: a\.md \(cited on line 3\)'
    }

    It 'syncs the remaining areas when one fails (-All), in name order' {
        $repo = Initialize-TestRepository -Sources @"
@{
        'area-bad'  = @{ Repo = 'owner/bad'; Branch = 'main'; PathPrefix = 'docs/' }
        'area-good' = @{ Repo = 'owner/good'; Branch = 'main'; PathPrefix = 'docs/' }
    }
"@
        Mock Get-PrefixSubtreeBlob -ModuleName Kraang {
            if ($Repo -eq 'owner/bad') { throw 'bad prefix' }
            @([pscustomobject]@{ path = 'a.md'; sha = '1' })
        }

        $results = @(Sync-KraangSource -All -RepoRoot $repo)

        @($results | ForEach-Object { $_.Area }) | Should -Be @('area-bad', 'area-good')
        @($results | ForEach-Object { $_.Status }) | Should -Be @('failed', 'ok')
        Test-Path (Join-Path $repo 'raw\articles\area-good\a.md') | Should -BeTrue -Because 'area-good runs after area-bad fails'
        Get-Content -Path (Join-Path $repo 'pending-changes.md') -Raw | Should -Match '- FAILED: bad prefix'
    }

    It 'rejects <Case> before any network call or report write' -ForEach @(
        @{ Case = 'an unknown service area'; Config = $null; Expected = '*Unknown service area*' }
        @{ Case = 'a config file containing code'; Config = "@{ Sources = @{}; X = `$(Get-Date) }"; Expected = '*not a data-only file*' }
    ) {
        if ($Config) { [System.IO.File]::WriteAllText((Join-Path $script:repo 'kraang.config.psd1'), $Config) }
        { Sync-KraangSource -ServiceArea 'no-such-area' -RepoRoot $script:repo } | Should -Throw $Expected
        Should -Invoke Get-BranchHead -ModuleName Kraang -Times 0
        Test-Path $script:report | Should -BeFalse
    }
}

Describe 'Sync-KraangRaw.ps1 wrapper' {
    BeforeEach {
        Mock Write-Host {}
        Mock Out-Host {}
    }

    It 'passes its parameters and the repository root to Sync-KraangSource' {
        Mock Sync-KraangSource { [pscustomobject]@{ Area = 'entra'; Added = 0; Changed = 0; Removed = 0; WikiPages = 0; Status = 'ok'; Error = $null } }
        & $script:syncPs1 -ServiceArea 'entra' -DryRun
        Should -Invoke Sync-KraangSource -Times 1 -Exactly -ParameterFilter {
            $ServiceArea -eq 'entra' -and $DryRun -and $RepoRoot -eq $script:projectRoot
        }
    }

    It 'fails with the list of failed areas' {
        Mock Sync-KraangSource {
            [pscustomobject]@{ Area = 'good'; Added = 1; Changed = 0; Removed = 0; WikiPages = 0; Status = 'ok'; Error = $null }
            [pscustomobject]@{ Area = 'bad'; Added = $null; Changed = $null; Removed = $null; WikiPages = $null; Status = 'failed'; Error = 'boom' }
        }
        { & $script:syncPs1 -All } | Should -Throw '*Sync failed for 1 area(s): bad*'
    }
}
