# Mock tests for the restore point step of win11-kit.ps1 (CX-003, KI-006).
#
# Reads the installer as data, loads New-GeriYuklemeNoktasi with the $Ortak helpers it calls,
# and replaces every registry, System Restore and window command it uses with an in-memory
# mock. It never changes the registry, System Restore or any other Windows setting, and it
# needs no administrator rights. It refuses to run if the step calls a command it does not mock.
#
# Run on Windows from the repository root, with -File so the mocks stay inside this script:
#   powershell -NoProfile -File tests\Test-RestorePoint.ps1
#
# The checks describe the behaviour CX-003 asks for. Before that fix all scenarios failed; with
# it they should all pass.
# Scenarios and checks are explained in docs/system.md, section "Restore point".

$ErrorActionPreference = 'Stop'

$Key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
$ValueName = 'SystemRestorePointCreationFrequency'

# ------------------------------------------------------------------
#  Read the installer and find what the restore point step calls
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
if (-not $functions.ContainsKey('New-GeriYuklemeNoktasi')) { throw 'New-GeriYuklemeNoktasi was not found in $Ortak.' }

# Commands replaced by the mocks below
$MockNames = @(
    'Test-Path', 'Get-Item', 'Get-ItemProperty', 'New-Item', 'New-ItemProperty', 'Set-ItemProperty',
    'Remove-ItemProperty', 'Enable-ComputerRestore', 'Checkpoint-Computer', 'Get-ComputerRestorePoint',
    'Kayit', 'Yaz', 'Baslik', 'Tamam', 'Bilgi', 'Uyari', 'Hata', 'Adim', 'Sor'
)
# Commands and static types that cannot change the machine. Extend only with harmless ones.
$SafeCommands = @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object',
    'Out-Null', 'Out-String', 'Get-Date', 'Write-Warning', 'Write-Verbose')
$SafeTypes = @('Microsoft.Win32.RegistryValueOptions', 'Microsoft.Win32.RegistryValueKind', 'math', 'System.Math')

# Follow calls from New-GeriYuklemeNoktasi through other $Ortak functions
$load = New-Object 'System.Collections.Generic.List[string]'
$problems = New-Object 'System.Collections.Generic.List[string]'
$queue = New-Object 'System.Collections.Generic.Queue[string]'
$queue.Enqueue('New-GeriYuklemeNoktasi')
while ($queue.Count) {
    $name = $queue.Dequeue()
    if ($load.Contains($name)) { continue }
    $load.Add($name)
    $body = $functions[$name].Body
    foreach ($c in $body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $cmd = $c.GetCommandName()
        if (-not $cmd) { $problems.Add("$name runs a command from an expression: $($c.Extent.Text)"); continue }
        if ($MockNames -contains $cmd -or $SafeCommands -contains $cmd) { continue }
        if ($functions.ContainsKey($cmd)) { $queue.Enqueue($functions[$cmd].Name); continue }
        $problems.Add("$name calls $cmd, which this test does not mock")
    }
    foreach ($m in $body.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n.Static }, $true)) {
        $type = $m.Expression.TypeName.FullName
        if ($SafeTypes -notcontains $type) { $problems.Add("$name uses [$type]::$($m.Member.Extent.Text)") }
    }
}
if ($problems.Count) {
    foreach ($p in $problems) { Write-Output "REFUSED $p" }
    Write-Output 'Mock the command (or allow the type) in this test before running it.'
    exit 2
}

# ------------------------------------------------------------------
#  In-memory registry, restore points and window
# ------------------------------------------------------------------
$script:Reg = @{}
$script:Points = New-Object 'System.Collections.Generic.List[object]'
$script:Case = $null
$script:Events = New-Object 'System.Collections.Generic.List[object]'
$script:LogLines = New-Object 'System.Collections.Generic.List[string]'
$script:Violations = New-Object 'System.Collections.Generic.List[string]'
$script:Questions = 0
$script:AtCheckpoint = $null

