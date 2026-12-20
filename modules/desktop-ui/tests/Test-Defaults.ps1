# Inspect the original installer as data. Never run it or request elevation.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
$removals = ConvertFrom-Json -InputObject (Get-Content -LiteralPath (Join-Path $root 'ayarlar\kaldirilacaklar.json') -Raw -Encoding UTF8)
foreach ($id in 'Microsoft.GamingApp','Microsoft.XboxGamingOverlay','Microsoft.YourPhone','Microsoft.OutlookForWindows') {
    $items = @($removals | Where-Object { $_.paketler -contains $id })
    if ($items.Count -ne 1 -or $items[0].secili -isnot [bool] -or $items[0].secili) {
        throw "Expected exactly one unchecked option for $id."
    }
    Write-Output "PASS $id removal is optional and unchecked"
}
$errors = $null
$tokens = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'win11-kit.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
$tables = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $true)
foreach ($setting in 'MenuShowDelay','AutoGameModeEnabled') {
    $options = @($tables | Where-Object { $_.Extent.Text.Contains($setting) })
    if ($options.Count -ne 1) { throw "Missing or ambiguous option for $setting." }
    $default = @($options[0].KeyValuePairs | Where-Object { $_.Item1.Value -eq 'secili' })
    if ($default.Count -ne 1 -or $default[0].Item2.Extent.Text -ne '$false') {
        throw "Unexpected default for $setting."
    }
    Write-Output "PASS $setting is optional and unchecked"
}
