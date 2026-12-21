# ==========================================================
#  R6 Ping Booster  -  Optimizador de red para Rainbow Six Siege
#  Todos los cambios se respaldan y se pueden revertir.
# ==========================================================

# ---------- Pedir permisos de administrador ----------
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$PSCommandPath`"")
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.MessageBox]::Show('Se necesitan permisos de administrador para aplicar las optimizaciones.','R6 Ping Booster') | Out-Null
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------- Archivos de la app ----------
$AppDir     = Join-Path $env:LOCALAPPDATA 'R6PingBooster'
New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
$BackupFile = Join-Path $AppDir 'respaldo.json'
$LogFile    = Join-Path $AppDir 'registro.log'

# ---------- Colores y fuentes ----------
$Bg      = [System.Drawing.Color]::FromArgb(24, 26, 32)
$Panel   = [System.Drawing.Color]::FromArgb(34, 37, 46)
$Panel2  = [System.Drawing.Color]::FromArgb(48, 52, 64)
$Accent  = [System.Drawing.Color]::FromArgb(245, 166, 35)
$Text    = [System.Drawing.Color]::FromArgb(230, 232, 238)
$Muted   = [System.Drawing.Color]::FromArgb(150, 156, 170)
$Good    = [System.Drawing.Color]::FromArgb(80, 200, 120)
$Warn    = [System.Drawing.Color]::FromArgb(240, 200, 60)
$Bad     = [System.Drawing.Color]::FromArgb(235, 80, 80)
$Font     = New-Object System.Drawing.Font('Segoe UI', 9.5)
$FontBold = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
$FontSm   = New-Object System.Drawing.Font('Segoe UI', 8.5)
$FontBig  = New-Object System.Drawing.Font('Segoe UI', 26, [System.Drawing.FontStyle]::Bold)
$FontHead = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Bold)

# ==========================================================
#  RESPALDO / RESTAURACIÓN
# ==========================================================
$script:Backup = @{}
if (Test-Path $BackupFile) {
    try {
        $raw = Get-Content $BackupFile -Raw | ConvertFrom-Json
        foreach ($p in $raw.PSObject.Properties) { $script:Backup[$p.Name] = $p.Value }
    } catch {}
}
function Save-Backup { $script:Backup | ConvertTo-Json -Depth 6 | Set-Content -Path $BackupFile -Encoding UTF8 }

function Add-BackupEntry([string]$Key, $Entry) {
    # Solo guarda el valor ORIGINAL (la primera vez que se toca)
    if (-not $script:Backup.ContainsKey($Key)) { $script:Backup[$Key] = $Entry; Save-Backup }
}

function Set-RegValue {
    param([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord')
    $key = "reg|$Path|$Name"
    if (-not $script:Backup.ContainsKey($key)) {
        $exists = $false; $old = $null; $oldType = $null
        if (Test-Path $Path) {
            $item = Get-Item -Path $Path
            if ($item.GetValueNames() -contains $Name) {
                $exists  = $true
                $old     = $item.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
                $oldType = $item.GetValueKind($Name).ToString()
            }
        }
        Add-BackupEntry $key ([pscustomobject]@{ Kind='reg'; Path=$Path; Name=$Name; Exists=$exists; Value=$old; Type=$oldType })
    }
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Restore-All {
    if ($script:Backup.Count -eq 0) { Log 'No hay cambios guardados para restaurar.'; return }
    Log '=== Restaurando configuración original ==='
    foreach ($k in @($script:Backup.Keys)) {
        $b = $script:Backup[$k]
        try {
            switch ($b.Kind) {
                'reg' {
                    if ($b.Exists) {
                        $t = 'DWord'; if ($b.Type) { $t = $b.Type }
                        if (-not (Test-Path $b.Path)) { New-Item -Path $b.Path -Force | Out-Null }
                        New-ItemProperty -Path $b.Path -Name $b.Name -Value $b.Value -PropertyType $t -Force | Out-Null
                    } else {
                        Remove-ItemProperty -Path $b.Path -Name $b.Name -ErrorAction SilentlyContinue
                    }
                }
                'dns' {
                    if ([string]::IsNullOrWhiteSpace($b.Servers)) {
                        Set-DnsClientServerAddress -InterfaceAlias $b.Alias -ResetServerAddresses -ErrorAction Stop
                    } else {
                        $list = @($b.Servers -split '[,\s]+' | Where-Object { $_ })
                        Set-DnsClientServerAddress -InterfaceAlias $b.Alias -ServerAddresses $list -ErrorAction Stop
                    }
                    Log "  DNS restaurado en $($b.Alias)"
                }
                'power'  { powercfg /setactive $b.Guid | Out-Null; Log '  Plan de energía restaurado' }
                'nicpm'  { Set-NetAdapterPowerManagement -Name $b.Name -AllowComputerToTurnOffDevice Enabled -NoRestart -ErrorAction Stop }
                'nicadv' { Set-NetAdapterAdvancedProperty -Name $b.Name -RegistryKeyword $b.Keyword -RegistryValue $b.Value -ErrorAction Stop }
            }
            $script:Backup.Remove($k)
        } catch { Log "  No se pudo restaurar ${k}: $($_.Exception.Message)" }
    }
    Save-Backup
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Log '=== Restauración completa. Reinicia tu PC. ==='
}

# ==========================================================
#  UTILIDADES
# ==========================================================
function Log([string]$msg) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg
    if ($script:LogBox) { $script:LogBox.AppendText($line + "`r`n") }
    Add-Content -Path $LogFile -Value $line -ErrorAction SilentlyContinue
    [System.Windows.Forms.Application]::DoEvents()
}
function Show-Msg([string]$text, [string]$icon = 'Information') {
    [System.Windows.Forms.MessageBox]::Show($text, 'R6 Ping Booster', 'OK', $icon) | Out-Null
}
function Ask([string]$text) {
    return ([System.Windows.Forms.MessageBox]::Show($text, 'R6 Ping Booster', 'YesNo', 'Question') -eq 'Yes')
}
function Set-Busy([bool]$b) {
    $script:tabs.Enabled = -not $b
    $script:form.UseWaitCursor = $b
    [System.Windows.Forms.Application]::DoEvents()
}
function Get-ActiveAdapters {
    Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }
}
function Test-IsWifi($a) {
    return ("$($a.PhysicalMediaType) $($a.Name) $($a.InterfaceDescription)" -match '802\.11|Wi-?Fi|Wireless|WLAN|Inal')
}

# ==========================================================
#  DIAGNÓSTICO
# ==========================================================
function Measure-Ping([string]$Target, [int]$Count = 20) {
    $p = New-Object System.Net.NetworkInformation.Ping
    $times = New-Object 'System.Collections.Generic.List[double]'
    $lost = 0
    for ($i = 0; $i -lt $Count; $i++) {
        try {
            $r = $p.Send($Target, 1000)
            if ($r.Status -eq 'Success') { $times.Add([double]$r.RoundtripTime) } else { $lost++ }
        } catch { $lost++ }
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 80
    }
    $p.Dispose()
    if ($times.Count -eq 0) {
        return [pscustomobject]@{ Target=$Target; Avg=$null; Min=$null; Max=$null; Jitter=$null; Loss=100 }
    }
    $jit = 0
    if ($times.Count -gt 1) {
        $s = 0; for ($j = 1; $j -lt $times.Count; $j++) { $s += [math]::Abs($times[$j] - $times[$j-1]) }
        $jit = $s / ($times.Count - 1)
    }
    $st = $times | Measure-Object -Average -Minimum -Maximum
    return [pscustomobject]@{
        Target = $Target; Avg = [math]::Round($st.Average, 1); Min = $st.Minimum; Max = $st.Maximum
        Jitter = [math]::Round($jit, 1); Loss = [math]::Round($lost * 100 / $Count, 0)
    }
}

$DnsServers = [ordered]@{
    'Cloudflare' = @('1.1.1.1', '1.0.0.1')
    'Google'     = @('8.8.8.8', '8.8.4.4')
    'Quad9'      = @('9.9.9.9', '149.112.112.112')
    'OpenDNS'    = @('208.67.222.222', '208.67.220.220')
}
$script:BestDns = $null

function Test-DnsSpeed {
    $domains = 'ubisoft.com', 'ubi.com', 'google.com', 'microsoft.com', 'cloudflare.com', 'discord.com'
    $list = [ordered]@{}
    $cur = $null
    $ad = Get-ActiveAdapters | Select-Object -First 1
    if ($ad) {
        $cur = (Get-DnsClientServerAddress -InterfaceAlias $ad.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Select-Object -First 1
    }
    if ($cur) { $list["Actual ($cur)"] = $cur }
    foreach ($n in $DnsServers.Keys) { if ($DnsServers[$n][0] -ne $cur) { $list[$n] = $DnsServers[$n][0] } }

    $results = @()
    foreach ($n in $list.Keys) {
        $ip = $list[$n]; $ms = @()
        foreach ($d in $domains) {
            try {
                $t = Measure-Command { Resolve-DnsName -Name $d -Server $ip -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop | Out-Null }
                $ms += $t.TotalMilliseconds
            } catch { $ms += 2000 }
            [System.Windows.Forms.Application]::DoEvents()
        }
        $avg = [math]::Round(($ms | Measure-Object -Average).Average, 1)
        $results += [pscustomobject]@{ Name = $n; IP = $ip; Ms = $avg }
    }
    return $results | Sort-Object Ms
}

# ==========================================================
#  OPTIMIZACIONES
# ==========================================================
function Opt-Nagle {
    $n = 0
    foreach ($a in Get-ActiveAdapters) {
        $p = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)"
        if (Test-Path $p) {
            Set-RegValue $p 'TcpAckFrequency' 1
            Set-RegValue $p 'TCPNoDelay' 1
            Set-RegValue $p 'TcpDelAckTicks' 0
            Log "  Nagle desactivado en: $($a.Name)"; $n++
        }
    }
    if ($n -eq 0) { Log '  No se encontró un adaptador de red activo.' }
}
function Opt-Throttle {
    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Set-RegValue $p 'NetworkThrottlingIndex' 0xffffffff
    Set-RegValue $p 'SystemResponsiveness' 10
    Log '  Limitación de red desactivada.'
}
function Opt-GamesTask {
    $p = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
    Set-RegValue $p 'GPU Priority' 8
    Set-RegValue $p 'Priority' 6
    Set-RegValue $p 'Scheduling Category' 'High' 'String'
    Set-RegValue $p 'SFIO Priority' 'High' 'String'
    Log '  Prioridad de juegos aumentada.'
}
function Opt-Tcp {
    netsh int tcp set global autotuninglevel=normal | Out-Null
    netsh int tcp set global rss=enabled | Out-Null
    Log '  Auto-ajuste TCP = normal, RSS = activado.'
}
function Opt-Dns {
    $name = 'Cloudflare'
    if ($script:BestDns) { $name = $script:BestDns }
    if ($name -like 'Actual*') { Log '  Tu DNS actual ya es el más rápido; no se cambia.'; return }
    $servers = $DnsServers[$name]
    foreach ($a in Get-ActiveAdapters) {
        $key = "dns|$($a.Name)"
        if (-not $script:Backup.ContainsKey($key)) {
            $p = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)"
            $ns = (Get-ItemProperty -Path $p -Name NameServer -ErrorAction SilentlyContinue).NameServer
            Add-BackupEntry $key ([pscustomobject]@{ Kind='dns'; Alias=$a.Name; Servers=[string]$ns })
        }
        Set-DnsClientServerAddress -InterfaceAlias $a.Name -ServerAddresses $servers -ErrorAction Stop
        Log "  DNS de $($a.Name) -> $name ($($servers -join ', '))"
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}
function Opt-Flush {
    ipconfig /flushdns | Out-Null
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Log '  Caché DNS limpiada.'
}
function Opt-Power {
    $out = (powercfg /getactivescheme) -join ' '
    $guid = [regex]::Match($out, '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}').Value
    if ($guid) { Add-BackupEntry 'power' ([pscustomobject]@{ Kind='power'; Guid=$guid }) }
    $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    powercfg /setactive $high 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        $dup = (powercfg -duplicatescheme $high) -join ' '
        $new = [regex]::Match($dup, '[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}').Value
        if ($new) { powercfg /setactive $new | Out-Null }
    }
    Log '  Plan de energía: Alto rendimiento.'
}
function Opt-Delivery {
    Set-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0
    Log '  Subida P2P de Windows Update bloqueada.'
}
function Opt-GameMode {
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1
    Set-RegValue 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
    Set-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
    Log '  Modo Juego activado y grabación en segundo plano desactivada.'
}
function Opt-R6Priority {
    foreach ($exe in 'RainbowSix.exe', 'RainbowSix_Vulkan.exe') {
        Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$exe\PerfOptions" 'CpuPriorityClass' 3
    }
    Log '  R6 se abrirá con prioridad alta de CPU.'
}
function Opt-NicPower {
    foreach ($a in Get-ActiveAdapters) {
        try {
            $pm = Get-NetAdapterPowerManagement -Name $a.Name -ErrorAction Stop
            if ("$($pm.AllowComputerToTurnOffDevice)" -eq 'Enabled') {
                Add-BackupEntry "nicpm|$($a.Name)" ([pscustomobject]@{ Kind='nicpm'; Name=$a.Name })
                Set-NetAdapterPowerManagement -Name $a.Name -AllowComputerToTurnOffDevice Disabled -NoRestart -ErrorAction Stop
                Log "  $($a.Name): ahorro de energía desactivado."
            }
        } catch {}
        foreach ($kw in '*EEE', '*InterruptModeration') {
            $prop = Get-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $kw -ErrorAction SilentlyContinue
            if ($prop -and ("$($prop.RegistryValue)" -ne '0')) {
                Add-BackupEntry "nicadv|$($a.Name)|$kw" ([pscustomobject]@{ Kind='nicadv'; Name=$a.Name; Keyword=$kw; Value="$($prop.RegistryValue)" })
                try {
                    Set-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $kw -RegistryValue 0 -ErrorAction Stop
                    Log "  $($a.Name): $($prop.DisplayName) desactivado (la red se reconecta unos segundos)."
                } catch { Log "  $($a.Name): no se pudo cambiar $kw" }
            }
        }
    }
}

$script:Opts = @(
    @{ Title='Desactivar algoritmo de Nagle'; Rec=$true; Run={ Opt-Nagle }
       Desc='Envía los paquetes del juego al instante en lugar de agruparlos. Reduce el retraso de red.' },
    @{ Title='Quitar la limitación de red de Windows'; Rec=$true; Run={ Opt-Throttle }
       Desc='Windows frena el tráfico de red cuando reproduce audio o video. Esto lo desactiva.' },
    @{ Title='Dar prioridad a los juegos'; Rec=$true; Run={ Opt-GamesTask }
       Desc='Sube la prioridad de CPU y GPU para juegos en el programador multimedia de Windows.' },
    @{ Title='Ajustes TCP óptimos'; Rec=$true; Run={ Opt-Tcp }
       Desc='Restablece el auto-ajuste TCP y RSS a sus valores óptimos (corrige ajustes dañados).' },
    @{ Title='Usar el DNS más rápido'; Rec=$true; Run={ Opt-Dns }
       Desc='Usa el DNS más rápido medido en la pestaña 1 (o Cloudflare si no mediste).' },
    @{ Title='Limpiar caché DNS'; Rec=$true; Run={ Opt-Flush }
       Desc='Borra direcciones viejas guardadas que pueden causar conexiones lentas o fallidas.' },
    @{ Title='Plan de energía Alto rendimiento'; Rec=$true; Run={ Opt-Power }
       Desc='Evita que la CPU y la red bajen su velocidad para ahorrar energía.' },
    @{ Title='Bloquear subida P2P de Windows Update'; Rec=$true; Run={ Opt-Delivery }
       Desc='Evita que tu PC use tu internet para enviar actualizaciones a otras computadoras.' },
    @{ Title='Modo Juego y sin grabación de fondo'; Rec=$true; Run={ Opt-GameMode }
       Desc='Activa el Modo Juego de Windows y apaga la grabación automática de la Xbox Game Bar.' },
    @{ Title='Prioridad alta permanente para R6'; Rec=$false; Run={ Opt-R6Priority }
       Desc='Windows abrirá RainbowSix.exe con prioridad alta de CPU cada vez que juegues.' },
    @{ Title='Tarjeta de red sin ahorro de energía'; Rec=$true; Run={ Opt-NicPower }
       Desc='Desactiva el ahorro de energía, Ethernet de bajo consumo y moderación de interrupciones.' }
)

# ==========================================================
#  SERVIDOR DE R6 (GameSettings.ini)
# ==========================================================
# Nombres amigables para regiones de AWS (GameLift) y Azure (PlayFab)
$RegionNames = @{
    'us-east-1'='EE.UU. Este (Virginia)'; 'us-east-2'='EE.UU. Este (Ohio)'; 'us-west-1'='EE.UU. Oeste (California)'
    'us-west-2'='EE.UU. Oeste (Oregón)'; 'ca-central-1'='Canadá'; 'mx-central-1'='México'; 'sa-east-1'='Brasil (São Paulo)'
    'eu-west-1'='Europa (Irlanda)'; 'eu-west-2'='Europa (Londres)'; 'eu-west-3'='Europa (París)'
    'eu-central-1'='Europa (Fráncfort)'; 'eu-north-1'='Europa (Estocolmo)'; 'ap-northeast-1'='Japón (Tokio)'
    'ap-northeast-2'='Corea (Seúl)'; 'ap-east-1'='Hong Kong'; 'ap-southeast-1'='Singapur'
    'ap-southeast-2'='Australia (Sídney)'; 'ap-south-1'='India (Bombay)'; 'me-south-1'='Medio Oriente (Baréin)'
    'me-central-1'='Emiratos Árabes'; 'af-south-1'='Sudáfrica (Ciudad del Cabo)'
    'eastus'='EE.UU. Este'; 'centralus'='EE.UU. Centro'; 'southcentralus'='EE.UU. Centro-Sur (Texas)'
    'westus'='EE.UU. Oeste'; 'brazilsouth'='Brasil'; 'northeurope'='Europa Norte'; 'westeurope'='Europa Oeste'
    'eastasia'='Asia Este'; 'southeastasia'='Asia Sudeste'; 'australiaeast'='Australia'; 'japaneast'='Japón'
    'southafricanorth'='Sudáfrica'; 'uaenorth'='Emiratos Árabes'
}
# Lista de respaldo si el archivo no trae la lista de regiones
$FallbackDataCenters = @('default','GameLift-US-East-1','GameLift-US-East-2','GameLift-US-West-1','GameLift-US-West-2',
    'GameLift-SA-East-1','GameLift-EU-West-1','GameLift-EU-Central-1','GameLift-AP-Northeast-1',
    'GameLift-AP-Southeast-1','GameLift-AP-Southeast-2','GameLift-ME-South-1','GameLift-AF-South-1')

function Get-AwsRegion([string]$value) {
    $m = [regex]::Match($value, '(?i)gamelift[-_/ ]*([a-z]{2}-[a-z]+-\d)')
    if ($m.Success) { return $m.Groups[1].Value.ToLower() }
    return $null
}
function Get-DataCenterLabel([string]$value) {
    if ($value -eq 'default') { return 'Automático (según ping)' }
    $aws = Get-AwsRegion $value
    if ($aws) { if ($RegionNames.ContainsKey($aws)) { return "$($RegionNames[$aws])  ·  GameLift" } else { return "$aws  ·  GameLift" } }
    $az = ($value -replace '(?i)^playfab/', '').ToLower()
    if ($RegionNames.ContainsKey($az)) { return "$($RegionNames[$az])  ·  PlayFab" }
    return $value
}

function Find-R6Profiles {
    $docs = [Environment]::GetFolderPath('MyDocuments')
    $roots = @(
        (Join-Path $docs 'My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'Documents\My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'OneDrive\Documents\My Games\Rainbow Six - Siege'),
        (Join-Path $env:USERPROFILE 'OneDrive\Documentos\My Games\Rainbow Six - Siege')
    ) | Select-Object -Unique
    $found = @()
    foreach ($r in $roots) {
        if (Test-Path $r) {
            Get-ChildItem -Path $r -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $ini = Join-Path $_.FullName 'GameSettings.ini'
                if (Test-Path $ini) { $found += $ini }
            }
        }
    }
    return $found | Select-Object -Unique
}
function Get-DataCenter([string]$ini) {
    $m = Select-String -Path $ini -Pattern '^\s*DataCenterHint\s*=\s*(.*)$' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($m) { return $m.Matches[0].Groups[1].Value.Trim() }
    return $null
}
# Lee la lista de regiones que el propio juego escribe como comentarios (;DataCenterHint => ...)
function Get-DataCenterOptions([string]$ini) {
    $opts = New-Object 'System.Collections.Generic.List[string]'
    $lines = [IO.File]::ReadAllLines($ini)
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*;\s*DataCenterHint') { $start = $i; break } }
    if ($start -ge 0) {
        for ($i = $start + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -notmatch '^\s*;') { break }
            $v = ($lines[$i] -replace '^\s*;\s*', '') -replace '\(.*\)', ''
            $v = ($v.Trim() -split '\s+')[0]
            if ($v -and -not $opts.Contains($v)) { $opts.Add($v) }
        }
    }
    if ($opts.Count -eq 0) { foreach ($v in $FallbackDataCenters) { $opts.Add($v) } }
    if (-not $opts.Contains('default')) { $opts.Insert(0, 'default') }
    $cur = Get-DataCenter $ini
    if ($cur -and -not $opts.Contains($cur)) { $opts.Add($cur) }
    return $opts
}
function Set-DataCenter([string]$ini, [string]$value) {
    $bytes = [IO.File]::ReadAllBytes($ini)
    $enc = New-Object System.Text.UTF8Encoding($false)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = [System.Text.Encoding]::Unicode }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($true) }
    $text = [IO.File]::ReadAllText($ini)

    $bak = "$ini.respaldo"
    if (-not (Test-Path $bak)) { Copy-Item $ini $bak }

    $nl = "`n"; if ($text -match "`r`n") { $nl = "`r`n" }
    if ($text -match '(?m)^\s*DataCenterHint\s*=') {
        $rx = New-Object System.Text.RegularExpressions.Regex('(?m)^(\s*DataCenterHint\s*=)[^\r\n]*')
        $text = $rx.Replace($text, { param($m) $m.Groups[1].Value + $value }, 1)
    } elseif ($text -match '(?m)^\[ONLINE\]') {
        $rx = New-Object System.Text.RegularExpressions.Regex('(?m)^\[ONLINE\][ \t]*(?=\r?$)')
        $text = $rx.Replace($text, "[ONLINE]$($nl)DataCenterHint=$value", 1)
    } else {
        $text = $text + "$nl[ONLINE]$($nl)DataCenterHint=$value$nl"
    }
    $fi = Get-Item $ini
    $ro = $fi.IsReadOnly
    if ($ro) { $fi.IsReadOnly = $false }
    [IO.File]::WriteAllText($ini, $text, $enc)
    if ($ro) { $fi.IsReadOnly = $true }
    return $value
}

