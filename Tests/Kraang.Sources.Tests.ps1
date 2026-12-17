#Requires -Version 5.1
# Pester 5 tests for typed sources (backlog KB-4): Folder, PlatyPS and
# Structured sources, record validation and page rendering, and private
# areas declared in kraang.private.config.psd1. Sandbox repositories live
# in TestDrive; the real repositories are never written.
# Run with: Invoke-Pester ./Tests
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '',
    Justification = 'Pester mock and InModuleScope scriptblocks execute in the module session state; globals carry test state into them.')]
param()

BeforeAll {
    $script:projectRoot = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $script:projectRoot 'scripts\Kraang\Kraang.psd1') -Force

    function Write-TestFile {
        param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content)
        $directory = Split-Path $Path -Parent
        if (-not (Test-Path $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding $false))
    }

    # Sandbox: <root>\repo (public) and <root>\private (private repository).
    function Initialize-TestRepository {
        param([string]$Sources = '', [string]$PrivateConfig)
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $repo = Join-Path $root 'repo'
        Write-TestFile -Path (Join-Path $repo 'kraang.config.psd1') -Content @"
@{
    RawRoot         = 'raw/articles'
    WikiRoot        = 'wiki'
    StateRoot       = '.kraang/state'
    PrivateRepoRoot = '..\private'
    Collections     = @{ wiki = 'wiki'; raw = 'raw' }
    Sources         = @{
$Sources
    }
}
"@
        Write-TestFile -Path (Join-Path $repo 'wiki\index.md') -Content "# Index`n"
        New-Item -ItemType Directory -Path (Join-Path $root 'private\wiki') -Force | Out-Null
        if ($PrivateConfig) { Write-TestFile -Path (Join-Path $root 'private\kraang.private.config.psd1') -Content $PrivateConfig }
        return $repo
    }

    $script:schemaText = @'
    Schemas = @{
        jea = @{
            Title        = 'JEA role {Name}'
            PageFolder   = 'jea'
            PageType     = 'jea-role'
            ServiceField = 'Service'
            Order        = @('Name', 'Service', 'Tier')
            Fields       = @{
                Name     = @{ Required = $true; Pattern = '^[A-Za-z0-9-]+$' }
                Service  = @{ Required = $true }
                Tier     = @{ Type = 'int'; Required = $true }
                Elevated = @{ Type = 'bool'; Label = 'Elevated rights' }
                Commands = @{ Type = 'string[]'; Required = $true }
                Status   = @{ Values = @('active', 'deprecated') }
                Updated  = @{ Type = 'date' }
                Notes    = @{ Section = $true }
            }
        }
    }
'@
    $script:validRecord = @'
@{
    Name     = 'dns-operator'
    Service  = 'DNS'
    Tier     = 1
    Elevated = $false
    Commands = @('Restart-Service', 'Get-DnsServerZone')
    Updated  = '2026-12-09'
    Notes    = 'Restart DNS only.'
}
'@
}

