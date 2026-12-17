function Test-KraangRecord {
    <#
    .SYNOPSIS
        Validates one structured record against its schema; returns the
        problems found (nothing when valid).

    .DESCRIPTION
        A schema (in the Schemas table of a config file) declares Fields:
        name -> @{ Type; Required; Values; Pattern; Section; Label }.
          Type      string (default), string[], int, bool, or date
                    (yyyy-MM-dd text)
          Required  the field must be present and non-empty
          Values    allowed values (case-insensitive), per item for string[]
          Pattern   regular expression every value must match
        Fields the schema does not declare are rejected, so a typo cannot
        silently drop data.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][hashtable]$Record,
        [Parameter(Mandatory = $true)][hashtable]$Schema
    )
    $fields = $Schema.Fields
    foreach ($key in @($Record.Keys)) {
        if (-not $fields.ContainsKey($key)) { "unknown field '$key'" }
    }
    foreach ($name in @($fields.Keys)) {
        $rule = $fields[$name]
        $type = 'string'
        if ($rule.ContainsKey('Type') -and $rule.Type) { $type = $rule.Type }
        $present = $Record.ContainsKey($name) -and $null -ne $Record[$name] -and
            @($Record[$name] | Where-Object { "$_" -ne '' }).Count -gt 0
        if (-not $present) {
            if ($rule.ContainsKey('Required') -and $rule.Required) { "missing required field '$name'" }
            continue
        }
        $value = $Record[$name]
        $items = @($value)
        switch ($type) {
            'string' {
                if ($value -isnot [string]) { "field '$name' must be a string" }
            }
            'string[]' {
                if (@($items | Where-Object { $_ -isnot [string] }).Count -gt 0) { "field '$name' must be a string or a list of strings" }
            }
            'int' {
                if ($value -isnot [int] -and $value -isnot [long]) { "field '$name' must be an integer" }
            }
            'bool' {
                if ($value -isnot [bool]) { "field '$name' must be `$true or `$false" }
            }
            'date' {
                if ($value -isnot [string] -or $value -notmatch '^\d{4}-\d{2}-\d{2}$') { "field '$name' must be a yyyy-MM-dd date" }
            }
            default { "schema field '$name' has an unknown Type '$type'" }
        }
        if ($rule.ContainsKey('Values') -and $rule.Values) {
            foreach ($item in $items) {
                if (@($rule.Values) -notcontains "$item") { "field '$name': '$item' is not one of $(@($rule.Values) -join ', ')" }
            }
        }
        if ($rule.ContainsKey('Pattern') -and $rule.Pattern) {
            foreach ($item in $items) {
                if ("$item" -notmatch $rule.Pattern) { "field '$name': '$item' does not match $($rule.Pattern)" }
            }
        }
    }
}