# Latencia a un servidor GameLift: tiempo de conexión TCP al endpoint regional de AWS (≈ ping)
function Measure-RegionPing([string]$region) {
    $hostName = "gamelift.$region.amazonaws.com"
    try { $ip = [System.Net.Dns]::GetHostAddresses($hostName) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1 }
    catch { return $null }
    if (-not $ip) { return $null }
    $best = $null
    for ($i = 0; $i -lt 4; $i++) {
        $c = New-Object System.Net.Sockets.TcpClient
        try {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $t = $c.ConnectAsync($ip, 443)
            $done = $t.Wait(1500)
            $sw.Stop()
            if ($done -and $c.Connected) {
                $ms = $sw.Elapsed.TotalMilliseconds
                if ($null -eq $best -or $ms -lt $best) { $best = $ms }
            }
        } catch {} finally { $c.Close() }
        [System.Windows.Forms.Application]::DoEvents()
    }
    if ($null -eq $best) { return $null }
    return [math]::Round($best, 0)
}

# ==========================================================
#  INTERFAZ
# ==========================================================
function New-Lbl($text, $x, $y, $w, $h, $font = $Font, $color = $Text) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.Size = New-Object System.Drawing.Size($w, $h); $l.Font = $font; $l.ForeColor = $color
    $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}