Describe 'Folder sources' {
    BeforeEach {
        $script:repo = Initialize-TestRepository -Sources "        docs = @{ Type = 'Folder'; Path = '../notes'; IncludePattern = '^keep/' }"
        $script:notes = Join-Path (Split-Path $script:repo -Parent) 'notes'
        Write-TestFile -Path (Join-Path $script:notes 'keep\a.md') -Content 'A'
        Write-TestFile -Path (Join-Path $script:notes 'keep\sub\b.md') -Content 'B'
        Write-TestFile -Path (Join-Path $script:notes 'skip\c.md') -Content 'C'
        Write-TestFile -Path (Join-Path $script:notes 'keep\d.txt') -Content 'not markdown'
        Mock Write-Host -ModuleName Kraang { }
    }

    It 'copies the matching Markdown files and records SHA-256 hashes' {
        $result = Sync-KraangSource -ServiceArea docs -RepoRoot $script:repo
        $result.Status | Should -Be 'ok'
        $result.Added | Should -Be 2
        Get-Content (Join-Path $script:repo 'raw\articles\docs\keep\sub\b.md') | Should -Be 'B'
        Test-Path (Join-Path $script:repo 'raw\articles\docs\skip') | Should -BeFalse
        Test-Path (Join-Path $script:repo 'raw\articles\docs\keep\d.txt') | Should -BeFalse
        $state = [System.IO.File]::ReadAllText((Join-Path $script:repo '.kraang\state\docs.json'))
        $hash = (Get-FileHash -LiteralPath (Join-Path $script:notes 'keep\a.md') -Algorithm SHA256).Hash.ToLowerInvariant()
        $state | Should -Match ([regex]::Escape("`"keep/a.md`": `"$hash`""))
        $lock = [System.IO.File]::ReadAllText((Join-Path $script:repo '.kraang\state\docs.lock.json'))
        $lock | Should -Match '"Path": "\.\./notes"'
        $lock | Should -Match '"Type": "Folder"'
        $lock | Should -Not -Match 'Commit'
    }

    It 'updates changed files and deletes removed ones on the next sync' {
        Sync-KraangSource -ServiceArea docs -RepoRoot $script:repo | Out-Null
        Write-TestFile -Path (Join-Path $script:notes 'keep\a.md') -Content 'A2'
        Remove-Item (Join-Path $script:notes 'keep\sub') -Recurse -Force
        $result = Sync-KraangSource -ServiceArea docs -RepoRoot $script:repo
        $result.Changed | Should -Be 1
        $result.Removed | Should -Be 1
        Get-Content (Join-Path $script:repo 'raw\articles\docs\keep\a.md') | Should -Be 'A2'
        Test-Path (Join-Path $script:repo 'raw\articles\docs\keep\sub') | Should -BeFalse
        $report = [System.IO.File]::ReadAllText((Join-Path $script:repo 'pending-changes.md'))
        $report | Should -Match 'Upstream: folder .*notes'
    }

    It 'reports a missing folder as a failed area' {
        Remove-Item $script:notes -Recurse -Force
        $result = Sync-KraangSource -ServiceArea docs -RepoRoot $script:repo
        $result.Status | Should -Be 'failed'
        $result.Error | Should -Match 'folder not found'
    }

    It 'reports an unknown source type as a failed area' {
        $repo = Initialize-TestRepository -Sources "        odd = @{ Type = 'Ftp' }"
        $result = Sync-KraangSource -ServiceArea odd -RepoRoot $repo
        $result.Status | Should -Be 'failed'
        $result.Error | Should -Match "unknown Type 'Ftp'"
    }
}

Describe 'PlatyPS sources' {
    BeforeEach {
        $script:repo = Initialize-TestRepository -Sources "        helpers = @{ Type = 'PlatyPS'; Module = 'modules/Helpers/Helpers.psd1' }"
        Mock Write-Host -ModuleName Kraang { }
        Mock Invoke-KraangPlatyPS -ModuleName Kraang {
            $global:KraangTestPlatyFolder = $OutputFolder
            New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $OutputFolder 'Get-Thing.md'), '# Get-Thing')
            [System.IO.File]::WriteAllText((Join-Path $OutputFolder 'Helpers.md'), '# Helpers')
            'Helpers'
        }
    }
    AfterEach { Remove-Variable -Name KraangTestPlatyFolder -Scope Global -ErrorAction SilentlyContinue }

    It 'syncs the generated help and removes the temporary folder' {
        $result = Sync-KraangSource -ServiceArea helpers -RepoRoot $script:repo
        $result.Status | Should -Be 'ok'
        $result.Added | Should -Be 2
        Get-Content (Join-Path $script:repo 'raw\articles\helpers\Get-Thing.md') | Should -Be '# Get-Thing'
        Test-Path $global:KraangTestPlatyFolder | Should -BeFalse
        Should -Invoke Invoke-KraangPlatyPS -ModuleName Kraang -Times 1 -Exactly -ParameterFilter {
            $Module -eq 'modules/Helpers/Helpers.psd1' -and $OwnerRoot -eq $script:repo
        }
        [System.IO.File]::ReadAllText((Join-Path $script:repo 'pending-changes.md')) | Should -Match 'platyPS help of module Helpers'
    }

}

