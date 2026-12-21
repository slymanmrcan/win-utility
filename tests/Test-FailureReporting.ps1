# Mock tests for how win11-kit.ps1 reports failed steps (KI-007).
#
# Reads the installer as data and loads Invoke-Ayarlar, Invoke-Kaldirma and the $Ortak helpers
# they call, plus the two DISM options from Get-Tanimlar. Every registry, service, scheduled
# task, Appx, DISM and SFC command they use is replaced by an in-memory mock. In the DISM options
# the names Dism.exe and sfc.exe are rewritten to the mocks before loading, so the real programs
# can never run. The test never changes the registry, services, scheduled tasks, apps or any other
# Windows setting, and needs no administrator rights. It refuses to run if the code under test
# calls a command it does not mock.
#
# Run on Windows from the repository root, with -File so the mocks stay inside this script:
#   powershell -NoProfile -File tests\Test-FailureReporting.ps1
#
# Scenarios are explained in docs/system.md, section "How results are reported".

$ErrorActionPreference = 'Stop'

# ------------------------------------------------------------------
#  Read the installer and find the code under test
# ------------------------------------------------------------------
$installer = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\win11-kit.ps1'))
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($installer, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors -join [Environment]::NewLine) }

$ortak = $ast.Find({
    param($n)
    $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and
    $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
    $n.Left.VariablePath.UserPath -eq 'Ortak'
}, $true)
if (-not $ortak) { throw 'The $Ortak block was not found in win11-kit.ps1.' }

$functions = @{}
foreach ($f in $ortak.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    $functions[$f.Name] = $f
}
foreach ($name in 'Invoke-Ayarlar', 'Invoke-Kaldirma', 'Set-Reg', 'Disable-Servis', 'Disable-Gorev', 'Sorun', 'Get-DismSonuc') {
    if (-not $functions.ContainsKey($name)) { throw "$name was not found in `$Ortak." }
}

# The DISM options, found by their command line rather than their Turkish names
$optionBodies = @{}
foreach ($h in $ortak.FindAll({ param($n) $n -is [System.Management.Automation.Language.HashtableAst] }, $true)) {
    foreach ($pair in $h.KeyValuePairs) {
        if ($pair.Item1.Extent.Text -ne 'islem') { continue }
        $block = $pair.Item2.Find({ param($n) $n -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }, $true)
        if (-not $block) { continue }
        $text = $block.Extent.Text
        $key = $null
        if ($text.Contains('/RestoreHealth')) { $key = 'RestoreHealth' }
        elseif ($text.Contains('/StartComponentCleanup')) { $key = 'ComponentCleanup' }
        if (-not $key) { continue }
        if ($optionBodies.ContainsKey($key)) { throw "Found more than one $key option." }
        # Drop the braces and point the program names at the mocks
        $body = $text.Substring(1, $text.Length - 2)
        $body = $body.Replace('Dism.exe', 'Mock-Dism').Replace('sfc.exe', 'Mock-Sfc')
        if ($body -match '(?i)dism\.exe|sfc\.exe') { throw "The $key option names DISM or SFC in a form this test does not rewrite." }
        $optionBodies[$key] = $body
    }
}
foreach ($key in 'RestoreHealth', 'ComponentCleanup') {
    if (-not $optionBodies.ContainsKey($key)) { throw "The $key option was not found in Get-Tanimlar." }
}
if (-not $optionBodies['RestoreHealth'].Contains('Mock-Sfc')) { throw 'The RestoreHealth option no longer runs SFC.' }

# Commands replaced by the mocks below
$MockNames = @(
    'Test-Path', 'Get-Item', 'Get-ItemProperty', 'New-Item', 'New-ItemProperty', 'Set-ItemProperty',
    'Get-Service', 'Set-Service', 'Stop-Service', 'Get-ScheduledTask', 'Disable-ScheduledTask',
    'Get-AppxPackage', 'Get-AppxProvisionedPackage', 'Remove-AppxPackage', 'Remove-AppxProvisionedPackage',
    'Find-Winget', 'Mock-Dism', 'Mock-Sfc',
    'Kayit', 'Yaz', 'Baslik', 'Tamam', 'Bilgi', 'Uyari', 'Hata', 'Adim'
)
# Commands and static types that cannot change the machine. Extend only with harmless ones.
$SafeCommands = @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Out-Null', 'Out-String')
$SafeTypes = @('Microsoft.Win32.RegistryValueOptions', 'Microsoft.Win32.RegistryValueKind')
# Commands run from an expression: an option's own script block, and winget, which the
# Find-Winget mock never makes available
$SafeExpressions = @('$o.islem', '$Durum.Winget')