function New-Btn($text, $x, $y, $w = 210, $h = 38, [switch]$Primary) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.Font = $FontBold
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    if ($Primary) { $b.BackColor = $Accent; $b.ForeColor = [System.Drawing.Color]::Black }
    else { $b.BackColor = $Panel2; $b.ForeColor = $Text }
    return $b
}
function New-Page($title) {
    $tp = New-Object System.Windows.Forms.TabPage
    $tp.Text = $title; $tp.BackColor = $Panel; $tp.ForeColor = $Text
    return $tp
}

$script:form = New-Object System.Windows.Forms.Form
$form.Text = 'R6 Ping Booster'
$form.Size = New-Object System.Drawing.Size(990, 740)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $Bg
$form.ForeColor = $Text
$form.Font = $Font

$form.Controls.Add((New-Lbl 'R6 PING BOOSTER' 16 10 400 36 $FontHead $Accent))
$form.Controls.Add((New-Lbl 'Optimizador de red para Rainbow Six Siege  ·  todos los cambios se pueden revertir' 18 46 700 20 $FontSm $Muted))

$script:tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(12, 72)
$tabs.Size = New-Object System.Drawing.Size(950, 450)
$tabs.DrawMode = 'OwnerDrawFixed'
$tabs.SizeMode = 'Fixed'
$tabs.ItemSize = New-Object System.Drawing.Size(185, 34)
$tabs.Add_DrawItem({
    param($s, $e)
    $sel = ($e.Index -eq $s.SelectedIndex)
    $bgc = $Panel2; $fgc = $Text
    if ($sel) { $bgc = $Accent; $fgc = [System.Drawing.Color]::Black }
    $e.Graphics.FillRectangle((New-Object System.Drawing.SolidBrush $bgc), $e.Bounds)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $rect = New-Object System.Drawing.RectangleF($e.Bounds.X, $e.Bounds.Y, $e.Bounds.Width, $e.Bounds.Height)
    $e.Graphics.DrawString($s.TabPages[$e.Index].Text, $FontBold, (New-Object System.Drawing.SolidBrush $fgc), $rect, $sf)
})
$form.Controls.Add($tabs)