Describe 'Invoke-KraangPlatyPS' {
    It 'generates real help from comment-based help' -Skip:(-not (Get-Module -ListAvailable -Name platyPS)) {
        $moduleRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        Write-TestFile -Path (Join-Path $moduleRoot 'KraangDemo.psm1') -Content @'
function Get-KraangDemo {
    <#
    .SYNOPSIS
        Returns a demo value.
    .DESCRIPTION
        Demo function for the platyPS handler test.
    .PARAMETER Name
        A name.
    .EXAMPLE
        Get-KraangDemo -Name x
    #>
    [CmdletBinding()]
    param([string]$Name)
    $Name
}
Export-ModuleMember -Function Get-KraangDemo
'@
        $out = Join-Path $moduleRoot 'out'
        try {
            $name = InModuleScope Kraang -Parameters @{ Root = $moduleRoot; Out = $out } {
                param($Root, $Out)
                Invoke-KraangPlatyPS -Module 'KraangDemo.psm1' -OutputFolder $Out -OwnerRoot $Root
            }
            $name | Should -Be 'KraangDemo'
            [System.IO.File]::ReadAllText((Join-Path $out 'Get-KraangDemo.md')) | Should -Match 'Returns a demo value'
            Test-Path (Join-Path $out 'KraangDemo.md') | Should -BeTrue
        }
        finally { Remove-Module KraangDemo -ErrorAction SilentlyContinue }
    }
}

Describe 'Test-KraangRecord' {
    BeforeAll {
        $global:KraangTestSchema = @{ Fields = @{
                Name    = @{ Required = $true; Pattern = '^[a-z-]+$' }
                Tier    = @{ Type = 'int' }
                On      = @{ Type = 'bool' }
                Tags    = @{ Type = 'string[]'; Values = @('a', 'b') }
                Updated = @{ Type = 'date' }
            } }
    }
    AfterAll { Remove-Variable -Name KraangTestSchema -Scope Global -ErrorAction SilentlyContinue }

    It 'accepts a valid record' {
        InModuleScope Kraang {
            @(Test-KraangRecord -Record @{ Name = 'ok-name'; Tier = 2; On = $true; Tags = @('a', 'b'); Updated = '2026-01-31' } -Schema $global:KraangTestSchema).Count | Should -Be 0
            @(Test-KraangRecord -Record @{ Name = 'ok'; Tags = 'a' } -Schema $global:KraangTestSchema).Count | Should -Be 0
        }
    }

    It 'reports <Case>' -ForEach @(
        @{ Case = 'a missing required field'; Record = @{ Tier = 1 }; Expected = "missing required field 'Name'" }
        @{ Case = 'an empty required field'; Record = @{ Name = '' }; Expected = "missing required field 'Name'" }
        @{ Case = 'an unknown field'; Record = @{ Name = 'x'; Nmae = 'y' }; Expected = "unknown field 'Nmae'" }
        @{ Case = 'a pattern mismatch'; Record = @{ Name = 'Bad Name' }; Expected = "does not match" }
        @{ Case = 'a wrong int'; Record = @{ Name = 'x'; Tier = '1' }; Expected = "'Tier' must be an integer" }
        @{ Case = 'a wrong bool'; Record = @{ Name = 'x'; On = 'yes' }; Expected = "'On' must be" }
        @{ Case = 'a bad date'; Record = @{ Name = 'x'; Updated = '31/01/2026' }; Expected = 'yyyy-MM-dd' }
        @{ Case = 'a value outside the list'; Record = @{ Name = 'x'; Tags = @('a', 'c') }; Expected = "'c' is not one of a, b" }
    ) {
        InModuleScope Kraang -Parameters @{ Record = $Record; Expected = $Expected } {
            param($Record, $Expected)
            (@(Test-KraangRecord -Record $Record -Schema $global:KraangTestSchema) -join '; ') | Should -Match ([regex]::Escape($Expected))
        }
    }
}

