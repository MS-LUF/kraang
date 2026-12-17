function Start-KraangShell {
    <#
    .SYNOPSIS
        Starts the interactive Kraang shell (REPL mode).

    .DESCRIPTION
        Coding-agent-style console: banner, prompt, slash commands. Free text
        runs an implicit /query. Command errors never terminate the session.
        Ctrl+C ends the session; the console output encoding is restored on
        every exit path. See docs/cli-spec.md for the full specification.

    .PARAMETER Collection
        Initial session collection: wiki (default), raw, wiki-private,
        raw-private, or all (no collection filter). Can be changed at runtime
        with /collection.

    .EXAMPLE
        Start-KraangShell

    .EXAMPLE
        Start-KraangShell -Collection all
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'Interactive shell UI; Write-Host is the intended output channel for banner, prompt messages, and colors.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Start- verb false positive: the function runs a read-eval-print loop, it does not change system state.')]
    param(
        [ValidateSet('wiki', 'raw', 'wiki-private', 'raw-private', 'all')]
        [string]$Collection = 'wiki'
    )

    $previousOutputEncoding = [Console]::OutputEncoding
    try {
        # qmd emits UTF-8; decode native output as UTF-8 for the session so
        # non-ASCII characters (e.g. em-dash) do not render as OEM garbage.
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8

        $bannerPath = Join-Path $script:KraangRepoRoot 'scripts\assets\ascii-art_small.txt'
        if (Test-Path $bannerPath) {
            Write-Host (Get-Content -Path $bannerPath -Raw)
        }
        Write-Host 'I am Kraang, coming from the OPS Dimension to help you mastering your operations' -ForegroundColor Cyan
        Write-Host 'Type /help for commands, /exit to quit. Free text runs a query.'
        Write-Host ''

        $session = @{
            Collection = $Collection
            LastResult = $null
        }
        $validCollections = @('wiki', 'raw', 'wiki-private', 'raw-private', 'all')

        $helpText = @'
Commands:
  /query <text>        Hybrid search (BM25 + vector + LLM reranking)
  /search <text>       Fast keyword search, no LLM
  /get <path|n>        Show a document, e.g. /get wiki/entities/microsoft-entra.md,
                       or /get 2 for result [2] of the last query or search
  /collection [name]   Show or switch the current collection
                       (wiki, raw, wiki-private, raw-private, all)
  /update              Re-index and re-embed
  /status              Index health
  /init                First-time qmd collection setup
  /last                Reprint the last query or search result
  /help                This help
  /exit                Quit (also: exit, quit, Ctrl+Z+Enter, Ctrl+C)
'@

        $running = $true
        while ($running) {
            try {
                $line = Read-Host -Prompt "kraang [$($session.Collection)]"
            }
            catch {
                # The host cannot prompt (e.g. non-interactive host). Ending
                # the session avoids spinning on a prompt that always fails.
                Write-Host "error: cannot read input: $($_.Exception.Message)" -ForegroundColor Red
                break
            }
            if ($null -eq $line) { break }  # end of input (Ctrl+Z+Enter)
            $line = $line.Trim()
            if ($line.Length -eq 0) { continue }

            $command = 'query'
            $argument = $line
            if ($line.StartsWith('/')) {
                $parts = $line.Substring(1) -split '\s+', 2
                $command = $parts[0].ToLowerInvariant()
                $argument = ''
                if ($parts.Count -gt 1) { $argument = $parts[1].Trim() }
            }
            elseif ($line -match '^(exit|quit)$') {
                break
            }

            # 'all' means no collection filter.
            $scope = @{}
            if ($session.Collection -ne 'all') { $scope['Collection'] = $session.Collection }

            try {
                switch ($command) {
                    'query' {
                        if (-not $argument) { Write-Host 'usage: /query <text>'; break }
                        $session.LastResult = @(Invoke-KraangQuery -Query $argument @scope)
                        Format-KraangSearchResult -Result $session.LastResult | ForEach-Object { Write-Host $_ }
                    }
                    'search' {
                        if (-not $argument) { Write-Host 'usage: /search <text>'; break }
                        $session.LastResult = @(Search-Kraang -Query $argument @scope)
                        Format-KraangSearchResult -Result $session.LastResult | ForEach-Object { Write-Host $_ }
                    }
                    'get' {
                        if (-not $argument) { Write-Host 'usage: /get <path|n>'; break }
                        if ($argument -match '^\d+$') {
                            $index = [int]$argument
                            if ($null -eq $session.LastResult -or $index -lt 1 -or $index -gt $session.LastResult.Count) {
                                Write-Host "no result [$index] - run /query or /search first" -ForegroundColor Red
                                break
                            }
                            $argument = $session.LastResult[$index - 1].Path
                        }
                        Get-KraangDocument -Path $argument
                    }
                    'collection' {
                        if (-not $argument) {
                            Write-Host "current collection: $($session.Collection)"
                            break
                        }
                        if ($validCollections -notcontains $argument) {
                            Write-Host "unknown collection '$argument' - valid: $($validCollections -join ', ')" -ForegroundColor Red
                            break
                        }
                        $session.Collection = $argument
                        Write-Host "collection set to '$argument'"
                    }
                    'update' { Update-KraangIndex }
                    'status' { Get-KraangIndexStatus }
                    'init'   { Initialize-KraangIndex }
                    'last' {
                        if ($null -eq $session.LastResult) { Write-Host 'no previous query or search result' }
                        else { Format-KraangSearchResult -Result $session.LastResult | ForEach-Object { Write-Host $_ } }
                    }
                    'help' { Write-Host $helpText }
                    'exit' { $running = $false }
                    default { Write-Host "unknown command: /$command (try /help)" -ForegroundColor Red }
                }
            }
            catch {
                Write-Host "error: $($_.Exception.Message)" -ForegroundColor Red
            }
        }
    }
    finally {
        # Runs on /exit, end of input, and Ctrl+C (pipeline stop) alike.
        Write-Host 'Kraang out. The OPS Dimension awaits your return.'
        [Console]::OutputEncoding = $previousOutputEncoding
    }
}