# ---------- Registro ----------
$form.Controls.Add((New-Lbl 'Registro de actividad' 14 528 300 20 $FontBold $Muted))
$script:LogBox = New-Object System.Windows.Forms.TextBox
$LogBox.Multiline = $true; $LogBox.ReadOnly = $true; $LogBox.ScrollBars = 'Vertical'
$LogBox.Location = New-Object System.Drawing.Point(12, 550)
$LogBox.Size = New-Object System.Drawing.Size(950, 135)
$LogBox.BackColor = [System.Drawing.Color]::FromArgb(16, 17, 22)
$LogBox.ForeColor = $Muted; $LogBox.BorderStyle = 'FixedSingle'
$LogBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$form.Controls.Add($LogBox)

# ==========================================================
#  PESTAÑA 1: DIAGNÓSTICO
# ==========================================================
$tpDiag = New-Page '1. Diagnóstico'
$tabs.TabPages.Add($tpDiag)

$btnTest = New-Btn 'Probar mi conexión' 14 14 200 38 -Primary
$btnDns  = New-Btn 'Medir velocidad de DNS' 224 14 200 38
$tpDiag.Controls.AddRange(@($btnTest, $btnDns))

$lv = New-Object System.Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $false
$lv.Location = New-Object System.Drawing.Point(14, 62)
$lv.Size = New-Object System.Drawing.Size(560, 170)
$lv.BackColor = $Bg; $lv.ForeColor = $Text; $lv.BorderStyle = 'None'
foreach ($c in @(@('Destino',170), @('Promedio',78), @('Mín',60), @('Máx',60), @('Jitter',70), @('Pérdida',70))) {
    [void]$lv.Columns.Add($c[0], $c[1])
}
$tpDiag.Controls.Add($lv)