$load = New-Object 'System.Collections.Generic.List[string]'
$problems = New-Object 'System.Collections.Generic.List[string]'
$queue = New-Object 'System.Collections.Generic.Queue[string]'

function Test-Calls([string]$Owner, $Body) {
    foreach ($c in $Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $cmd = $c.GetCommandName()
        if (-not $cmd) {
            if ($SafeExpressions -notcontains $c.CommandElements[0].Extent.Text) {
                $problems.Add("$Owner runs a command from an expression: $($c.Extent.Text)")
            }
            continue
        }
        if ($MockNames -contains $cmd -or $SafeCommands -contains $cmd) { continue }
        if ($functions.ContainsKey($cmd)) { $queue.Enqueue($functions[$cmd].Name); continue }
        $problems.Add("$Owner calls $cmd, which this test does not mock")
    }
    foreach ($m in $Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n.Static }, $true)) {
        $type = $m.Expression.TypeName.FullName
        if ($SafeTypes -notcontains $type) { $problems.Add("$Owner uses [$type]::$($m.Member.Extent.Text)") }
    }
}

foreach ($key in @($optionBodies.Keys)) {
    $optionErrors = $null
    $optionAst = [System.Management.Automation.Language.Parser]::ParseInput($optionBodies[$key], [ref]$null, [ref]$optionErrors)
    if ($optionErrors.Count) { throw ($optionErrors -join [Environment]::NewLine) }
    Test-Calls "the $key option" $optionAst
}
foreach ($name in 'Invoke-Ayarlar', 'Invoke-Kaldirma', 'Set-Reg', 'Disable-Servis', 'Disable-Gorev') { $queue.Enqueue($name) }
while ($queue.Count) {
    $name = $queue.Dequeue()
    if ($load.Contains($name)) { continue }
    $load.Add($name)
    Test-Calls $name $functions[$name].Body
}
if ($problems.Count) {
    foreach ($p in $problems) { Write-Output "REFUSED $p" }
    Write-Output 'Mock the command (or allow the type) in this test before running it.'
    exit 2
}

# ------------------------------------------------------------------
#  In-memory registry, services, scheduled tasks, programs and window
# ------------------------------------------------------------------
$script:Reg = @{}
$script:Services = @{}
$script:Tasks = @{}
$script:Case = @{}
$script:Calls = New-Object 'System.Collections.Generic.List[string]'
$script:Events = New-Object 'System.Collections.Generic.List[object]'
$script:LogLines = New-Object 'System.Collections.Generic.List[string]'
$script:Violations = New-Object 'System.Collections.Generic.List[string]'

function Get-MockPath([string]$Path, [string]$LiteralPath) {
    $p = $LiteralPath
    if (-not $p) { $p = $Path }
    return "$p".TrimEnd('\')
}

function Test-WriteDenied([string]$Path) {
    return ($script:Case.DenyWrites -and $Path -like $script:Case.DenyWrites)
}

function New-MockValue($Data, [string]$Kind) {
    $k = "$([Microsoft.Win32.RegistryValueKind]$Kind)"
    switch ($k) {
        'DWord'  { $Data = [int]$Data }
        'String' { $Data = [string]$Data }
    }
    return @{ Data = $Data; Kind = $k }
}

function Add-MockValue([string]$Path, [string]$Name, $Data, [string]$Kind) {
    if (-not $script:Reg.ContainsKey($Path)) { $script:Reg[$Path] = @{} }
    $script:Reg[$Path][$Name] = New-MockValue $Data $Kind
}

function Add-MockService([string]$Name, [string]$StartType, [string]$Status, [switch]$Delayed, [switch]$FailSet, [switch]$FailStop) {
    $script:Services[$Name] = @{ StartType = $StartType; Status = $Status; FailSet = [bool]$FailSet; FailStop = [bool]$FailStop }
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    if ($StartType -eq 'Automatic') { Add-MockValue $key 'Start' 2 'DWord' }
    if ($Delayed) { Add-MockValue $key 'DelayedAutostart' 1 'DWord' }
}

function Test-Path {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType)
    return $script:Reg.ContainsKey((Get-MockPath $Path $LiteralPath))
}

