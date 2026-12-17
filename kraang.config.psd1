# Kraang configuration.
# Loaded by scripts through a scriptblock-based loader (not
# Import-PowerShellDataFile, see AGENTS.md). All paths are relative to the
# repository root unless absolute.
@{
    # Local layout
    RawRoot   = 'raw/articles'
    WikiRoot  = 'wiki'
    StateRoot = '.kraang/state'

    # Sibling private repository (decision #2). Collections wiki-private and
    # raw-private are registered only if this path exists.
    PrivateRepoRoot = '..\kraang-private'

    # qmd collections: name -> path (relative to repo root or absolute).
    # Private collections are derived from PrivateRepoRoot at runtime.
    Collections = @{
        wiki = 'wiki'
        raw  = 'raw'
    }

    # Source routing table: service area -> upstream git repository.
    #   Repo        owner/name on GitHub
    #   Branch      branch to track
    #   PathPrefix  only blobs under this prefix are synced (trailing slash)
    #   LearnUrl    published-wiki URL of a synced file: {path} is the path
    #               inside the area without .md (Publish-KraangWiki); files
    #               of a source without it, and folders, link to GitHub
    #   LearnStripPrefix  optional prefix removed from {path}
    #   Type        source type: GitHub (default), Folder, PlatyPS, Structured
    #               (Folder/PlatyPS/Structured: see HOWTO.md, private sources)
    # Prefixes and patterns verified against the live upstream repositories.
    Sources = @{
        # PowerShell conceptual docs: about_* topics, best practices, tutorials
        'powershell-conceptual' = @{
            Repo       = 'MicrosoftDocs/PowerShell-Docs'
            Branch     = 'main'
            PathPrefix = 'reference/docs-conceptual/'
            LearnUrl   = 'https://learn.microsoft.com/powershell/scripting/{path}'
        }
        # PowerShell cmdlet reference, Windows PowerShell 5.1
        'powershell-reference-5.1' = @{
            Repo       = 'MicrosoftDocs/PowerShell-Docs'
            Branch     = 'main'
            PathPrefix = 'reference/5.1/'
            LearnUrl   = 'https://learn.microsoft.com/powershell/module/{path}?view=powershell-5.1'
        }
        # PowerShell cmdlet reference, PowerShell 7.x (adjust folder as versions roll)
        'powershell-reference-7' = @{
            Repo       = 'MicrosoftDocs/PowerShell-Docs'
            Branch     = 'main'
            PathPrefix = 'reference/7.5/'
            LearnUrl   = 'https://learn.microsoft.com/powershell/module/{path}?view=powershell-7.5'
        }
        # Microsoft Entra - includes identity-platform, which hosts the MSAL
        # conceptual documentation (msal-*.md articles)
        'entra' = @{
            Repo       = 'MicrosoftDocs/entra-docs'
            Branch     = 'main'
            PathPrefix = 'docs/'
            LearnUrl   = 'https://learn.microsoft.com/entra/{path}'
        }
        # Windows Server - includes AD DS, AD CS, AD FS, and Windows Event
        # Collection / Event Forwarding administration content
        'windows-server' = @{
            Repo       = 'MicrosoftDocs/windowsserverdocs'
            Branch     = 'main'
            PathPrefix = 'WindowsServerDocs/'
            LearnUrl   = 'https://learn.microsoft.com/windows-server/{path}'
        }
        # Windows Server troubleshooting (learn.microsoft.com/troubleshoot/
        # tree): event IDs, error codes, resolution procedures. Separate repo
        # from the conceptual docs above.
        'windows-server-troubleshoot' = @{
            Repo       = 'MicrosoftDocs/SupportArticles-docs'
            Branch     = 'main'
            PathPrefix = 'support/windows-server/'
            LearnUrl   = 'https://learn.microsoft.com/troubleshoot/windows-server/{path}'
        }
        # Microsoft Graph conceptual documentation - scoped to Entra-related
        # content only (decision #3): identity, applications, groups, auth,
        # permissions, identity governance, and the Azure AD Graph migration
        # series. Microsoft 365 workloads (Teams, Outlook, OneDrive, SharePoint,
        # etc.) are excluded via IncludePattern.
        'ms-graph-concepts' = @{
            Repo       = 'microsoftgraph/microsoft-graph-docs-contrib'
            Branch     = 'main'
            PathPrefix = 'concepts/'
            LearnUrl   = 'https://learn.microsoft.com/graph/{path}'
            IncludePattern = ('^(aad-|accessreviews|app-authorization\.md|app-registration\.md' +
                '|application-(proxy|rollkey|saml)|applications-|auth(-|/)|authenticationmethods' +
                '|azuread-users|best-practices-graph-permission|custom-security-attributes' +
                '|delta-query-(overview|users|groups)|extensibility-|group-directory-settings' +
                '|group-set-options|how-to-claims-customization|how-to-pim|identity-governance' +
                '|identity-network-access|identitygovernance-|migrate-azure-ad-graph|overview\.md' +
                '|permissions|resolve-auth-errors|synchronization-configure|traverse-the-graph' +
                '|tutorial-(access-package|accessreviews|applications-basics|assign-azureadroles' +
                '|entra|lifecycle-workflows|riskdetection)|use-postman-with-|utcm-entra)')
        }
        # Microsoft Graph API reference - Entra-scoped only (decision #3):
        # v1.0 resources/ + api/ pages for identity/directory content (users,
        # groups, devices, apps/servicePrincipals, auth methods, conditional
        # access, identity protection/governance, RBAC/PIM, sync/provisioning,
        # sign-in/audit logs, cross-tenant/MTO, GDAP). Excludes Intune,
        # security (Defender), and M365 workloads (Teams, mail, sites...),
        # plus beta/ and non-identity reportroot content. The lookahead
        # (?!...) keeps Teams/calendar cross-tenant files out. PathPrefix is
        # v1.0/ (not api-reference/) because the repo-wide tree exceeds the
        # GitHub trees API truncation limit; beta/ is intentionally not
        # synced (preview churn).
        'ms-graph-reference' = @{
            Repo       = 'microsoftgraph/microsoft-graph-docs-contrib'
            Branch     = 'main'
            PathPrefix = 'api-reference/v1.0/'
            LearnUrl   = 'https://learn.microsoft.com/graph/api/{path}?view=graph-rest-1.0'
            LearnStripPrefix = 'api/'
            IncludePattern = ('^(resources|api)/(' +
                'user(-|\.)|users\.md|usersettings\.md|userflow' +
                '|group(-|\.)|groups\.md|groupsetting|grouplifecyclepolicy' +
                '|device(-|\.)|devices\.md|devicelocalcredential|deviceregistration|deviceinfo\.md' +
                '|directory|administrativeunit|orgcontact|organization|contract|domain|subscribedsku|licensedetails' +
                '|application(-|\.)|applications\.md|applicationtemplate|applicationserviceprincipal|applicationauthenticationmethodpolicy' +
                '|serviceprincipal|approle|appmanagement|appconsent' +
                '|oauth2permissiongrant|permissiongrant|permissionscope|federatedidentitycredential|federatedtokenvalidationpolicy' +
                '|claimsmappingpolicy|homerealmdiscoverypolicy|tokenissuancepolicy|tokenlifetimepolicy|activitybasedtimeoutpolicy|featurerolloutpolicy' +
                '|authorizationpolicy|policyroot\.md|policybase\.md|adminconsentrequestpolicy' +
                '|authentication|authenticator|fido2|microsoftauthenticator|windowshello|x509certificate|phoneauthentication|emailauthentication' +
                '|softwareoath|temporaryaccesspass|passkey|qrcodepin|socialauthentication|certificatebasedauth' +
                '|conditionalaccess|namedlocation' +
                '|identity(?!set)|verifiedid|onverifiedidclaimvalidation|builtinidentityprovider' +
                '|risk|identitygovernance|accessreview|accesspackage|entitlementmanagement|agreement|privilegedaccess|connectedorganization' +
                '|subjectrightsrequest|approval|lifecycleworkflow' +
                '|rbacapplication|unifiedrole|rolemanagement' +
                '|synchronization|provisioning|auditlog|signin' +
                '|azuread|crosscloudazureactivedirectorytenant|m365-cross-tenant-access-policy' +
                '|crosstenant(?!calendar|mailtips|places|openprofilecard|migration)|multitenantorganization' +
                '|tenantrelationship|delegatedadmin|resellerdelegatedadminrelationship' +
                '|onpremisesdirectorysynchronization|onpremisesaccidentaldeletionprevention' +
                '|entrarecoveryservices|agentidentity|agentuser|remotedesktopsecurityconfiguration|customsecurity' +
                '|profilecard|iteminsights|ownerlessgrouppolicy|enums-(identity|entra))')
        }
    }
}