$lblVerdict = New-Lbl 'Presiona "Probar mi conexión" para analizar tu red (tarda unos 20 segundos).' 14 242 560 150 $Font $Text
$tpDiag.Controls.Add($lblVerdict)

# Monitor en vivo
$tpDiag.Controls.Add((New-Lbl 'MONITOR DE PING EN VIVO' 595 14 320 20 $FontBold $Accent))
$tpDiag.Controls.Add((New-Lbl 'Servidor a medir:' 595 40 110 20 $FontSm $Muted))
$txtHost = New-Object System.Windows.Forms.TextBox
$txtHost.Text = '1.1.1.1'; $txtHost.Location = New-Object System.Drawing.Point(705, 37)
$txtHost.Size = New-Object System.Drawing.Size(120, 24)
$txtHost.BackColor = $Panel2; $txtHost.ForeColor = $Text; $txtHost.BorderStyle = 'FixedSingle'
$tpDiag.Controls.Add($txtHost)
$btnLive = New-Btn 'Iniciar' 835 34 90 30 -Primary
$tpDiag.Controls.Add($btnLive)
$lblLive = New-Lbl '-- ms' 595 70 330 50 $FontBig $Muted
$lblLive.TextAlign = 'MiddleCenter'
$tpDiag.Controls.Add($lblLive)
$lblLiveStats = New-Lbl '' 595 122 330 20 $FontSm $Muted
$lblLiveStats.TextAlign = 'MiddleCenter'
$tpDiag.Controls.Add($lblLiveStats)

$graph = New-Object System.Windows.Forms.Panel
$graph.Location = New-Object System.Drawing.Point(595, 148)
$graph.Size = New-Object System.Drawing.Size(330, 160)
$graph.BackColor = $Bg
$graph.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($graph, $true, $null)
$tpDiag.Controls.Add($graph)
$tpDiag.Controls.Add((New-Lbl 'Déjalo corriendo mientras juegas para ver picos y pérdidas (últimos 60 s).' 595 314 330 40 $FontSm $Muted))

$script:LiveHist = New-Object 'System.Collections.Generic.List[double]'
$graph.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $w = $s.Width; $h = $s.Height
    $gridPen = New-Object System.Drawing.Pen($Panel2, 1)
    for ($k = 1; $k -lt 4; $k++) { $g.DrawLine($gridPen, 0, [int]($h * $k / 4), $w, [int]($h * $k / 4)) }
    $vals = $script:LiveHist
    if ($vals.Count -lt 2) { return }
    $ok = @($vals | Where-Object { $_ -ge 0 })
    $max = 50
    if ($ok.Count -gt 0) { $max = [math]::Max(50, ($ok | Measure-Object -Maximum).Maximum * 1.25) }
    $pts = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    $step = $w / 59.0
    for ($i = 0; $i -lt $vals.Count; $i++) {
        $x = $w - ($vals.Count - 1 - $i) * $step
        $v = $vals[$i]
        if ($v -lt 0) {
            $g.FillRectangle((New-Object System.Drawing.SolidBrush $Bad), [float]($x - 2), 0, 4, $h)
            $y = 2
        } else { $y = $h - ($v / $max) * ($h - 4) - 2 }
        $pts.Add((New-Object System.Drawing.PointF([float]$x, [float]$y)))
    }
    $g.DrawLines((New-Object System.Drawing.Pen($Accent, 2)), $pts.ToArray())
    $g.DrawString(("{0:N0} ms" -f $max), $FontSm, (New-Object System.Drawing.SolidBrush $Muted), 4, 2)
})

$script:LivePinger = New-Object System.Net.NetworkInformation.Ping
$script:LiveTask = $null
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({
    if ($null -ne $script:LiveTask) {
        if (-not $script:LiveTask.IsCompleted) { return }
        $v = -1
        if (-not $script:LiveTask.IsFaulted) {
            $r = $script:LiveTask.Result
            if ($r.Status -eq 'Success') { $v = [double]$r.RoundtripTime }
        }
        $script:LiveHist.Add($v)
        if ($script:LiveHist.Count -gt 60) { $script:LiveHist.RemoveAt(0) }
        if ($v -lt 0) { $lblLive.Text = 'PERDIDO'; $lblLive.ForeColor = $Bad }
        else {
            $lblLive.Text = "$v ms"
            if ($v -lt 50) { $lblLive.ForeColor = $Good } elseif ($v -lt 100) { $lblLive.ForeColor = $Warn } else { $lblLive.ForeColor = $Bad }
        }
        $ok = @($script:LiveHist | Where-Object { $_ -ge 0 })
        $lost = $script:LiveHist.Count - $ok.Count
        if ($ok.Count -gt 0) {
            $st = $ok | Measure-Object -Average -Maximum
            $lblLiveStats.Text = ('Promedio {0:N0} ms  ·  Máx {1:N0} ms  ·  Perdidos {2}' -f $st.Average, $st.Maximum, $lost)
        }
        $graph.Invalidate()
    }
    try { $script:LiveTask = $script:LivePinger.SendPingAsync($txtHost.Text.Trim(), 1000) } catch { $script:LiveTask = $null }
})
$btnLive.Add_Click({
    if ($timer.Enabled) {
        $timer.Stop(); $btnLive.Text = 'Iniciar'
    } else {
        $script:LiveHist.Clear(); $script:LiveTask = $null
        $timer.Start(); $btnLive.Text = 'Detener'
    }
})

