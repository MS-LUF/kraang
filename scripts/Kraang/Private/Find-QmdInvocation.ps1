function Find-QmdInvocation {
    <#
    .SYNOPSIS
        Locates qmd without caching; called by Resolve-QmdInvocation.

    .OUTPUTS
        [hashtable] FilePath (string) and ArgumentPrefix (string[]).
    #>
    [CmdletBinding()]
    param()

    $node = Get-Command node -ErrorAction SilentlyContinue
    if ($node) {
        $npm = Get-Command npm -ErrorAction SilentlyContinue
        if ($npm) {
            $npmRoot = (& npm root -g 2>$null)
            if ($npmRoot) {
                $pkgJson = Join-Path ($npmRoot.Trim()) '@tobilu\qmd\package.json'
                if (Test-Path $pkgJson) {
                    $pkg = Get-Content -Path $pkgJson -Raw | ConvertFrom-Json
                    $bin = $pkg.bin
                    $binPath = $null
                    if ($bin -is [string]) { $binPath = $bin }
                    elseif ($bin.PSObject.Properties['qmd']) { $binPath = $bin.qmd }
                    if ($binPath) {
                        $entry = Join-Path (Split-Path $pkgJson -Parent) ($binPath -replace '/', '\')
                        if (Test-Path $entry) {
                            return @{ FilePath = $node.Source; ArgumentPrefix = @($entry) }
                        }
                    }
                }
            }
        }
    }

    $shim = Get-Command qmd, qmd.cmd -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($shim) {
        return @{ FilePath = $shim.Source; ArgumentPrefix = @() }
    }

    throw ('qmd not found. Install Node.js 18+ (winget install OpenJS.NodeJS.LTS), ' +
           'then install qmd as described in HOWTO.md, section 1.2 (npm install -g @tobilu/qmd with --allow-scripts).')
}