function Resolve-MockKey([string]$Path, [string]$LiteralPath) {
    $p = $LiteralPath
    if (-not $p) { $p = $Path }
    $p = "$p".TrimEnd('\')
    if ($p -ne $Key) {
        $script:Violations.Add("registry path $p")
        throw "Mock: unexpected registry path $p"
    }
    return $Key
}

function New-MockValue($Data, [string]$Kind) {
    $k = "$([Microsoft.Win32.RegistryValueKind]$Kind)"
    switch ($k) {
        'DWord'        { $Data = [int]$Data }
        'QWord'        { $Data = [long]$Data }
        'String'       { $Data = [string]$Data }
        'ExpandString' { $Data = [string]$Data }
    }
    return @{ Data = $Data; Kind = $k }
}

function Format-MockValue($Values, [string]$Name) {
    if ($null -eq $Values -or -not $Values.ContainsKey($Name)) { return 'absent' }
    return "$($Values[$Name].Kind):$($Values[$Name].Data)"
}

function Get-RegSnapshot {
    $values = $script:Reg[$Key]
    if ($null -eq $values) { return '(key missing)' }
    $parts = foreach ($n in @($values.Keys | Sort-Object)) { "$n=$(Format-MockValue $values $n)" }
    return ($parts -join '; ')
}

function Test-Path {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType)
    $p = Resolve-MockKey $Path $LiteralPath
    return $script:Reg.ContainsKey($p)
}

function Get-Item {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath)
    $p = Resolve-MockKey $Path $LiteralPath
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
    $p = Resolve-MockKey $Path $LiteralPath
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    $values = $script:Reg[$p]
    foreach ($n in @($Name)) {
        if ($n -and -not $values.ContainsKey($n)) { Write-Error "Mock: property $n does not exist at $p"; return }
    }
    $o = [ordered]@{}
    foreach ($n in $values.Keys) {
        if ($Name -and ($Name -notcontains $n)) { continue }
        $o[$n] = $values[$n].Data
    }
    return [pscustomobject]$o
}

function New-Item {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$ItemType, [switch]$Force, $Value)
    $p = Resolve-MockKey $Path ''
    if ($script:Case.FailWrites) { Write-Error 'Mock: access denied'; return }
    if ($script:Reg.ContainsKey($p) -and -not $Force) { Write-Error "Mock: key $p already exists"; return }
    # Like the registry provider: -Force on an existing key replaces it with an empty one
    $script:Reg[$p] = @{}
    return [pscustomobject]@{ PSPath = $p }
}

function New-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string]$Name,
          [Parameter(Position = 2)]$Value, [string]$PropertyType = 'String', [switch]$Force)
    $p = Resolve-MockKey $Path $LiteralPath
    if ($script:Case.FailWrites) { Write-Error 'Mock: access denied'; return }
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    if ($script:Reg[$p].ContainsKey($Name) -and -not $Force) { Write-Error "Mock: property $Name already exists"; return }
    $script:Reg[$p][$Name] = New-MockValue $Value $PropertyType
}

function Set-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string]$Name,
          [Parameter(Position = 2)]$Value, [string]$Type)
    $p = Resolve-MockKey $Path $LiteralPath
    if ($script:Case.FailWrites) { Write-Error 'Mock: access denied'; return }
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    $kind = $Type
    if (-not $kind) {
        if ($script:Reg[$p].ContainsKey($Name)) { $kind = $script:Reg[$p][$Name].Kind }
        elseif ($Value -is [int]) { $kind = 'DWord' }
        elseif ($Value -is [long]) { $kind = 'QWord' }
        else { $kind = 'String' }
    }
    $script:Reg[$p][$Name] = New-MockValue $Value $kind
}

function Remove-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string[]]$Name, [switch]$Force)
    $p = Resolve-MockKey $Path $LiteralPath
    if ($script:Case.FailWrites) { Write-Error 'Mock: access denied'; return }
    if (-not $script:Reg.ContainsKey($p)) { Write-Error "Mock: key $p does not exist"; return }
    foreach ($n in $Name) {
        if ($script:Reg[$p].ContainsKey($n)) { $script:Reg[$p].Remove($n) }
        else { Write-Error "Mock: property $n does not exist at $p" }
    }
}

function Enable-ComputerRestore {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string[]]$Drive)
    if ($script:Case.EnableFails) { Write-Error 'Mock: System Restore is turned off by group policy'; return }
}

