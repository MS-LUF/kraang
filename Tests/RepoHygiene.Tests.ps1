#Requires -Version 5.1
# Repository hygiene gates: encoding, syntax, required assets.
# Run with: Invoke-Pester ./Tests

BeforeAll {
    $script:repoRoot = Split-Path $PSScriptRoot -Parent
    $script:psFiles = @()
    foreach ($dir in @('scripts', 'Tests', 'tools')) {
        $path = Join-Path $script:repoRoot $dir
        if (Test-Path $path) {
            $script:psFiles += Get-ChildItem -Path $path -Recurse -File |
                Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' }
        }
    }
    $script:psFiles += Get-ChildItem -Path $script:repoRoot -File -Filter '*.psd1'
}

Describe 'PowerShell file hygiene' {
    It 'keeps every .ps1/.psm1/.psd1 pure ASCII or UTF-8 with BOM (AGENTS.md rule)' {
        $offenders = @()
        foreach ($file in $script:psFiles) {
            $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
            $hasBom = $bytes.Length -ge 3 -and
                $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
            if (-not $hasBom) {
                $nonAscii = @($bytes | Where-Object { $_ -gt 127 } | Select-Object -First 1)
                if ($nonAscii.Count -gt 0) { $offenders += $file.FullName }
            }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It 'parses every script without syntax errors' {
        $failures = @()
        foreach ($file in $script:psFiles) {
            if ($file.Extension -eq '.psd1') { continue }
            $tokens = $null
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName, [ref]$tokens, [ref]$errors)
            if ($errors -and $errors.Count -gt 0) { $failures += $file.FullName }
        }
        $failures | Should -BeNullOrEmpty
    }
}

Describe 'Repository assets' {
    It 'ships the CLI banner' {
        Test-Path (Join-Path $script:repoRoot 'scripts\assets\ascii-art_small.txt') |
            Should -BeTrue
    }

    It 'has a kraang.config.psd1 that loads as a hashtable' {
        $configPath = Join-Path $script:repoRoot 'kraang.config.psd1'
        $data = & ([scriptblock]::Create((Get-Content -Path $configPath -Raw)))
        $data | Should -BeOfType [hashtable]
    }
}
