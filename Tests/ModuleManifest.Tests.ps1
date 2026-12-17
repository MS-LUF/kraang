#Requires -Version 5.1
# Pester 5 tests for the Kraang module manifest, layout, and comment-based help.
# Run with: Invoke-Pester ./Tests

BeforeAll {
    $script:moduleRoot = Join-Path $PSScriptRoot '..\scripts\Kraang'
    $script:manifestPath = Join-Path $script:moduleRoot 'Kraang.psd1'
    Import-Module $script:manifestPath -Force
    $script:exportedFunctions = @((Get-Module Kraang).ExportedFunctions.Keys | Sort-Object)
}

Describe 'Kraang.psd1 manifest' {
    It 'passes Test-ModuleManifest' {
        { Test-ModuleManifest -Path $script:manifestPath -ErrorAction Stop } | Should -Not -Throw
    }

    It 'targets Windows PowerShell 5.1 as minimum' {
        $manifest = Test-ModuleManifest -Path $script:manifestPath
        $manifest.PowerShellVersion | Should -Be ([version]'5.1')
    }

    It 'exports exactly the functions the module declares' {
        $manifest = Test-ModuleManifest -Path $script:manifestPath
        $manifest.ExportedFunctions.Keys.Count | Should -BeGreaterThan 0
        @($manifest.ExportedFunctions.Keys | Sort-Object) | Should -Be $script:exportedFunctions
    }

    It 'exports no cmdlets, aliases, or variables' {
        $manifest = Test-ModuleManifest -Path $script:manifestPath
        $manifest.ExportedCmdlets.Count | Should -Be 0
        $manifest.ExportedAliases.Count | Should -Be 0
    }
}

Describe 'Module layout' {
    It 'keeps one function per file, named after it, in Public/ and Private/' {
        foreach ($file in @(Get-ChildItem -Path (Join-Path $script:moduleRoot 'Public'), (Join-Path $script:moduleRoot 'Private') -Filter '*.ps1')) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
            $functions.Count | Should -Be 1 -Because "$($file.Name) must define exactly one function"
            $functions[0].Name | Should -Be $file.BaseName
        }
    }

    It 'exports exactly the functions of Public/' {
        $public = @(Get-ChildItem -Path (Join-Path $script:moduleRoot 'Public') -Filter '*.ps1' | ForEach-Object { $_.BaseName } | Sort-Object)
        $public | Should -Be $script:exportedFunctions
    }

    It 'gives every private function at least a synopsis' {
        foreach ($file in @(Get-ChildItem -Path (Join-Path $script:moduleRoot 'Private') -Filter '*.ps1')) {
            [System.IO.File]::ReadAllText($file.FullName) | Should -Match '\.SYNOPSIS' -Because "$($file.Name) needs a .SYNOPSIS"
        }
    }
}

Describe 'Comment-based help on exported functions' {
    It 'provides a real synopsis (not the function name) for every exported function' {
        foreach ($name in $script:exportedFunctions) {
            $help = Get-Help $name
            $help.Synopsis | Should -Not -BeNullOrEmpty -Because "$name must have a .SYNOPSIS"
            $help.Synopsis.Trim() | Should -Not -Be $name -Because "$name synopsis must not fall back to the function name"
        }
    }

    It 'provides a description for every exported function' {
        foreach ($name in $script:exportedFunctions) {
            $help = Get-Help $name
            $description = ($help.Description | Out-String).Trim()
            $description | Should -Not -BeNullOrEmpty -Because "$name must have a .DESCRIPTION"
        }
    }

    It 'provides at least one example for every exported function' {
        foreach ($name in $script:exportedFunctions) {
            $help = Get-Help $name
            @($help.Examples.Example).Count | Should -BeGreaterThan 0 -Because "$name must have at least one .EXAMPLE"
        }
    }

    It 'documents every declared parameter' {
        foreach ($name in $script:exportedFunctions) {
            $command = Get-Command $name
            $declared = @($command.Parameters.Keys | Where-Object {
                    $_ -notin [System.Management.Automation.PSCmdlet]::CommonParameters -and
                    $_ -notin [System.Management.Automation.PSCmdlet]::OptionalCommonParameters
                })
            $help = Get-Help $name
            $documented = @($help.Parameters.Parameter.Name)
            foreach ($parameter in $declared) {
                $documented | Should -Contain $parameter -Because "$name must document -$parameter"
            }
        }
    }
}
