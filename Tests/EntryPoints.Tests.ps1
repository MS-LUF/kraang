#Requires -Version 5.1
# Pester 5 contract tests for the kraang entry-point scripts.
# Run with: Invoke-Pester ./Tests

BeforeAll {
    $script:scriptsDir = Join-Path $PSScriptRoot '..\scripts'
    $script:kraangPs1 = Join-Path $script:scriptsDir 'kraang.ps1'
    $script:kraangCliPs1 = Join-Path $script:scriptsDir 'kraang-cli.ps1'
    $script:syncPs1 = Join-Path $script:scriptsDir 'Sync-KraangRaw.ps1'

    function Get-ValidateSet {
        param(
            [Parameter(Mandatory = $true)][System.Management.Automation.CommandInfo]$Command,
            [Parameter(Mandatory = $true)][string]$ParameterName
        )
        $attribute = $Command.Parameters[$ParameterName].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
            Select-Object -First 1
        return $attribute.ValidValues
    }
}

Describe 'kraang.ps1' {
    It 'exposes exactly the documented commands' {
        $values = Get-ValidateSet -Command (Get-Command $script:kraangPs1) -ParameterName 'Command'
        $values | Should -Be @('query', 'search', 'get', 'update', 'status', 'init')
    }

    It 'limits -Collection to the four known collections' {
        $values = Get-ValidateSet -Command (Get-Command $script:kraangPs1) -ParameterName 'Collection'
        $values | Should -Be @('wiki', 'raw', 'wiki-private', 'raw-private')
    }

    It 'exposes the search options of the module (-Limit, -Type, -Service)' {
        $command = Get-Command $script:kraangPs1
        foreach ($name in @('Limit', 'Type', 'Service')) { $command.Parameters.Keys | Should -Contain $name }
        Get-ValidateSet -Command $command -ParameterName 'Type' | Should -Be @('entity', 'concept', 'comparison', 'pattern', 'source-summary')
    }

    It 'exposes -SkipEmbed for update and init' {
        (Get-Command $script:kraangPs1).Parameters.Keys | Should -Contain 'SkipEmbed'
    }

    It 'rejects an unknown command at parameter binding time' {
        { & $script:kraangPs1 -Command 'bogus' } | Should -Throw
    }
}

Describe 'kraang-cli.ps1' {
    It 'limits -Collection to the four known collections plus all' {
        $values = Get-ValidateSet -Command (Get-Command $script:kraangCliPs1) -ParameterName 'Collection'
        $values | Should -Be @('wiki', 'raw', 'wiki-private', 'raw-private', 'all')
    }
}

Describe 'Sync-KraangRaw.ps1' {
    It 'requires ServiceArea or -All (two parameter sets)' {
        $command = Get-Command $script:syncPs1
        $command.ParameterSets.Name | Should -Contain 'Single'
        $command.ParameterSets.Name | Should -Contain 'All'
    }

    It 'exposes -DryRun and -ConfigPath' {
        $command = Get-Command $script:syncPs1
        $command.Parameters.Keys | Should -Contain 'DryRun'
        $command.Parameters.Keys | Should -Contain 'ConfigPath'
    }

    It 'rejects an unknown service area before any network call' {
        { & $script:syncPs1 -ServiceArea 'no-such-area' } | Should -Throw '*Unknown service area*'
    }

    It 'rejects a missing config file' {
        { & $script:syncPs1 -ServiceArea 'entra' -ConfigPath 'no-such-config.psd1' } |
            Should -Throw '*Config file not found*'
    }
}