Describe 'ConvertTo-KraangStructuredPage' {
    It 'renders frontmatter, title, table and sections in schema order' {
        $text = InModuleScope Kraang {
            $schema = @{
                Title = 'Role {Name}'; PageFolder = 'jea'; PageType = 'jea-role'; ServiceField = 'Service'; Order = @('Service', 'Name')
                Fields = @{
                    Name = @{}; Service = @{}; Tier = @{ Type = 'int' }; Admin = @{ Type = 'bool'; Label = 'Admin rights' }
                    Commands = @{ Type = 'string[]' }; Notes = @{ Section = $true }; Updated = @{ Type = 'date' }
                }
            }
            $record = @{ Name = 'dns-op'; Service = 'DNS: core'; Tier = 1; Admin = $false; Commands = @('A', 'B'); Notes = "Line 1`nLine 2"; Updated = '2026-12-09' }
            ConvertTo-KraangStructuredPage -Record $record -Schema $schema -SchemaName 'jea' -SourcePath 'data/jea/dns-op.psd1'
        }
        $text | Should -BeExactly ((@(
                '---', 'type: jea-role', 'service: "DNS: core"', 'status: active', 'sources:', '  - data/jea/dns-op.psd1',
                'updated: 2026-12-09', 'generated: true', '---', '', '# Role dns-op', '',
                '> Generated from `data/jea/dns-op.psd1` by Sync-KraangSource. Do not edit this page: edit the source file and sync.', '',
                '| Field | Value |', '|---|---|', '| Service | DNS: core |', '| Name | dns-op |', '| Admin rights | no |',
                '| Tier | 1 |', '| Updated | 2026-12-09 |', '',
                '## Commands', '', '- A', '- B', '', '## Notes', '', 'Line 1', 'Line 2'
            ) -join "`n") + "`n")
    }
}

Describe 'Structured sources' {
    BeforeEach {
        $script:repo = Initialize-TestRepository -Sources @"
        roles = @{ Type = 'Structured'; Path = 'data/jea'; Schema = 'jea' }
"@
        $config = Join-Path $script:repo 'kraang.config.psd1'
        Write-TestFile -Path $config -Content ([System.IO.File]::ReadAllText($config).Replace("    Sources         = @{", "$($script:schemaText)`n    Sources         = @{"))
        $script:data = Join-Path $script:repo 'data\jea'
        Write-TestFile -Path (Join-Path $script:data 'dns-operator.psd1') -Content $script:validRecord
        Write-TestFile -Path (Join-Path $script:repo 'wiki\jea\hand-written.md') -Content 'keep me'
        Mock Write-Host -ModuleName Kraang { }
    }

    It 'generates one page per record under the schema page folder' {
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo
        $result.Status | Should -Be 'ok'
        $result.Added | Should -Be 1
        $page = [System.IO.File]::ReadAllText((Join-Path $script:repo 'wiki\jea\dns-operator.md'))
        $page | Should -Match "(?m)^type: jea-role$"
        $page | Should -Match "(?m)^  - data/jea/dns-operator.psd1$"
        $page | Should -Match "(?m)^# JEA role dns-operator$"
        $page | Should -Match "(?m)^\| Elevated rights \| no \|$"
        $page | Should -Match "(?m)^- Get-DnsServerZone$"
        [System.IO.File]::ReadAllText((Join-Path $script:repo 'pending-changes.md')) | Should -Match 'added:   wiki/jea/dns-operator.md'
    }

    It 'records the source in the lock file' {
        Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo | Out-Null
        $lock = [System.IO.File]::ReadAllText((Join-Path $script:repo '.kraang\state\roles.lock.json'))
        $lock | Should -Match '"Schema": "jea"'
        $lock | Should -Match '"Type": "Structured"'
        $lock | Should -Match '"Files": "1"'
        $lock | Should -Match '"Status": "complete"'
    }

    It 'changes nothing when the records are unchanged' {
        Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo | Out-Null
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo
        ($result.Added + $result.Changed + $result.Removed) | Should -Be 0
    }

    It 'removes the page of a deleted record and never touches hand-written pages' {
        Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo | Out-Null
        Remove-Item (Join-Path $script:data 'dns-operator.psd1')
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo
        $result.Removed | Should -Be 1
        Test-Path (Join-Path $script:repo 'wiki\jea\dns-operator.md') | Should -BeFalse
        Get-Content (Join-Path $script:repo 'wiki\jea\hand-written.md') | Should -Be 'keep me'
    }

    It 'writes nothing when a record is invalid' {
        Write-TestFile -Path (Join-Path $script:data 'broken.psd1') -Content "@{ Name = 'Bad Name'; Service = 'DNS'; Tier = 'one'; Commands = @('x') }"
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo
        $result.Status | Should -Be 'failed'
        $result.Error | Should -Match 'broken.psd1: field ''Name'''
        $result.Error | Should -Match "'Tier' must be an integer"
        Test-Path (Join-Path $script:repo 'wiki\jea\dns-operator.md') | Should -BeFalse
    }

    It 'rejects a record containing code' {
        Write-TestFile -Path (Join-Path $script:data 'evil.psd1') -Content "@{ Name = (Get-Date) }"
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo
        $result.Status | Should -Be 'failed'
        $result.Error | Should -Match 'evil.psd1'
    }

    It 'reports an undefined schema' {
        $repo = Initialize-TestRepository -Sources "        roles = @{ Type = 'Structured'; Path = 'data'; Schema = 'nope' }"
        $result = Sync-KraangSource -ServiceArea roles -RepoRoot $repo
        $result.Error | Should -Match "schema 'nope' is not defined"
    }

    It 'writes the same bytes on Windows PowerShell 5.1 and PowerShell 7' {
        Sync-KraangSource -ServiceArea roles -RepoRoot $script:repo | Out-Null
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path $script:repo 'wiki\jea\dns-operator.md'))
        $bytes[0] | Should -Not -Be 0xEF -Because 'pages are written without BOM'
        [System.Text.Encoding]::UTF8.GetString($bytes) | Should -Not -Match "`r"
    }
}

