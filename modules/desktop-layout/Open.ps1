#Requires -Version 5.1
# Standalone launcher. The installer never runs this file.
$ErrorActionPreference = 'Stop'

function New-LayoutPlan([string]$Modules, [string]$ProgramFiles, [bool]$Raycast) {
    $bar = [Diagnostics.ProcessStartInfo]::new()
    $bar.FileName = Join-Path $ProgramFiles 'YASB\yasb.exe'
    $bar.WorkingDirectory = Split-Path -Parent $bar.FileName
    $bar.UseShellExecute = $false
    $profilePath = Join-Path $Modules 'desktop-layout\yasb'
    $monitor = Join-Path $Modules 'monitor-panel\bin\MonitorPanel.exe'
    # YASB splits the command before cmd expands this quoted, process-only variable.
    $bar.EnvironmentVariables['YASB_CONFIG_HOME'] = $profilePath
    $bar.EnvironmentVariables['WIN11KIT_BRIGHTNESS'] = '"' + $monitor + '"'
    $dock = [Diagnostics.ProcessStartInfo]::new()
    $dock.FileName = Join-Path $Modules 'desktop-ui\bin\DesktopPanel.exe'
    $dock.WorkingDirectory = Split-Path -Parent $dock.FileName
    $dock.UseShellExecute = $false
    if ($Raycast) { $dock.Arguments = '--raycast' }
    return [pscustomobject]@{ Bar = $bar; Dock = $dock; Monitor = $monitor; Folder = $profilePath }
}

try {
    $user = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Masaustu.bat dosyasını normal kullanıcı olarak aç. Yönetici izni gerekmiyor.'
    }
    $modules = Split-Path -Parent $PSScriptRoot
    $raycast = Get-AppxPackage -Name 'Raycast.Raycast' -ErrorAction SilentlyContinue |
        Where-Object { $_.PackageFamilyName -eq 'Raycast.Raycast_qypenmj9wpt2a' }
    $plan = New-LayoutPlan $modules $env:ProgramFiles ([bool]$raycast)
    if (!(Test-Path -LiteralPath $plan.Bar.FileName -PathType Leaf)) {
        throw 'YASB bulunamadı. Win11 Kit içinde Uygulama kur bölümünden YASB seçip kur.'
    }
    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    $running = @(Get-Process -Name yasb,DesktopPanel -ErrorAction SilentlyContinue |
        Where-Object { $_.SessionId -eq $session } | ForEach-Object { $_.ProcessName })
    if ($running.Count) {
        throw ("Zaten açık: " + ($running -join ', ') + '. Düzeni yüklemek için açık panellerden çık ve yeniden dene.')
    }
    foreach ($module in 'desktop-ui','monitor-panel') {
        $build = Join-Path $modules "$module\Build.bat"
        if (Test-Path -LiteralPath $build -PathType Leaf) {
            & $build
            if ($LASTEXITCODE) { throw "$module derlenemedi." }
        }
    }
    foreach ($file in $plan.Dock.FileName,$plan.Monitor,(Join-Path $plan.Folder 'config.yaml'),(Join-Path $plan.Folder 'styles.css')) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Dosya bulunamadı: $file. ZIP'in tamamını çıkar." }
    }
    $bar = [Diagnostics.Process]::Start($plan.Bar)
    if ($bar.WaitForExit(1200)) { throw 'YASB açılamadı. modules\desktop-layout\yasb\yasb.log dosyasına bak.' }
    [void][Diagnostics.Process]::Start($plan.Dock)
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Yellow
    exit 1
}