function Get-Item {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath)
    $p = Get-MockPath $Path $LiteralPath
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    $k = New-Object psobject
    Add-Member -InputObject $k -MemberType NoteProperty -Name Values -Value $script:Reg[$p]
    Add-Member -InputObject $k -MemberType ScriptMethod -Name GetValueNames -Value {
        [string[]]@($this.Values.Keys)
    }
    Add-Member -InputObject $k -MemberType ScriptMethod -Name GetValue -Value {
        param($Name, $Default, $Options)
        if ($this.Values.ContainsKey($Name)) { return $this.Values[$Name].Data }
        return $Default
    }
    Add-Member -InputObject $k -MemberType ScriptMethod -Name GetValueKind -Value {
        param($Name)
        if (-not $this.Values.ContainsKey($Name)) { throw "Mock: value $Name does not exist" }
        return [Microsoft.Win32.RegistryValueKind]$this.Values[$Name].Kind
    }
    return $k
}

function Get-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string[]]$Name)
    $p = Get-MockPath $Path $LiteralPath
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    $o = [ordered]@{}
    foreach ($n in $script:Reg[$p].Keys) { $o[$n] = $script:Reg[$p][$n].Data }
    return [pscustomobject]$o
}

function New-Item {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$ItemType, [switch]$Force, $Value)
    $p = Get-MockPath $Path ''
    if (Test-WriteDenied $p) { Write-Error 'Mock: access denied'; return }
    # Like the registry provider: -Force on an existing key replaces it with an empty one
    $script:Reg[$p] = @{}
    return [pscustomobject]@{ PSPath = $p }
}

function New-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string]$Name,
          [Parameter(Position = 2)]$Value, [string]$PropertyType = 'String', [switch]$Force)
    $p = Get-MockPath $Path $LiteralPath
    if (Test-WriteDenied $p) { Write-Error 'Mock: access denied'; return }
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    $script:Reg[$p][$Name] = New-MockValue $Value $PropertyType
}

function Set-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string]$Name,
          [Parameter(Position = 2)]$Value, [string]$Type)
    $p = Get-MockPath $Path $LiteralPath
    if (Test-WriteDenied $p) { Write-Error 'Mock: access denied'; return }
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    # The installer uses this only for a key's default value, which the registry names ''
    if ($Name -ne '(default)') { $script:Violations.Add("Set-ItemProperty on value $Name") }
    $script:Reg[$p][''] = New-MockValue $Value 'String'
}

function Get-Service {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Name)
    if (-not $script:Services.ContainsKey($Name)) { Write-Error "Mock: no service named $Name"; return }
    $s = $script:Services[$Name]
    return [pscustomobject]@{ Name = $Name; StartType = $s.StartType; Status = $s.Status }
}

function Set-Service {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Name, [string]$StartupType)
    $script:Calls.Add("Set-Service $Name $StartupType")
    $s = $script:Services[$Name]
    if ($s.FailSet) { Write-Error 'Mock: access denied'; return }
    $s.StartType = $StartupType
}

function Stop-Service {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Name, [switch]$Force)
    $script:Calls.Add("Stop-Service $Name")
    $s = $script:Services[$Name]
    if ($s.FailStop) { Write-Error "Mock: service $Name cannot be stopped"; return }
    $s.Status = 'Stopped'
}

function Get-ScheduledTask {
    [CmdletBinding()]
    param([string]$TaskPath, [string]$TaskName)
    $key = "$TaskPath$TaskName"
    if (-not $script:Tasks.ContainsKey($key)) { Write-Error "Mock: no task $key"; return }
    return [pscustomobject]@{ TaskPath = $TaskPath; TaskName = $TaskName; State = $script:Tasks[$key].State }
}