Describe 'Private sources' {
    BeforeEach {
        $script:repo = Initialize-TestRepository -Sources "        'public-docs' = @{ Type = 'Folder'; Path = '../pubnotes' }" -PrivateConfig @"
@{
    Sources = @{
        'private-docs' = @{ Type = 'Folder'; Path = 'notes' }
        'jea-roles'    = @{ Type = 'Structured'; Path = 'data/jea'; Schema = 'jea' }
    }
$($script:schemaText)
}
"@
        $script:private = Join-Path (Split-Path $script:repo -Parent) 'private'
        Write-TestFile -Path (Join-Path $script:private 'notes\secret.md') -Content 'S'
        Write-TestFile -Path (Join-Path $script:private 'data\jea\dns-operator.psd1') -Content $script:validRecord
        Write-TestFile -Path (Join-Path (Split-Path $script:repo -Parent) 'pubnotes\p.md') -Content 'P'
        Mock Write-Host -ModuleName Kraang { }
    }

    It 'lists public and private areas together' {
        $results = @(Sync-KraangSource -All -RepoRoot $script:repo -DryRun)
        ($results.Area -join ',') | Should -Be 'jea-roles,private-docs,public-docs'
    }

    It 'writes private raw files, state, pages and report only in the private repository' {
        $results = @(Sync-KraangSource -ServiceArea private-docs -RepoRoot $script:repo) + @(Sync-KraangSource -ServiceArea jea-roles -RepoRoot $script:repo)
        @($results | Where-Object Status -ne 'ok').Count | Should -Be 0
        Get-Content (Join-Path $script:private 'raw\private-docs\secret.md') | Should -Be 'S'
        Test-Path (Join-Path $script:private '.kraang\state\private-docs.json') | Should -BeTrue
        Test-Path (Join-Path $script:private 'wiki\jea\dns-operator.md') | Should -BeTrue
        [System.IO.File]::ReadAllText((Join-Path $script:private 'pending-changes.md')) | Should -Match 'jea-roles'
        Test-Path (Join-Path $script:repo 'raw') | Should -BeFalse
        Test-Path (Join-Path $script:repo '.kraang') | Should -BeFalse
        Test-Path (Join-Path $script:repo 'wiki\jea') | Should -BeFalse
        Test-Path (Join-Path $script:repo 'pending-changes.md') | Should -BeFalse
    }

    It 'keeps the public and the private reports apart in a full sync' {
        Sync-KraangSource -All -RepoRoot $script:repo | Out-Null
        $public = [System.IO.File]::ReadAllText((Join-Path $script:repo 'pending-changes.md'))
        $public | Should -Match 'public-docs'
        $public | Should -Not -Match 'private-docs|jea-roles|secret'
        [System.IO.File]::ReadAllText((Join-Path $script:private 'pending-changes.md')) | Should -Not -Match 'public-docs'
    }

    It 'rejects an area defined in both configurations' {
        $repo = Initialize-TestRepository -Sources "        same = @{ Type = 'Folder'; Path = 'x' }" -PrivateConfig "@{ Sources = @{ same = @{ Type = 'Folder'; Path = 'y' } } }"
        { Sync-KraangSource -ServiceArea same -RepoRoot $repo } | Should -Throw '*defined in both*'
    }

    It 'ignores private areas when the private configuration is absent' {
        Remove-Item (Join-Path $script:private 'kraang.private.config.psd1')
        { Sync-KraangSource -ServiceArea private-docs -RepoRoot $script:repo } | Should -Throw "*Unknown service area 'private-docs'*"
    }
}

