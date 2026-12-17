function Resolve-QmdInvocation {
    <#
    .SYNOPSIS
        Resolves how to launch qmd on this machine.

    .DESCRIPTION
        Returns a hashtable with FilePath and ArgumentPrefix describing how to
        launch qmd, e.g. @{ FilePath = 'node.exe'; ArgumentPrefix = @('C:\...\qmd\dist\cli.js') }.
        Prefers invoking `node <qmd-entry-point>` directly (the npm shim is
        broken on native Windows) and falls back to a qmd command on PATH.
        Throws a setup hint when neither Node.js+qmd nor a qmd shim is found.

        The result is cached for the session: resolving runs `npm root -g`,
        which costs over a second per call. The cache is discarded when the
        cached executable or entry point no longer exists (e.g. after a
        Node.js or qmd reinstall).

    .OUTPUTS
        [hashtable] FilePath (string) and ArgumentPrefix (string[]).
    #>
    [CmdletBinding()]
    param()

    if ($script:QmdInvocation) {
        $cachedPaths = @($script:QmdInvocation.FilePath) + @($script:QmdInvocation.ArgumentPrefix)
        if (@($cachedPaths | Where-Object { -not (Test-Path -LiteralPath $_) }).Count -eq 0) {
            return $script:QmdInvocation
        }
        $script:QmdInvocation = $null
    }
    $script:QmdInvocation = Find-QmdInvocation
    return $script:QmdInvocation
}