function Disable-ScheduledTask {
    [CmdletBinding()]
    param([string]$TaskPath, [string]$TaskName)
    $t = $script:Tasks["$TaskPath$TaskName"]
    if ($t.FailDisable) { Write-Error 'Mock: access denied'; return }
    $t.State = 'Disabled'
    return [pscustomobject]@{ TaskPath = $TaskPath; TaskName = $TaskName; State = 'Disabled' }
}

# No app is installed or provisioned, so nothing may be removed
function Get-AppxPackage { [CmdletBinding()] param([switch]$AllUsers) }
function Get-AppxProvisionedPackage { [CmdletBinding()] param([switch]$Online) }
function Remove-AppxPackage { [CmdletBinding()] param($Package, [switch]$AllUsers) $script:Violations.Add('Remove-AppxPackage') }
function Remove-AppxProvisionedPackage { [CmdletBinding()] param([switch]$Online, $PackageName) $script:Violations.Add('Remove-AppxProvisionedPackage') }
function Find-Winget { $script:Violations.Add('Find-Winget'); return $false }

function Mock-Dism { $script:Calls.Add('dism ' + ($args -join ' ')); $global:LASTEXITCODE = [int]$script:Case.Dism }
function Mock-Sfc  { $script:Calls.Add('sfc ' + ($args -join ' ')); $global:LASTEXITCODE = [int]$script:Case.Sfc }

function Kayit([string]$Satir) { $script:LogLines.Add($Satir) }
function Yaz([string]$Tur, [string]$Metin) {
    $script:Events.Add([pscustomobject]@{ Tur = $Tur; Metin = $Metin })
    $script:LogLines.Add("$Tur $Metin")
}
function Baslik([string]$t) { Yaz 'baslik' $t }
function Tamam([string]$t)  { Yaz 'tamam' $t }
function Bilgi([string]$t)  { Yaz 'bilgi' $t }
function Uyari([string]$t)  { Yaz 'uyari' $t }
function Hata([string]$t)   { Yaz 'hata' $t; $Durum.Hatalar.Add($t) }
function Adim([string]$t)   { }

# Fail closed: every mocked name must resolve to the mock, not to the real command
foreach ($n in $MockNames) {
    $c = @(Get-Command -Name $n -ErrorAction SilentlyContinue)[0]
    if (-not $c -or "$($c.CommandType)" -ne 'Function') { throw "The mock for $n is not active; refusing to run." }
}

# Load the installer's functions (never the mocked ones) and the DISM options
foreach ($name in $load) {
    . ([scriptblock]::Create($functions[$name].Extent.Text))
}
$RestoreHealth = [scriptblock]::Create($optionBodies['RestoreHealth'])
$ComponentCleanup = [scriptblock]::Create($optionBodies['ComponentCleanup'])

function New-Option([string]$Ad, [scriptblock]$Islem) {
    return [pscustomobject]@{ ad = $Ad; secili = $true; not = ''; islem = $Islem }
}

