# Load only the launch plan and mock the package manager. Neither entry point runs.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
function Read-Definition([string]$File, [string]$Name) {
    $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $root $File), [ref]$null, [ref]$errors)
    if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
    $definition = $ast.Find({
        param($n)
        $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name
    }, $true)
    if (!$definition) { throw "Missing $Name" }
    return $definition
}

$catalog = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $root 'ayarlar\uygulamalar.json')))
$seen = @{}
foreach ($app in $catalog) {
    if (!$app.ad -or !$app.kategori -or $app.winget -isnot [array] -or !$app.winget.Count -or
        $app.secili -isnot [bool] -or $app.not -isnot [string]) { throw "Invalid card: $($app.ad)" }
    foreach ($id in $app.winget) {
        if (!$id -or $seen.ContainsKey($id)) { throw "Missing or duplicate package: $id" }
        $seen[$id] = $app
    }
}
foreach ($id in '9PFXXSHC64H3','AmN.yasb','AutoHotkey.AutoHotkey') {
    if (!$seen[$id] -or $seen[$id].secili) { throw "Expected an optional card: $id" }
}
Write-Output "PASS $($catalog.Count) cards, $($seen.Count) distinct IDs and opt-in desktop tools"

$install = Read-Definition 'win11-kit.ps1' 'Invoke-Kurulum'
$commands = $install.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true)
foreach ($cmd in $commands) {
    if ($cmd.CommandElements[0].Extent.Text -notin 'Baslik','Find-Winget','Adim','$Durum.Winget','Out-Null',
        'Get-WingetSonuc','Tamam','Hata','Uyari') { throw "Unexpected command: $cmd" }
}
$codes = Read-Definition 'win11-kit.ps1' 'Get-WingetSonuc'
. ([scriptblock]::Create($codes.Extent.Text))
. ([scriptblock]::Create($install.Extent.Text))
$Durum = @{ Winget = 'Invoke-PackageMock'; YenidenBaslat = $false }
$calls = [Collections.Generic.List[string]]::new()
$failures = [Collections.Generic.List[string]]::new()
$warnings = [Collections.Generic.List[string]]::new()
function Baslik {}
function Adim {}
function Tamam {}
function Hata($message) { $failures.Add($message) }
function Uyari($message) { $warnings.Add($message) }
function Find-Winget { return $true }
function Invoke-PackageMock {
    $calls.Add(($args -join ' '))
    $script:LASTEXITCODE = if ($args -contains 'msstore') { 1 } else { 0 }
}
$packages = @(foreach ($id in '9PFXXSHC64H3','AmN.yasb','7zip.7zip') {
    [pscustomobject]@{ Id = $id; Etiket = $seen[$id].ad }
})
Invoke-Kurulum $packages
if ($calls.Count -ne 3 -or $failures.Count -ne 1 -or $warnings.Count -ne 1 -or
    !$warnings[0].Contains('https://apps.microsoft.com/detail/9PFXXSHC64H3')) { throw 'Store failure isolation' }
for ($i = 0; $i -lt $packages.Count; $i++) {
    $source = if ($i -eq 0) { 'msstore' } else { 'winget' }
    $expected = "install --id $($packages[$i].Id) --exact --silent --accept-package-agreements --accept-source-agreements --source $source"
    if ($calls[$i] -cne $expected) { throw "Package arguments: $($calls[$i])" }
}
Write-Output 'PASS exact package sources, Store link and continued installs after failure'

$planFunction = Read-Definition 'modules\desktop-layout\Open.ps1' 'New-LayoutPlan'
. ([scriptblock]::Create($planFunction.Extent.Text))
$oldHome = $env:YASB_CONFIG_HOME
$oldMonitor = $env:WIN11KIT_BRIGHTNESS
$folder = Join-Path $root 'Test & Demo\modules'
foreach ($raycast in $true,$false) {
    $plan = New-LayoutPlan $folder $env:ProgramFiles $raycast
    if (($plan.Dock.Arguments -eq '--raycast') -ne $raycast -or
        $plan.Dock.FileName -ne "$folder\desktop-ui\bin\DesktopPanel.exe" -or
        $plan.Bar.EnvironmentVariables['YASB_CONFIG_HOME'] -ne "$folder\desktop-layout\yasb" -or
        $plan.Bar.EnvironmentVariables['WIN11KIT_BRIGHTNESS'] -ne ('"' + $folder + '\monitor-panel\bin\MonitorPanel.exe"') -or
        $plan.Bar.UseShellExecute -or $plan.Dock.UseShellExecute) { throw 'Unexpected launch plan' }
}
if ($env:YASB_CONFIG_HOME -ne $oldHome -or $env:WIN11KIT_BRIGHTNESS -ne $oldMonitor) { throw 'Process environment changed' }
$config = [IO.File]::ReadAllText((Join-Path $root 'modules\desktop-layout\yasb\config.yaml'))
if (!$config.Contains('launch: "%WIN11KIT_BRIGHTNESS%"') -or !$config.Contains('windows_app_bar: true')) {
    throw 'YASB layout contract'
}
Write-Output 'PASS isolated YASB profile, monitor path with spaces and Raycast fallback'