function Checkpoint-Computer {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Description, [Parameter(Position = 1)][string]$RestorePointType)
    $values = $script:Reg[$Key]
    $script:AtCheckpoint = [pscustomobject]@{
        Frequency   = (Format-MockValue $values $ValueName)
        LogMentions = @($script:LogLines | Where-Object { $_ -like "*$ValueName*" }).Count
    }
    if ($script:Case.Checkpoint -eq 'fail') { Write-Error 'Mock: the Volume Shadow Copy service could not create the point'; return }
    # Every scenario starts with a point from the last 24 hours, so Windows refuses a new one
    # unless the frequency value is DWORD 0. The refusal is a warning, not an error.
    if ((Format-MockValue $values $ValueName) -ne 'DWord:0') {
        Write-Warning 'Mock: A new system restore point cannot be created because one has already been created within the past 1440 minutes.'
        return
    }
    $script:Points.Add([pscustomobject]@{
        SequenceNumber   = [uint32](100 + $script:Points.Count)
        Description      = $Description
        RestorePointType = $RestorePointType
    })
}

function Get-ComputerRestorePoint {
    [CmdletBinding()]
    param([Parameter(Position = 0)][int[]]$RestorePoint, [switch]$LastStatus)
    foreach ($p in $script:Points) {
        if (-not $RestorePoint -or $RestorePoint -contains $p.SequenceNumber) { $p }
    }
}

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
function Sor([string]$Soru) { $script:Questions = $script:Questions + 1; return [bool]$script:Case.Answer }

# Fail closed: every mocked name must resolve to the mock, not to the real command
foreach ($n in $MockNames) {
    $c = @(Get-Command -Name $n -ErrorAction SilentlyContinue)[0]
    if (-not $c -or "$($c.CommandType)" -ne 'Function') { throw "The mock for $n is not active; refusing to run." }
}

# Load the installer's functions (never the mocked ones)
foreach ($name in $load) {
    . ([scriptblock]::Create($functions[$name].Extent.Text))
}

# ------------------------------------------------------------------
#  Scenarios
# ------------------------------------------------------------------
$starts = [ordered]@{
    'absent'        = $null
    'DWORD 0'       = @{ Data = 0; Kind = 'DWord' }
    'DWORD 120'     = @{ Data = 120; Kind = 'DWord' }
    'String "1440"' = @{ Data = '1440'; Kind = 'String' }
}
$outcomes = @(
    @{ Label = 'created';                          Checkpoint = 'ok';   Answer = $false; Returns = $true;  Result = 'olusturuldu' }
    @{ Label = 'checkpoint fails, user continues'; Checkpoint = 'fail'; Answer = $true;  Returns = $true;  Result = 'olusturulamadi' }
    @{ Label = 'checkpoint fails, user cancels';   Checkpoint = 'fail'; Answer = $false; Returns = $false; Result = 'vazgecildi' }
)
$scenarios = New-Object 'System.Collections.Generic.List[hashtable]'
foreach ($start in $starts.Keys) {
    foreach ($o in $outcomes) {
        $scenarios.Add(@{
            Name = "value $start; $($o.Label)"; Start = $starts[$start]
            Checkpoint = $o.Checkpoint; Answer = $o.Answer; EnableFails = $false; FailWrites = $false
            Returns = $o.Returns; Result = $o.Result
        })
    }
}
$scenarios.Add(@{
    Name = 'value DWORD 120; System Restore cannot be enabled, user cancels'; Start = @{ Data = 120; Kind = 'DWord' }
    Checkpoint = 'ok'; Answer = $false; EnableFails = $true; FailWrites = $false
    Returns = $false; Result = 'vazgecildi'
})
$scenarios.Add(@{
    Name = 'value absent; registry write denied, 24-hour limit applies, user continues'; Start = $null
    Checkpoint = 'ok'; Answer = $true; EnableFails = $false; FailWrites = $true
    Returns = $true; Result = 'olusturulamadi'
})