$btnTest.Add_Click({
    Set-Busy $true
    $lv.Items.Clear()
    $lblVerdict.Text = 'Midiendo... no uses internet mientras tanto.'
    Log '=== Diagnóstico de conexión ==='
    $adapters = @(Get-ActiveAdapters)
    $wifi = $false
    foreach ($a in $adapters) { if (Test-IsWifi $a) { $wifi = $true }; Log "  Adaptador activo: $($a.Name) ($($a.LinkSpeed))" }

    $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop
    $targets = @()
    if ($gw) { $targets += @{ Label = "Tu router ($gw)"; Host = $gw } }
    $targets += @{ Label = 'Cloudflare (1.1.1.1)'; Host = '1.1.1.1' }
    $targets += @{ Label = 'Google (8.8.8.8)';     Host = '8.8.8.8' }
    $targets += @{ Label = 'Quad9 (9.9.9.9)';      Host = '9.9.9.9' }

    $res = @{}
    foreach ($t in $targets) {
        Log "  Midiendo $($t.Label)..."
        $m = Measure-Ping $t.Host 20
        $res[$t.Label] = $m
        $it = New-Object System.Windows.Forms.ListViewItem($t.Label)
        if ($null -eq $m.Avg) {
            [void]$it.SubItems.AddRange(@('sin resp.', '-', '-', '-', "$($m.Loss)%"))
        } else {
            [void]$it.SubItems.AddRange(@("$($m.Avg) ms", "$($m.Min)", "$($m.Max)", "$($m.Jitter) ms", "$($m.Loss)%"))
        }
        [void]$lv.Items.Add($it)
        [System.Windows.Forms.Application]::DoEvents()
    }

    # Veredicto
    $msgs = @()
    $gwRes = $null; if ($gw) { $gwRes = $res["Tu router ($gw)"] }
    $net = @($res.Values | Where-Object { $_.Target -ne $gw -and $null -ne $_.Avg })
    $bestNet = $net | Sort-Object Avg | Select-Object -First 1
    $maxLoss = ($res.Values | Measure-Object -Property Loss -Maximum).Maximum
    if ($wifi) { $msgs += '• Estás por Wi-Fi. Conectarte por cable Ethernet es el cambio que más baja el ping y los picos.' }
    if ($gwRes -and $null -ne $gwRes.Avg -and ($gwRes.Avg -gt 5 -or $gwRes.Jitter -gt 3)) {
        $msgs += "• Tu red local agrega $($gwRes.Avg) ms (jitter $($gwRes.Jitter) ms). Lo normal por cable es 1-2 ms: revisa Wi-Fi, cable o router."
    }
    if ($maxLoss -gt 0) { $msgs += "• Hay pérdida de paquetes (hasta $maxLoss%). Reinicia el router y revisa el cable; si sigue, llama a tu proveedor." }
    if ($bestNet -and $bestNet.Jitter -gt 8) { $msgs += '• Jitter alto: algo está usando tu internet (descargas, streaming u otra persona en tu red).' }
    if ($bestNet -and $bestNet.Avg -gt 60) { $msgs += '• Latencia a internet alta: puede ser tu proveedor o la distancia. Elige el servidor más cercano en la pestaña 3.' }
    if ($msgs.Count -eq 0) {
        $lblVerdict.ForeColor = $Good
        $lblVerdict.Text = '✔ Tu conexión se ve bien: baja latencia, sin pérdidas y jitter estable. Aplica las optimizaciones de la pestaña 2 para exprimirla.'
    } else {
        $lblVerdict.ForeColor = $Warn
        $lblVerdict.Text = ($msgs -join "`n")
    }
    Log '=== Diagnóstico terminado ==='
    Set-Busy $false
})

$btnDns.Add_Click({
    Set-Busy $true
    Log '=== Midiendo velocidad de DNS ==='
    $r = Test-DnsSpeed
    foreach ($x in $r) { Log ("  {0,-24} {1,7} ms" -f $x.Name, $x.Ms) }
    $best = $r | Select-Object -First 1
    $script:BestDns = $best.Name
    Log "  El más rápido: $($best.Name). Se usará al aplicar 'Usar el DNS más rápido'."
    Set-Busy $false
    Show-Msg "DNS más rápido para ti: $($best.Name) ($($best.Ms) ms).`n`nSe usará cuando apliques la optimización 'Usar el DNS más rápido' en la pestaña 2."
})

# ==========================================================
#  PESTAÑA 2: OPTIMIZAR
# ==========================================================
$tpOpt = New-Page '2. Optimizar'
$tabs.TabPages.Add($tpOpt)

$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Location = New-Object System.Drawing.Point(10, 10)
$flow.Size = New-Object System.Drawing.Size(610, 395)
$flow.FlowDirection = 'TopDown'; $flow.WrapContents = $false; $flow.AutoScroll = $true
$flow.BackColor = $Panel
$tpOpt.Controls.Add($flow)

$script:OptChecks = @()
foreach ($o in $script:Opts) {
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Text = $o.Title; $cb.Font = $FontBold; $cb.ForeColor = $Text
    $cb.AutoSize = $false; $cb.Size = New-Object System.Drawing.Size(570, 22)
    $cb.Checked = $o.Rec; $cb.Tag = $o
    $cb.Margin = New-Object System.Windows.Forms.Padding(4, 6, 0, 0)
    $d = New-Lbl $o.Desc 0 0 560 18 $FontSm $Muted
    $d.Margin = New-Object System.Windows.Forms.Padding(24, 0, 0, 4)
    $flow.Controls.Add($cb); $flow.Controls.Add($d)
    $script:OptChecks += $cb
}

$btnRec     = New-Btn 'Marcar recomendadas' 640 12 280 36
$btnApply   = New-Btn 'APLICAR SELECCIONADAS' 640 56 280 46 -Primary
$btnRestore = New-Btn 'Restaurar todo como estaba' 640 110 280 36
$tpOpt.Controls.AddRange(@($btnRec, $btnApply, $btnRestore))
$tpOpt.Controls.Add((New-Lbl 'HERRAMIENTAS RÁPIDAS' 640 166 280 20 $FontBold $Accent))
$btnKill  = New-Btn 'Cerrar apps que usan internet' 640 190 280 36
$btnGame  = New-Btn 'Subir prioridad de R6 (abierto)' 640 232 280 36
$btnReset = New-Btn 'Flush DNS + Winsock reset (reinicia)' 640 274 280 36
$tpOpt.Controls.AddRange(@($btnKill, $btnGame, $btnReset))
$tpOpt.Controls.Add((New-Lbl 'Tip: ejecuta primero el diagnóstico y la medición de DNS en la pestaña 1. Reinicia la PC después de aplicar.' 640 320 280 60 $FontSm $Muted))

$btnRec.Add_Click({ foreach ($cb in $script:OptChecks) { $cb.Checked = [bool]$cb.Tag.Rec } })

$btnApply.Add_Click({
    $sel = @($script:OptChecks | Where-Object { $_.Checked })
    if ($sel.Count -eq 0) { Show-Msg 'Selecciona al menos una optimización.'; return }
    Set-Busy $true
    Log '=== Aplicando optimizaciones ==='
    foreach ($cb in $sel) {
        $o = $cb.Tag
        Log "> $($o.Title)"
        try { & $o.Run } catch { Log "  Error: $($_.Exception.Message)" }
    }
    Log "=== Listo. Respaldo guardado en $BackupFile ==="
    Set-Busy $false
    Show-Msg "Optimizaciones aplicadas.`n`nReinicia tu PC para que todos los cambios tengan efecto.`nSi algo no te gusta, usa 'Restaurar todo como estaba'."
})