Describe 'Test-KraangSource' {
    It 'returns nothing when every source is valid' {
        $repo = Initialize-TestRepository -Sources @"
        'gh'   = @{ Repo = 'Owner/docs'; Branch = 'main'; PathPrefix = 'docs/'; IncludePattern = '^a' }
        'docs' = @{ Type = 'Folder'; Path = 'notes' }
"@ -PrivateConfig @"
@{
    Sources = @{ 'roles' = @{ Type = 'Structured'; Path = 'data/jea'; Schema = 'jea' } }
$($script:schemaText)
}
"@
        New-Item -ItemType Directory -Path (Join-Path $repo 'notes') -Force | Out-Null
        Write-TestFile -Path (Join-Path (Split-Path $repo -Parent) 'private\data\jea\dns-operator.psd1') -Content $script:validRecord
        @(Test-KraangSource -RepoRoot $repo).Count | Should -Be 0
        Test-Path (Join-Path (Split-Path $repo -Parent) 'private\wiki\jea') | Should -BeFalse -Because 'the check writes nothing'
    }

    It 'reports every invalid source without stopping at the first' {
        $repo = Initialize-TestRepository -Sources @"
        'no-type'  = @{ Type = 'Ftp' }
        'x.lock'   = @{ Type = 'Folder'; Path = '.' }
        'no-keys'  = @{ Repo = 'Owner/docs' }
        'bad-rx'   = @{ Repo = 'Owner/docs'; Branch = 'main'; PathPrefix = 'docs/'; IncludePattern = '(' }
        'no-dir'   = @{ Type = 'Folder'; Path = 'missing' }
        'no-mod'   = @{ Type = 'PlatyPS'; Module = 'src/Missing.psd1' }
        'by-name'  = @{ Type = 'PlatyPS'; Module = 'SomeModule' }
"@ -PrivateConfig @"
@{
    Sources = @{ 'roles' = @{ Type = 'Structured'; Path = 'data/jea'; Schema = 'jea' } }
$($script:schemaText)
}
"@
        Write-TestFile -Path (Join-Path (Split-Path $repo -Parent) 'private\data\jea\broken.psd1') -Content "@{ Name = 'x'; Service = 'DNS'; Tier = 'one'; Commands = @('a') }"
        $findings = @(Test-KraangSource -RepoRoot $repo)
        ($findings.Area | Sort-Object) -join ',' | Should -Be 'bad-rx,no-dir,no-keys,no-mod,no-type,roles,x.lock'
        ($findings | Where-Object Area -eq 'no-keys').Message | Should -Be 'GitHub source needs Branch, PathPrefix'
        ($findings | Where-Object Area -eq 'roles').Private | Should -BeTrue
        ($findings | Where-Object Area -eq 'roles').Message | Should -Match "broken.psd1: field 'Tier' must be an integer"
    }

    It 'reports a configuration that cannot be loaded' {
        $repo = Initialize-TestRepository -Sources "        'same' = @{ Type = 'Folder'; Path = 'x' }" -PrivateConfig "@{ Sources = @{ same = @{ Type = 'Folder'; Path = 'y' } } }"
        $finding = @(Test-KraangSource -RepoRoot $repo)
        $finding.Count | Should -Be 1
        $finding[0].Area | Should -Be '(configuration)'
        $finding[0].Message | Should -Match 'defined in both'
    }
}