$passed = 0
$failed = 0
foreach ($s in $scenarios) {
    # Fresh state: the key holds one unrelated value, plus the frequency value if the scenario has one
    $script:Case = $s
    $script:Reg = @{}
    $script:Reg[$Key] = @{ 'RPSessionInterval' = (New-MockValue 1 'DWord') }
    if ($s.Start) { $script:Reg[$Key][$ValueName] = New-MockValue $s.Start.Data $s.Start.Kind }
    $script:Points.Clear()
    $script:Points.Add([pscustomobject]@{ SequenceNumber = [uint32]99; Description = 'Earlier point'; RestorePointType = 'APPLICATION_INSTALL' })
    $script:Events.Clear()
    $script:LogLines.Clear()
    $script:Violations.Clear()
    $script:Questions = 0
    $script:AtCheckpoint = $null
    $Durum = @{
        Winget = $null; Hatalar = (New-Object 'System.Collections.Generic.List[string]')
        YenidenBaslat = $false; Log = $null; Degisen = 0; Ayni = 0
    }
    $Sync = [hashtable]::Synchronized(@{
        Kuyruk = $null; Adim = 0; Toplam = 1; Durum = ''; Soru = $null; Cevap = $null
        HataSayisi = 0; YenidenBaslat = $false; Iptal = $false; Bitti = $false; GeriYuklemeNoktasi = $null
    })

    $before = Get-RegSnapshot
    $returned = @()
    $threw = $null
    try {
        # The worker runs with the default preference, not this script's 'Stop'
        $returned = @(& { $ErrorActionPreference = 'Continue'; New-GeriYuklemeNoktasi })
    } catch {
        $threw = $_.Exception.Message
    }
    $after = Get-RegSnapshot

    $fails = New-Object 'System.Collections.Generic.List[string]'
    $expectCreated = ($s.Result -eq 'olusturuldu')
    $created = ($script:Points.Count -gt 1)
    $okCount = @($script:Events | Where-Object { $_.Tur -eq 'tamam' }).Count

    # 1. Only the restore point key is touched, and the step does not throw
    # 2. A single Boolean result
    if ($script:Violations.Count) { $fails.Add('touched ' + ($script:Violations -join ', ')) }
    if ($threw) {
        $fails.Add("threw: $threw")
    } elseif (-not ($returned.Count -eq 1 -and $returned[0] -is [bool] -and $returned[0] -eq $s.Returns)) {
        $fails.Add("returned [$($returned -join ', ')], expected only $($s.Returns)")
    }
    # 3. Registry values, data and kind unchanged
    if ($after -ne $before) { $fails.Add("registry changed: [$before] -> [$after]") }
    # 4. A new point exactly when expected, made while the value was DWORD 0
    if ($created -ne $expectCreated) { $fails.Add("new restore point: $created, expected $expectCreated") }
    if ($expectCreated -and $script:AtCheckpoint -and $script:AtCheckpoint.Frequency -ne 'DWord:0') {
        $fails.Add("frequency value was $($script:AtCheckpoint.Frequency) during Checkpoint-Computer")
    }
    # 5. Success message only with a new point; ask only without one
    if ($created -and $okCount -eq 0) { $fails.Add('no [OK] message for the new point') }
    if (-not $created -and $okCount -gt 0) { $fails.Add('reported [OK] without a new restore point') }
    if ($expectCreated -and $script:Questions) { $fails.Add('asked the user although the point was created') }
    if (-not $expectCreated -and -not $script:Questions) { $fails.Add('did not ask the user after the failure') }
    # 6. Outcome for the UI
    if ($Sync.GeriYuklemeNoktasi -ne $s.Result) {
        $fails.Add("`$Sync.GeriYuklemeNoktasi is '$($Sync.GeriYuklemeNoktasi)', expected '$($s.Result)'")
    }
    # 7. The temporary value is not counted as a user setting
    if ($Durum.Degisen -ne 0 -or $Durum.Ayni -ne 0) {
        $fails.Add("summary counters changed (Degisen=$($Durum.Degisen), Ayni=$($Durum.Ayni))")
    }
    # 8. The log names the value before the checkpoint, for a manual undo if the window is closed
    if ($script:AtCheckpoint -and -not $s.FailWrites -and $script:AtCheckpoint.LogMentions -eq 0) {
        $fails.Add("the log did not name $ValueName before Checkpoint-Computer ran")
    }

    if ($fails.Count) {
        $failed = $failed + 1
        Write-Output "FAIL $($s.Name)"
        foreach ($f in $fails) { Write-Output "     - $f" }
    } else {
        $passed = $passed + 1
        Write-Output "PASS $($s.Name)"
    }
}

Write-Output ''
Write-Output "$passed passed, $failed failed"
if ($failed) { exit 1 }