$btnRestore.Add_Click({
    if (-not (Ask '¿Revertir todos los cambios que hizo esta app a como estaban originalmente?')) { return }
    Set-Busy $true; Restore-All; Set-Busy $false
    Show-Msg 'Configuración original restaurada. Reinicia tu PC.'
})

$BgApps = 'OneDrive', 'Dropbox', 'GoogleDriveFS', 'MEGAsync', 'iCloudDrive', 'qbittorrent', 'uTorrent', 'BitTorrent', 'Deluge', 'transmission-qt', 'Free Download Manager', 'IDMan'
$btnKill.Add_Click({
    $procs = @(Get-Process -Name $BgApps -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) {
        Show-Msg "No hay apps de descargas/sincronización abiertas.`n`nRecuerda pausar descargas en Steam, Ubisoft Connect, Epic o Battle.net antes de jugar."
        return
    }
    $names = ($procs | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
    if (Ask "Se cerrarán estas apps que consumen internet:`n`n$names`n`n¿Continuar?") {
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Log "  Apps cerradas: $names"
    }
})

$btnGame.Add_Click({
    $procs = @(Get-Process -Name 'RainbowSix', 'RainbowSix_Vulkan', 'RainbowSix_BE' -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { Show-Msg 'Abre Rainbow Six Siege primero y vuelve a presionar este botón.'; return }
    foreach ($p in $procs) {
        try { $p.PriorityClass = 'High'; Log "  $($p.ProcessName): prioridad alta." }
        catch { Log "  $($p.ProcessName): el anticheat no permite cambiarla en vivo. Usa la opción 'Prioridad alta permanente para R6'." }
    }
})

$btnReset.Add_Click({
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) {
        Show-Msg 'Cierra Rainbow Six Siege por completo antes de reparar la red.' 'Warning'; return
    }
    if (-not (Ask "Se ejecutará:`n`n  ipconfig /flushdns`n  netsh winsock reset`n`nSoluciona pérdida de paquetes y picos causados por una red dañada (programas, VPNs). Tendrás que reiniciar la PC. ¿Continuar?")) { return }
    Set-Busy $true
    Log '=== Reparando red (flushdns + winsock reset) ==='
    ipconfig /flushdns | Out-Null;  Log '  Caché DNS limpiada.'
    netsh winsock reset | Out-Null; Log '  Winsock restablecido.'
    Set-Busy $false
    if (Ask '¿Reiniciar la PC ahora?') { Restart-Computer -Force }
})

# ==========================================================
#  PESTAÑA 3: SERVIDOR DE R6
# ==========================================================
$tpSrv = New-Page '3. Servidor de R6'
$tabs.TabPages.Add($tpSrv)

$tpSrv.Controls.Add((New-Lbl 'Paso 1: revisa que los servidores de Ubisoft estén bien. Paso 2: mide el ping a cada región y guarda la más baja.' 14 10 910 20 $Font $Text))

$btnStatus = New-Btn 'Ver estado de servidores' 14 36 200 32
$tpSrv.Controls.Add($btnStatus)
$tpSrv.Controls.Add((New-Lbl 'Si aparece "Degradado" o "Mantenimiento", espera a que vuelva a la normalidad: el lag es de Ubisoft, no tuyo.' 222 42 700 20 $FontSm $Muted))

$tpSrv.Controls.Add((New-Lbl 'Perfil:' 14 82 50 22 $FontBold $Muted))
$cbProfile = New-Object System.Windows.Forms.ComboBox
$cbProfile.DropDownStyle = 'DropDownList'
$cbProfile.Location = New-Object System.Drawing.Point(66, 79); $cbProfile.Size = New-Object System.Drawing.Size(340, 24)
$cbProfile.BackColor = $Panel2; $cbProfile.ForeColor = $Text; $cbProfile.FlatStyle = 'Flat'
$tpSrv.Controls.Add($cbProfile)
$btnFind = New-Btn 'Buscar' 412 76 80 30
$tpSrv.Controls.Add($btnFind)
$tpSrv.Controls.Add((New-Lbl 'Actual:' 506 82 55 22 $FontBold $Muted))
$lblCur = New-Lbl '-' 562 82 360 22 $FontBold $Accent
$tpSrv.Controls.Add($lblCur)

$lvSrv = New-Object System.Windows.Forms.ListView
$lvSrv.View = 'Details'; $lvSrv.FullRowSelect = $true; $lvSrv.MultiSelect = $false; $lvSrv.HideSelection = $false
$lvSrv.Location = New-Object System.Drawing.Point(14, 116)
$lvSrv.Size = New-Object System.Drawing.Size(600, 280)
$lvSrv.BackColor = $Bg; $lvSrv.ForeColor = $Text; $lvSrv.BorderStyle = 'None'
[void]$lvSrv.Columns.Add('Región', 270); [void]$lvSrv.Columns.Add('Valor en el archivo', 220); [void]$lvSrv.Columns.Add('Ping', 90)
$tpSrv.Controls.Add($lvSrv)

$btnPingSrv = New-Btn 'MEDIR PING A CADA REGIÓN' 630 116 290 42 -Primary
$btnSave    = New-Btn 'Guardar región seleccionada' 630 166 290 36
$btnDefault = New-Btn 'Volver a automático (default)' 630 208 290 36
$btnFolder  = New-Btn 'Abrir carpeta del archivo' 630 250 290 36
$tpSrv.Controls.AddRange(@($btnPingSrv, $btnSave, $btnDefault, $btnFolder))
$tpSrv.Controls.Add((New-Lbl "La lista sale de tu GameSettings.ini. El ping se mide a las regiones GameLift (AWS). Cierra el juego antes de guardar; después revisa tu ping en el marcador de la partida. Si empeora, vuelve a automático." 630 294 290 100 $FontSm $Muted))

$script:IniList = @()
function Refresh-Profiles {
    $cbProfile.Items.Clear(); $lvSrv.Items.Clear()
    $script:IniList = @(Find-R6Profiles)
    if ($script:IniList.Count -eq 0) {
        $lblCur.Text = 'No se encontró GameSettings.ini (abre R6 una vez)'
        return
    }
    foreach ($ini in $script:IniList) { [void]$cbProfile.Items.Add((Split-Path (Split-Path $ini -Parent) -Leaf)) }
    $cbProfile.SelectedIndex = 0
}
function Load-Regions {
    $lvSrv.Items.Clear()
    $i = $cbProfile.SelectedIndex
    if ($i -lt 0) { return }
    $ini = $script:IniList[$i]
    $cur = Get-DataCenter $ini
    if ($cur) { $lblCur.Text = "$cur" } else { $lblCur.Text = '(no definido = automático)' }
    foreach ($v in (Get-DataCenterOptions $ini)) {
        $it = New-Object System.Windows.Forms.ListViewItem((Get-DataCenterLabel $v))
        [void]$it.SubItems.Add($v); [void]$it.SubItems.Add('')
        $it.Tag = $v
        if ($v -eq $cur) { $it.ForeColor = $Accent; $it.Selected = $true }
        [void]$lvSrv.Items.Add($it)
    }
}
function Save-Region([string]$value) {
    $i = $cbProfile.SelectedIndex
    if ($i -lt 0) { Show-Msg 'No hay perfil de R6 seleccionado.'; return }
    if (Get-Process -Name 'RainbowSix*' -ErrorAction SilentlyContinue) {
        Show-Msg 'Cierra Rainbow Six Siege por completo primero; si no, el juego sobrescribe el cambio al salir.' 'Warning'; return
    }
    try {
        $v = Set-DataCenter $script:IniList[$i] $value
        Log "  Servidor de R6 cambiado a: DataCenterHint=$v"
        Load-Regions
        Show-Msg "Guardado: DataCenterHint=$v`n`nAbre Siege, entra a una partida y revisa tu ping en el marcador."
    } catch {
        Log "  Error al guardar servidor: $($_.Exception.Message)"
        Show-Msg "No se pudo guardar: $($_.Exception.Message)" 'Error'
    }
}

$cbProfile.Add_SelectedIndexChanged({ Load-Regions })
$btnFind.Add_Click({ Refresh-Profiles })
$btnStatus.Add_Click({ Start-Process 'https://www.ubisoft.com/en-us/game/rainbow-six/siege/status' })
$btnFolder.Add_Click({
    $i = $cbProfile.SelectedIndex
    if ($i -ge 0) { Start-Process explorer.exe (Split-Path $script:IniList[$i] -Parent) }
})
$btnSave.Add_Click({
    if ($lvSrv.SelectedItems.Count -eq 0) { Show-Msg 'Selecciona una región de la lista.'; return }
    Save-Region ([string]$lvSrv.SelectedItems[0].Tag)
})
$btnDefault.Add_Click({ Save-Region 'default' })

$btnPingSrv.Add_Click({
    if ($lvSrv.Items.Count -eq 0) { Show-Msg 'No hay regiones cargadas. Presiona "Buscar".'; return }
    Set-Busy $true
    Log '=== Midiendo ping a regiones de R6 ==='
    $bestItem = $null; $bestMs = $null
    foreach ($it in $lvSrv.Items) {
        $aws = Get-AwsRegion ([string]$it.Tag)
        if (-not $aws) { $it.SubItems[2].Text = '—'; continue }
        $it.SubItems[2].Text = '...'
        [System.Windows.Forms.Application]::DoEvents()
        $ms = Measure-RegionPing $aws
        if ($null -eq $ms) { $it.SubItems[2].Text = 'sin resp.'; continue }
        $it.SubItems[2].Text = "$ms ms"
        $it.UseItemStyleForSubItems = $false
        if ($ms -lt 60) { $it.SubItems[2].ForeColor = $Good } elseif ($ms -lt 120) { $it.SubItems[2].ForeColor = $Warn } else { $it.SubItems[2].ForeColor = $Bad }
        Log ("  {0,-28} {1} ms" -f $it.Tag, $ms)
        if ($null -eq $bestMs -or $ms -lt $bestMs) { $bestMs = $ms; $bestItem = $it }
    }
    Set-Busy $false
    if ($bestItem) {
        foreach ($it in $lvSrv.Items) { $it.Selected = $false }
        $bestItem.Selected = $true; $bestItem.EnsureVisible()
        Log "  Mejor región: $($bestItem.Tag) ($bestMs ms)"
        if (Ask "La región con menor ping es:`n`n$($bestItem.Text)`n$($bestItem.Tag)  ($bestMs ms)`n`n¿Guardarla como tu servidor?") {
            Save-Region ([string]$bestItem.Tag)
        }
    } else {
        Show-Msg "No se pudo medir ninguna región GameLift de tu lista (tu archivo usa regiones PlayFab o no hubo respuesta).`n`nPrueba un par de regiones cercanas y compara el ping en el marcador del juego."
    }
})

# ==========================================================
#  PESTAÑA 4: CONSEJOS
# ==========================================================
$tpTips = New-Page '4. Consejos'
$tabs.TabPages.Add($tpTips)
$tips = @"
LO QUE MÁS BAJA EL PING (en orden de impacto)

1.  Cable Ethernet en lugar de Wi-Fi. Elimina picos y pérdidas. Si no puedes, usa la banda de 5 GHz y acércate al router.
2.  Servidor correcto (pestaña 3). Jugar en un data center lejano suma 50-150 ms sin importar tu internet.
3.  Nadie más descargando. Streaming 4K, descargas de juegos, actualizaciones o subidas a la nube en tu casa disparan el ping.
4.  QoS / SQM en tu router. Si tu router lo tiene, actívalo y prioriza tu PC. Reduce el "bufferbloat" (el ping que sube cuando la red se llena).
     Mide tu bufferbloat gratis en: waveform.com/tools/bufferbloat
5.  Reinicia el router y el módem una vez por semana.
6.  Desactiva VPNs y proxys mientras juegas (salvo que un VPN de juego te dé mejor ruta, lo cual es raro).
7.  Si el ping a internet ya es alto en el diagnóstico (con cable y sin descargas), el problema es tu proveedor o la distancia:
     ningún programa lo puede arreglar, pero puedes pedirle a tu proveedor que revise la línea o cambiar de plan.

Nota honesta: ningún programa puede acortar la distancia física hasta el servidor. Esta app elimina
los retrasos que agrega tu PC y tu red local, que es donde normalmente están los picos y el lag.
"@
$tipsBox = New-Object System.Windows.Forms.TextBox
$tipsBox.Multiline = $true; $tipsBox.ReadOnly = $true; $tipsBox.BorderStyle = 'None'
$tipsBox.Location = New-Object System.Drawing.Point(16, 14); $tipsBox.Size = New-Object System.Drawing.Size(905, 385)
$tipsBox.BackColor = $Panel; $tipsBox.ForeColor = $Text; $tipsBox.Font = $Font
$tipsBox.Text = $tips -replace "(?<!\r)\n", "`r`n"
$tpTips.Controls.Add($tipsBox)

# ---------- Arranque ----------
$form.Add_Shown({
    Log 'R6 Ping Booster listo. Empieza por la pestaña 1 (Diagnóstico).'
    if ($script:Backup.Count -gt 0) { Log "Hay $($script:Backup.Count) cambios aplicados anteriormente (se pueden restaurar)." }
    Refresh-Profiles
})
$form.Add_FormClosing({ $timer.Stop() })
[void]$form.ShowDialog()
