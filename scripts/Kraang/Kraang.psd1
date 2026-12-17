@{
    # Module manifest for Kraang - see Kraang.psm1 (loader), Public/ and Private/.
    RootModule        = 'Kraang.psm1'
    ModuleVersion     = '2.3.0'
    GUID              = 'ae4f2cbf-20d3-44e1-9a8b-0594bac26246'
    Author            = 'Kraang project'
    CompanyName       = 'Kraang'
    Copyright         = '(c) 2026 Lucas CUEFF. Licensed under the Artistic License 2.0.'
    Description       = 'Kraang knowledge base: upstream documentation sync, search over the qmd engine with object output and frontmatter filters, wiki validation with the public/private guard, and the interactive shell. Windows-native, compatible with Windows PowerShell 5.1 and PowerShell 7.'
    PowerShellVersion = '5.1'

    FormatsToProcess  = @('Kraang.Format.ps1xml')

    FunctionsToExport = @(
        'Get-KraangConfig'
        'Get-KraangDocument'
        'Get-KraangIndexStatus'
        'Get-KraangWikiReference'
        'Initialize-KraangIndex'
        'Invoke-KraangQuery'
        'Publish-KraangWiki'
        'Resolve-KraangPath'
        'Search-Kraang'
        'Start-KraangShell'
        'Sync-KraangSource'
        'Test-KraangSource'
        'Test-KraangWiki'
        'Update-KraangIndex'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData       = @{
        PSData = @{
            Tags         = @('kraang', 'qmd', 'search', 'knowledge-base', 'windows')
            ProjectUri   = 'https://github.com/MS-LUF/kraang'
            LicenseUri   = 'https://opensource.org/license/artistic-2-0'
            ReleaseNotes = '2.3.0: licensed under the Artistic License 2.0 (LICENSE); sync records each area''s snapshot (upstream commit, status) in <area>.lock.json; Publish-KraangWiki publishes NOTICE.md as notice.md; Test-KraangSource rejects area names ending in .lock. 2.2.0: Test-KraangSource checks every configured source offline (types, required keys, paths, structured records against their schema); Invoke-KraangCheck.ps1 runs it as the sources gate. 2.1.0: Publish-KraangWiki builds the Azure DevOps code wiki copy (qmd:// citations to Learn/GitHub URLs, wiki links to relative links); typed sources (Type GitHub, Folder, PlatyPS, Structured) with schema-validated structured records rendered as wiki pages; private areas from kraang.private.config.psd1 write only to the private repository. 2.0.0: module renamed from Kraang.Qmd to Kraang (scripts/Kraang, Public/ and Private/ function files); sync logic moved in as Sync-KraangSource (Sync-KraangRaw.ps1 is now a wrapper); Invoke-KraangQuery and Search-Kraang return Kraang.SearchResult objects (default table view) with -Limit, -Type, and -Service filters on page frontmatter; Get-KraangDocument accepts pipeline input; engine calls go through one backend seam. 1.3.0: Get-KraangWikiReference and Test-KraangWiki (wiki validation and public/private guard). 1.2.0: query text passed after -- (dash-prefixed queries); Start-KraangShell gains the all collection and always restores the console encoding. 1.1.0: Get-KraangConfig (-Path, rejects config files containing code) and Resolve-KraangPath exported for the sync script; qmd location cached per session. 1.0.1: init no longer fails on qmd stderr under PS 5.1; absolute config paths honored; contexts set for private collections. 1.0.0: initial manifest.'
        }
    }
}