# ------------------------------------------------------------------
#  Scenarios
# ------------------------------------------------------------------
# Expect: number of window lines by kind (tamam, hata, uyari, bilgi), entries in Hatalar,
# Degisen and Ayni counters, Restart (YenidenBaslat), text the log must or must not contain,
# a pattern one error line must match, and the program calls in order.
$scenarios = @(
    @{
        Name   = 'registry: every write succeeds'
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Set-Reg 'HKCU:\Software\Test' 'A' 1; Set-Reg 'HKLM:\SOFTWARE\Test' 'B' 1 }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Hatalar = 0; Degisen = 2; Ayni = 0 }
    }
    @{
        Name   = 'registry: HKLM writes denied'
        Case   = @{ DenyWrites = 'HKLM:*' }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Set-Reg 'HKCU:\Software\Test' 'A' 1; Set-Reg 'HKLM:\SOFTWARE\Test' 'B' 1 }) }
        Expect = @{ tamam = 0; hata = 1; uyari = 1; Hatalar = 1; Degisen = 1; Ayni = 0; HataLike = 'Option: 1 *' }
        Extra  = { if (-not $script:Reg.ContainsKey('HKCU:\Software\Test')) { 'the HKCU value after the failure was not written' } }
    }
    @{
        Name   = 'registry: values already set, writes denied'
        Case   = @{ DenyWrites = 'HKLM:*' }
        Setup  = { Add-MockValue 'HKCU:\Software\Test' 'A' 1 'DWord'; Add-MockValue 'HKLM:\SOFTWARE\Test' 'B' 1 'DWord' }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Set-Reg 'HKCU:\Software\Test' 'A' 1; Set-Reg 'HKLM:\SOFTWARE\Test' 'B' 1 }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Hatalar = 0; Degisen = 0; Ayni = 2 }
    }
    @{
        Name   = 'registry: a failed option does not mark the next one'
        Case   = @{ DenyWrites = 'HKLM:*' }
        Run    = {
            Invoke-Ayarlar 'Test' @(
                (New-Option 'First' { Set-Reg 'HKLM:\SOFTWARE\Test' 'B' 1 }),
                (New-Option 'Second' { Set-Reg 'HKCU:\Software\Test' 'A' 1 })
            )
        }
        Expect = @{ tamam = 1; hata = 1; uyari = 1; Hatalar = 1; Degisen = 1; HataLike = 'First: 1 *' }
        Extra  = { if (-not @($script:Events | Where-Object { $_.Tur -eq 'tamam' -and $_.Metin -eq 'Second' }).Count) { 'Second was not reported as done' } }
    }
    @{
        Name   = 'service: running, delayed automatic start'
        Setup  = { Add-MockService 'Svc' 'Automatic' 'Running' -Delayed }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Hatalar = 0; Degisen = 1
                    LogHas = @('Automatic (Delayed Start) / Running  ->  Disabled / Stopped', 'sc.exe config Svc start= delayed-auto; Start-Service Svc') }
        Calls  = @('Set-Service Svc Disabled', 'Stop-Service Svc')
    }
    @{
        Name   = 'service: running, automatic start'
        Setup  = { Add-MockService 'Svc' 'Automatic' 'Running' }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Degisen = 1
                    LogHas = @('Automatic / Running  ->  Disabled / Stopped', 'Set-Service Svc -StartupType Automatic; Start-Service Svc'); LogLacks = @('sc.exe') }
    }
    @{
        Name   = 'service: stopped, manual start'
        Setup  = { Add-MockService 'Svc' 'Manual' 'Stopped' }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Degisen = 1
                    LogHas = @('Manual / Stopped  ->  Disabled / Stopped', 'Set-Service Svc -StartupType Manual)'); LogLacks = @('Start-Service') }
    }
    @{
        Name   = 'service: start type cannot be changed'
        Setup  = { Add-MockService 'Svc' 'Automatic' 'Running' -FailSet }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 0; hata = 1; uyari = 1; Hatalar = 1; Degisen = 0; LogLacks = @('->  Disabled') }
        Calls  = @('Set-Service Svc Disabled')
        Extra  = { if ($script:Services['Svc'].Status -ne 'Running') { 'the service was stopped although it could not be disabled' } }
    }
    @{
        Name   = 'service: disabled but cannot be stopped now'
        Setup  = { Add-MockService 'Svc' 'Manual' 'Running' -FailStop }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 1; Hatalar = 0; Degisen = 1; LogHas = @('Manual / Running  ->  Disabled / Running') }
    }
    @{
        Name   = 'service: already disabled and stopped'
        Setup  = { Add-MockService 'Svc' 'Disabled' 'Stopped' }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Degisen = 0; Ayni = 1 }
        Calls  = @()
    }
    @{
        Name   = 'service: not on this system'
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Servis 'Svc' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; bilgi = 1; Degisen = 0; Ayni = 0 }
        Calls  = @()
    }
    @{
        Name   = 'scheduled task: disabled'
        Setup  = { $script:Tasks['\Microsoft\Test\Task'] = @{ State = 'Ready'; FailDisable = $false } }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Gorev '\Microsoft\Test\Task' }) }
        Expect = @{ tamam = 1; hata = 0; uyari = 0; Degisen = 1; LogHas = @("Enable-ScheduledTask -TaskPath '\Microsoft\Test\' -TaskName 'Task'") }
    }
    @{
        Name   = 'scheduled task: cannot be disabled'
        Setup  = { $script:Tasks['\Microsoft\Test\Task'] = @{ State = 'Ready'; FailDisable = $true } }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Option' { Disable-Gorev '\Microsoft\Test\Task' }) }
        Expect = @{ tamam = 0; hata = 1; uyari = 1; Hatalar = 1; Degisen = 0 }
    }
    @{
        Name   = 'DISM RestoreHealth and SFC succeed'
        Case   = @{ Dism = 0; Sfc = 0 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Repair' $RestoreHealth) }
        Expect = @{ tamam = 1; hata = 0; Hatalar = 0; Restart = $false }
        Calls  = @('dism /Online /Cleanup-Image /RestoreHealth', 'sfc /scannow')
    }
    @{
        Name   = 'DISM RestoreHealth needs a restart'
        Case   = @{ Dism = 3010; Sfc = 0 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Repair' $RestoreHealth) }
        Expect = @{ tamam = 1; hata = 0; Hatalar = 0; Restart = $true }
    }
    @{
        Name   = 'DISM RestoreHealth fails, SFC still runs'
        Case   = @{ Dism = -2146498529; Sfc = 0 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Repair' $RestoreHealth) }
        Expect = @{ tamam = 0; hata = 1; Hatalar = 1; Restart = $false; HataLike = 'Repair: DISM *0x800F081F*' }
        Calls  = @('dism /Online /Cleanup-Image /RestoreHealth', 'sfc /scannow')
    }
    @{
        Name   = 'SFC returns a non-zero code'
        Case   = @{ Dism = 0; Sfc = 1 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Repair' $RestoreHealth) }
        Expect = @{ tamam = 0; hata = 1; Hatalar = 1; HataLike = 'Repair: SFC * 1;*CBS.log*' }
    }
    @{
        Name   = 'DISM and SFC both fail'
        Case   = @{ Dism = 5; Sfc = 2 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Repair' $RestoreHealth) }
        Expect = @{ tamam = 0; hata = 1; Hatalar = 1; HataLike = 'Repair: DISM *0x00000005*|*SFC * 2;*' }
    }
    @{
        Name   = 'DISM StartComponentCleanup succeeds'
        Case   = @{ Dism = 0 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Cleanup' $ComponentCleanup) }
        Expect = @{ tamam = 1; hata = 0; Hatalar = 0; Restart = $false }
        Calls  = @('dism /Online /Cleanup-Image /StartComponentCleanup')
    }
    @{
        Name   = 'DISM StartComponentCleanup needs a restart'
        Case   = @{ Dism = 3010 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Cleanup' $ComponentCleanup) }
        Expect = @{ tamam = 1; hata = 0; Hatalar = 0; Restart = $true }
    }
    @{
        Name   = 'DISM StartComponentCleanup fails'
        Case   = @{ Dism = 5 }
        Run    = { Invoke-Ayarlar 'Test' @(New-Option 'Cleanup' $ComponentCleanup) }
        Expect = @{ tamam = 0; hata = 1; Hatalar = 1; Restart = $false; HataLike = 'Cleanup: DISM *0x00000005*dism.log*' }
    }
    @{
        Name   = 'removal: Game Bar link fix written, app already gone'
        Run    = { Invoke-Kaldirma @([pscustomobject]@{ ad = 'Game Bar'; paketler = @('Microsoft.XboxGamingOverlay'); secili = $true }) }
        Expect = @{ tamam = 0; hata = 0; uyari = 0; bilgi = 1; Hatalar = 0; Degisen = 14 }
    }
    @{
        Name   = 'removal: Game Bar link fix denied'
        Case   = @{ DenyWrites = 'HKLM:*' }
        Run    = { Invoke-Kaldirma @([pscustomobject]@{ ad = 'Game Bar'; paketler = @('Microsoft.XboxGamingOverlay'); secili = $true }) }
        Expect = @{ tamam = 0; hata = 1; bilgi = 0; Hatalar = 1; Degisen = 1; HataLike = 'Game Bar: *' }
    }
)

$passed = 0
$failed = 0
foreach ($s in $scenarios) {
    $script:Case = @{}
    if ($s.Case) { $script:Case = $s.Case }
    $script:Reg = @{}
    $script:Services = @{}
    $script:Tasks = @{}
    $script:Calls.Clear()
    $script:Events.Clear()
    $script:LogLines.Clear()
    $script:Violations.Clear()
    $global:LASTEXITCODE = 0
    $Durum = @{
        Winget = $null; Hatalar = (New-Object 'System.Collections.Generic.List[string]')
        YenidenBaslat = $false; Log = $null; Degisen = 0; Ayni = 0; Sorun = 0
    }
    $Sync = [hashtable]::Synchronized(@{ Kuyruk = $null; Adim = 0; Toplam = 1; Durum = '' })

    $fails = New-Object 'System.Collections.Generic.List[string]'
    try {
        if ($s.Setup) { & $s.Setup }
        # The worker runs with the default preference, not this script's 'Stop'
        & { $ErrorActionPreference = 'Continue'; & $s.Run } | Out-Null
    } catch {
        $fails.Add("threw: $($_.Exception.Message)")
    }

    $e = $s.Expect
    foreach ($kind in 'tamam', 'hata', 'uyari', 'bilgi') {
        if (-not $e.ContainsKey($kind)) { continue }
        $n = @($script:Events | Where-Object { $_.Tur -eq $kind }).Count
        if ($n -ne $e[$kind]) { $fails.Add("$kind lines: $n, expected $($e[$kind])") }
    }
    if ($e.ContainsKey('Hatalar') -and $Durum.Hatalar.Count -ne $e.Hatalar) {
        $fails.Add("errors counted: $($Durum.Hatalar.Count), expected $($e.Hatalar)")
    }
    foreach ($counter in 'Degisen', 'Ayni') {
        if ($e.ContainsKey($counter) -and $Durum[$counter] -ne $e[$counter]) {
            $fails.Add("$counter is $($Durum[$counter]), expected $($e[$counter])")
        }
    }
    if ($e.ContainsKey('Restart') -and [bool]$Durum.YenidenBaslat -ne $e.Restart) {
        $fails.Add("YenidenBaslat is $($Durum.YenidenBaslat), expected $($e.Restart)")
    }
    foreach ($text in @($e.LogHas)) {
        if ($text -and -not @($script:LogLines | Where-Object { $_.Contains($text) }).Count) { $fails.Add("the log does not contain: $text") }
    }
    foreach ($text in @($e.LogLacks)) {
        if ($text -and @($script:LogLines | Where-Object { $_.Contains($text) }).Count) { $fails.Add("the log contains: $text") }
    }
    if ($e.HataLike -and -not @($script:Events | Where-Object { $_.Tur -eq 'hata' -and $_.Metin -like $e.HataLike }).Count) {
        $fails.Add("no error line like '$($e.HataLike)'")
    }
    if ($s.ContainsKey('Calls')) {
        $got = @($script:Calls) -join ' / '
        $want = @($s.Calls) -join ' / '
        if ($got -ne $want) { $fails.Add("calls were [$got], expected [$want]") }
    }
    if ($script:Violations.Count) { $fails.Add('unexpected: ' + ($script:Violations -join ', ')) }
    if ($s.Extra) { foreach ($x in @(& $s.Extra)) { if ($x) { $fails.Add($x) } } }

    if ($fails.Count) {
        $failed = $failed + 1
        Write-Output "FAIL $($s.Name)"
        foreach ($f in $fails) { Write-Output "     - $f" }
        foreach ($ev in $script:Events) { Write-Output "       $($ev.Tur): $($ev.Metin)" }
    } else {
        $passed = $passed + 1
        Write-Output "PASS $($s.Name)"
    }
}

Write-Output ''
Write-Output "$passed passed, $failed failed"
if ($failed) { exit 1 }
