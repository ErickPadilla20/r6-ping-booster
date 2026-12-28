# Pruebas de la lógica de R6 Ping Booster (sin interfaz). Uso: powershell -File tests\run-tests.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$app = Join-Path $root 'R6PingBooster.ps1'
$script:Fails = 0; $script:Passes = 0
function Check([string]$name, [bool]$cond, $detail = '') {
    if ($cond) { $script:Passes++; Write-Host "  OK    $name" }
    else { $script:Fails++; Write-Host "  FALLA $name  $detail" -ForegroundColor Red }
}

Write-Host "PowerShell $($PSVersionTable.PSVersion)"
# 1. Sintaxis
$tok = $null; $err = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($app, [ref]$tok, [ref]$err)
Check 'El script no tiene errores de sintaxis' ($err.Count -eq 0) (($err | ForEach-Object { "L$($_.Extent.StartLineNumber): $($_.Message)" }) -join '; ')

# 2. Cargar funciones y datos (sin la ventana)
$funcs = 'Convert-Sens','Set-IniKeys','Get-ProChanges','Format-Inv','Get-IniMap','Complete-Learn','Get-LearnedValue','Get-ProText',
         'Get-DataCenterOptions','Get-DataCenter','Set-DataCenter','Get-AwsRegion','Get-DataCenterLabel','Get-BloatGrade','Test-NewerVersion','Get-EqText','Get-SpatialText','Get-R6AudioText','Get-GainText','Get-BalanceText','ConvertFrom-MonCaps','New-MonProfile','Get-DefaultMonProfiles','Complete-MonProfile','Get-MonitorCfg','Save-MonitorCfg'
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $funcs -contains $args[0].Name }, $false)) {
    . ([scriptblock]::Create($f.Extent.Text))
}
$vars = '^\$(Pros|QualityMap|FilterMap|AAMap|GfxNames|AdsKeys|LearnItems|RegionNames|FallbackDataCenters|VolCs|MonCs|UiCs|MonProfileFns|WatcherBody|EqPresets|AspectRatios|AppVersion)$'
foreach ($a in $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -match $vars }) {
    . ([scriptblock]::Create($a.Extent.Text))
}
function Log($m) {}; function Save-Learned {}
function Get-BestNative { [pscustomobject]@{ W = 1920; H = 1080; Hz = 240 } }
function Get-StretchMode($a) { $null }
function Get-SuggestedStretch($a) { '1620x1080' }
$script:Learned = @{}

# 3. Formato de números con Windows en español (coma decimal)
$old = [Threading.Thread]::CurrentThread.CurrentCulture
[Threading.Thread]::CurrentThread.CurrentCulture = 'es-MX'
Check 'Multiplicador se escribe con punto aunque Windows use coma' ((Format-Inv '{0:F6}' 0.002) -eq '0.002000') (Format-Inv '{0:F6}' 0.002)
[Threading.Thread]::CurrentThread.CurrentCulture = $old

# 4. Conversión de sensibilidad
$c = Convert-Sens 60 0.001 1600 800
Check 'Spoit a 800 DPI = 60 con 0.002' ($c.Sens -eq 60 -and $c.Mult -eq 0.002) "$($c.Sens) $($c.Mult)"
$c = Convert-Sens 12 0.02 400 800
Check 'Shaiiko a 800 DPI = 6 con 0.02' ($c.Sens -eq 6 -and $c.Mult -eq 0.02) "$($c.Sens) $($c.Mult)"
$c = Convert-Sens 38 0.002 800 800
Check 'Mismo DPI no cambia nada' ($c.Sens -eq 38 -and $c.Mult -eq 0.002)
foreach ($p in $Pros) { foreach ($d in 400, 800, 1600, 3200) {
    $c = Convert-Sens $p.Sens $p.Mult $p.DPI $d
    Check "$($p.Name) a $d DPI se siente igual (<2%)" ($c.Err -lt 0.02 -and $c.Sens -ge 1 -and $c.Sens -le 100) "$($c.Sens) $($c.Mult) err $($c.Err)"
} }

# 5. GameSettings.ini de ejemplo
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("r6pb-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$ini = Join-Path $tmp 'GameSettings.ini'
$sample = "[DISPLAY]`r`nNVReflex=0`r`nBrightness=0.500000`r`n[DISPLAY_SETTINGS]`r`nResolutionWidth=1620`r`nResolutionHeight=1080`r`nRefreshRate=60.000000`r`nWindowMode=2`r`nAspectRatio=0`r`nVSync=1`r`nUseLetterbox=0`r`nDefaultFOV=75.000000`r`n[QUALITY]`r`nOverallQualityLevelName=High`r`n[CUSTOM_QUALITY]`r`nAntiAliasing=1`r`nGeometry=4`r`nLighting=2`r`nShadow=3`r`nTexture=3`r`nVFX=3`r`nTextureFiltering=4`r`nReflection=2`r`nAO=1`r`nLensEffects=1`r`nDOF=1`r`n[INPUT]`r`nMouseYawSensitivity=10`r`nMousePitchSensitivity=10`r`nMouseSensitivityMultiplierUnit=0.020000`r`nADSMouseUseSpecific=0`r`nADSMouseSensitivity1x=50`r`nADSMouseSensitivity2xHalf=50`r`nADSMouseSensitivity3x=50`r`nADSMouseSensitivity4x=50`r`nADSMouseSensitivity5x=50`r`nADSMouseSensitivity12x=50`r`n[ONLINE]`r`n;DataCenterHint =>`r`n; default (ping based)`r`n; GameLift-US-East-1`r`n; GameLift-US-West-2`r`n; playfab/southcentralus`r`nDataCenterHint=default`r`n"
[IO.File]::WriteAllText($ini, $sample, (New-Object System.Text.UTF8Encoding($false)))

$opts = @(Get-DataCenterOptions $ini)
Check 'Lee las 4 regiones + default del archivo' ($opts.Count -eq 4 -and $opts -contains 'GameLift-US-East-1' -and $opts -contains 'playfab/southcentralus') ($opts -join ',')
Check 'Nombre amigable GameLift' ((Get-DataCenterLabel 'GameLift-US-East-1') -match 'Virginia')
Check 'Región AWS desde el valor' ((Get-AwsRegion 'GameLift-US-West-2') -eq 'us-west-2')
[void](Set-DataCenter $ini 'GameLift-US-East-1')
Check 'Guarda DataCenterHint' ((Get-DataCenter $ini) -eq 'GameLift-US-East-1')
Check 'Crea copia de seguridad del .ini' (Test-Path "$ini.respaldo")

# Aprender aspecto 3:2 y brillo
$b = Get-IniMap $ini
$t = [IO.File]::ReadAllText($ini) -replace 'AspectRatio=0', 'AspectRatio=4' -replace 'Brightness=0.500000', 'Brightness=0.600000'
$b2 = $b.Clone()
[IO.File]::WriteAllText($ini, ([IO.File]::ReadAllText($ini) -replace 'AspectRatio=0', 'AspectRatio=4'))
$r = Complete-Learn ($LearnItems | Where-Object { $_.Id -eq 'aspect|3:2' }) $b (Get-IniMap $ini) 0
Check 'Aprende relación de aspecto 3:2' ($r.Ok -and $script:Learned['aspect|3:2'].Changes[0].Value -eq '4') $r.Msg
$b = Get-IniMap $ini
[IO.File]::WriteAllText($ini, ([IO.File]::ReadAllText($ini) -replace 'Brightness=0.500000', 'Brightness=0.600000'))
$r = Complete-Learn ($LearnItems | Where-Object { $_.Id -eq 'brightness' }) $b (Get-IniMap $ini) 60
Check 'Aprende brillo con su escala' ($r.Ok -and [math]::Abs([double]$script:Learned['brightness'].Factor - 0.01) -lt 1e-9) $r.Msg
$r = Complete-Learn ($LearnItems[0]) (Get-IniMap $ini) (Get-IniMap $ini) 0
Check 'Avisa cuando no cambió nada' (-not $r.Ok)
[IO.File]::WriteAllText($ini, ([IO.File]::ReadAllText($ini) -replace 'AspectRatio=4', 'AspectRatio=0'))

# Aplicar Spoit a 800 DPI
$ch = Get-ProChanges $Pros[0] 800 $true $true $true $true $true $true
$res = Set-IniKeys $ini $ch
$m = Get-IniMap $ini
Check 'Aplica todos los ajustes de Spoit' ($res.Skipped.Count -eq 0) (($res.Skipped | ForEach-Object Key) -join ',')
Check 'Sensibilidad 60 / multiplicador 0.002' ($m['INPUT|MouseYawSensitivity'] -eq '60' -and $m['INPUT|MouseSensitivityMultiplierUnit'] -eq '0.002000')
Check 'ADS 1x = 35 y 12x = 90' ($m['INPUT|ADSMouseSensitivity1x'] -eq '35' -and $m['INPUT|ADSMouseSensitivity12x'] -eq '90')
Check 'FOV 89' ($m['DISPLAY_SETTINGS|DefaultFOV'] -eq '89.000000')
Check 'Resolución nativa 1920x1080 a 240 Hz (no 1620)' ($m['DISPLAY_SETTINGS|ResolutionWidth'] -eq '1920' -and $m['DISPLAY_SETTINGS|RefreshRate'] -eq '240.000000')
Check 'Relación 3:2 aprendida aplicada' ($m['DISPLAY_SETTINGS|AspectRatio'] -eq '4')
Check 'Brillo 60 aprendido = 0.600000' ($m['DISPLAY|Brightness'] -eq '0.600000')
Check 'Gráficos: texturas bajas, sombras medias' ($m['CUSTOM_QUALITY|Texture'] -eq '0' -and $m['CUSTOM_QUALITY|Shadow'] -eq '1' -and $m['QUALITY|OverallQualityLevelName'] -eq 'Custom')
Check 'Pantalla completa, sin VSync, Reflex' ($m['DISPLAY_SETTINGS|WindowMode'] -eq '0' -and $m['DISPLAY_SETTINGS|VSync'] -eq '0' -and $m['DISPLAY|NVReflex'] -eq '1')
Check 'Comentarios de regiones intactos' ([IO.File]::ReadAllText($ini) -match '; GameLift-US-West-2')
Check 'Saltos de línea CRLF conservados' ([IO.File]::ReadAllText($ini) -match "`r`n" -and -not ([IO.File]::ReadAllText($ini) -match "[^`r]`n"))
foreach ($p in $Pros) { Check "Texto de $($p.Name) se genera" ((Get-ProText $p 800 $true).Length -gt 200) }

# 6. Perfiles del monitor
. ([scriptblock]::Create($MonProfileFns))
$c1 = ConvertFrom-MonCaps '(prot(monitor)type(LCD)model(XL2546K)cmds(01 02 03 07 0C)vcp(02 04 05 08 10 12 14(05 06 08 0B) 16 18 1A 60(0F 11 12) 87 DC(00 03 05 0B))mccs_ver(2.2))'
Check 'Capacidades con espacios: modelo' ($c1.Model -eq 'XL2546K')
Check 'Capacidades con espacios: brillo, nitidez y colores' ($c1.Codes.ContainsKey(0x10) -and $c1.Codes.ContainsKey(0x87) -and $c1.Codes.ContainsKey(0x16))
Check 'Capacidades con espacios: modos de imagen' ((@($c1.Codes[0xDC]) -join ',') -eq '0,3,5,11') (@($c1.Codes[0xDC]) -join ',')
Check 'Capacidades con espacios: temperaturas' ((@($c1.Codes[0x14]) -join ',') -eq '5,6,8,11')
$c2 = ConvertFrom-MonCaps '(prot(monitor)type(LED)model(25UM65)cmds(01 02 03 0C E3 F3)vcp(0203(10 00)0405080B0C101214(05 07 08 0B) 16181A5260(03 04)6C6E7087ACAEB6C0C6C8C9D6(01 04)DFE4E5E6E7E8E9EAEBED(00 10 20 40)EE(00 01)FE(01 02 03)FF)mswhql(1)mccs_ver(2.1))'
Check 'Capacidades compactas (LG): modelo' ($c2.Model -eq '25UM65')
Check 'Capacidades compactas: brillo/contraste/nitidez/RGB' ($c2.Codes.ContainsKey(0x10) -and $c2.Codes.ContainsKey(0x12) -and $c2.Codes.ContainsKey(0x87) -and $c2.Codes.ContainsKey(0x1A))
Check 'Capacidades compactas: temperaturas 05 07 08 0B' ((@($c2.Codes[0x14]) -join ',') -eq '5,7,8,11') (@($c2.Codes[0x14]) -join ',')
Check 'Capacidades compactas: sin modo de imagen' (-not $c2.Codes.ContainsKey(0xDC))
Check 'Capacidades vacías no truenan' ((ConvertFrom-MonCaps '').Codes.Count -eq 0)
$defs = @(Get-DefaultMonProfiles)
Check 'Trae 4 perfiles de inicio' ($defs.Count -eq 4 -and $defs[0].Name -eq 'Competitivo R6' -and $defs[0].UseGamma)
$MonitorFile = Join-Path ([IO.Path]::GetTempPath()) ("mon-" + [guid]::NewGuid() + '.json')
'{"Enabled":true,"UseBrightness":true,"Brightness":77,"UseGamma":true,"Gamma":1.3,"ForceMaxHz":true}' | Set-Content $MonitorFile
$mc = Get-MonitorCfg
Check 'Migra el perfil de la versión 1.8.0' ($mc.Version -eq 2 -and $mc.GameProfile -eq 'Mi perfil R6' -and @($mc.Profiles)[0].Brightness -eq 77 -and @($mc.Profiles).Count -eq 5)
Check 'Perfil migrado conserva campos nuevos' ($null -ne @($mc.Profiles)[0].UseRGB -and @($mc.Profiles)[0].Red -eq 100)
$mc.AfterGame = 'Escritorio'; Save-MonitorCfg $mc
$mc2 = Get-MonitorCfg
Check 'Guarda y lee varios perfiles' (@($mc2.Profiles).Count -eq 5 -and $mc2.AfterGame -eq 'Escritorio')
Check 'Busca perfil por nombre' ((Find-MonProfile $mc2 'Noche (cuarto oscuro)').Brightness -eq 55)
Remove-Item $MonitorFile -Force

# 7. Bufferbloat y versiones
Check 'Calificación bufferbloat' ((Get-BloatGrade 3) -eq 'A+' -and (Get-BloatGrade 45) -eq 'B' -and (Get-BloatGrade 500) -eq 'F')
Check 'Detecta versión nueva' ((Test-NewerVersion '1.7.0' '1.6.0') -and -not (Test-NewerVersion '1.6.0' '1.6.0') -and -not (Test-NewerVersion 'basura' '1.6.0'))
$vt = Join-Path $root 'version.txt'
Check 'version.txt coincide con la app' ((Test-Path $vt) -and ((Get-Content $vt -Raw).Trim() -eq $AppVersion)) "app $AppVersion"

# 8. Código de Windows (compila y responde en Windows real)
$wt = "# R6PingBooster vigilante v$AppVersion`r`n`$VolCs = @'`r`n" + $VolCs + "`r`n'@`r`n`$MonCs = @'`r`n" + $MonCs + "`r`n'@`r`n`$MonProfileFns = @'`r`n" + $MonProfileFns + "`r`n'@`r`n" + $WatcherBody
$e2 = $null; [void][System.Management.Automation.Language.Parser]::ParseInput($wt, [ref]$null, [ref]$e2)
Check 'El vigilante del modo juego no tiene errores' ($e2.Count -eq 0)
if (-not ($IsLinux -or $IsMacOS)) {
    try { Add-Type -TypeDefinition $UiCs -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop; Check 'Controles visuales (botones, casillas, deslizadores) compilan' $true } catch { Check 'Controles visuales (botones, casillas, deslizadores) compilan' $false $_.Exception.Message }
}
try { Add-Type -TypeDefinition $VolCs -ErrorAction Stop; Check 'Código de audio de Windows compila' $true } catch { Check 'Código de audio de Windows compila' $false $_.Exception.Message }
try {
    Add-Type -TypeDefinition $MonCs -ErrorAction Stop; Check 'Código del monitor (DDC/CI, gamma, Hz) compila' $true
    if (-not ($IsLinux -or $IsMacOS)) {
        $ml = [R6PBM.Mon]::List(); Write-Host "  info  monitores físicos: $($ml.Count)"
        $rr = [R6PBM.Mon]::Refresh(); Write-Host "  info  frecuencia: $(if ($rr) { "$($rr[0]) Hz (máx $($rr[1]))" } else { 'sin pantalla' })"
        Check 'Leer el monitor no truena aunque no haya DDC/CI' $true
    }
} catch { Check 'Código del monitor (DDC/CI, gamma, Hz) compila' $false $_.Exception.Message }
foreach ($k in $EqPresets.Keys) {
    $eq = Get-EqText $k
    Check "Ecualizador '$k' es válido para Equalizer APO" (($eq -match 'Preamp: -\d') -and ($eq -match 'Filter: ON PK') -and -not ($eq -match '[^\x00-\x7F]')) $eq
}
Check 'Ecualizador desconocido usa el recomendado' ((Get-EqText 'no existe') -match 'recomendado')
foreach ($m in 'Audifonos', 'Bocinas') {
    foreach ($v in @(@(0, 1), @(25, 3), @(100, 10))) {
        $sp = Get-SpatialText $m $v[0] $v[1]
        $ok = ($sp -match 'Copy: ') -and ($sp -match 'Delay: \d') -and ($sp -match 'Preamp: -\d') -and -not ($sp -match '\d,\d') -and -not ($sp -match '[^\x00-\x7F]') -and -not ($sp -match 'NaN|Infinity')
        Check "Spatial Audio $m (inmersión $($v[0]), distancia $($v[1])) es válido para Equalizer APO" $ok $sp
    }
}
$sa = Get-R6AudioText ([pscustomobject]@{ UseEQ = $true; EqPreset = 'Suave'; UseSpatial = $true; SpatialMode = 'Audifonos'; SpatialImm = 30; SpatialDist = 3 })
Check 'Ecualizador + Spatial Audio van juntos' (($sa -match 'Suave') -and ($sa -match 'Spatial Audio'))
$sn = Get-R6AudioText ([pscustomobject]@{ UseEQ = $false; EqPreset = 'Suave'; UseSpatial = $false; SpatialMode = 'Audifonos'; SpatialImm = 30; SpatialDist = 3 })
Check 'Sin ecualizador ni Spatial Audio no se aplica nada' (-not ($sn -match 'Filter|Copy'))
$pre0 = [double]([regex]::Match((Get-SpatialText 'Audifonos' 100 10), 'Preamp: (-[\d.]+)').Groups[1].Value)
Check 'Spatial Audio baja el volumen lo justo para no saturar' ($pre0 -lt -2 -and $pre0 -gt -9) "$pre0 dB"
Check 'Potencia +3 dB se escribe como Preamp positivo' ((Get-GainText 3) -match 'Preamp: 3\.0 dB')
Check 'Potencia 0 no agrega nada' ((Get-GainText 0) -eq '')
Check 'Potencia se limita a +12 dB' ((Get-GainText 40) -match 'Preamp: 12\.0 dB')
Check 'Balance a la izquierda baja el canal derecho' ((Get-BalanceText -2) -match 'Channel: R\s+Preamp: -2\.0 dB')
Check 'Balance a la derecha baja el canal izquierdo' ((Get-BalanceText 1.5) -match 'Channel: L\s+Preamp: -1\.5 dB')
$full = Get-R6AudioText ([pscustomobject]@{ UseEQ = $true; EqPreset = 'Suave'; UseSpatial = $true; SpatialMode = 'Audifonos'; SpatialImm = 30; SpatialDist = 3; Gain = 4.5; Balance = -1 })
Check 'La potencia va antes de todo y el balance al final' (($full.IndexOf('Preamp: 4.5 dB') -ge 0) -and ($full.IndexOf('Preamp: 4.5 dB') -lt $full.IndexOf('Suave')) -and ($full.IndexOf('balance') -gt $full.IndexOf('Spatial Audio')) -and -not ($full -match '[^\x00-\x7F]'))
$old = Get-R6AudioText ([pscustomobject]@{ UseEQ = $true; EqPreset = 'Suave'; UseSpatial = $false })
Check 'Configuración vieja (sin potencia ni balance) sigue funcionando' (($old -match 'Suave') -and -not ($old -match 'potencia|balance'))
Check 'Audífonos compensa los graves del crossfeed' ((Get-SpatialText 'Audifonos' 50 3) -match 'Filter: ON LS Fc 700 Hz Gain -\d')
if (-not ($IsLinux -or $IsMacOS)) {
    try { $outs = [R6PBA.Vol]::Devices(); Write-Host "  info  salidas de audio en esta PC: $($outs.Count)" } catch { Write-Host "  info  esta PC no tiene salidas de audio activas ($($_.Exception.Message.Split([char]10)[0]))" }
    try { $ss = [R6PBA.Vol]::Sessions(); Write-Host "  info  apps con sonido: $($ss.Count)" } catch { Write-Host '  info  sin sesiones de audio' }
}
$disp = $ast.EndBlock.Statements | Where-Object { $_.Extent.Text -match "^if \(-not \('R6PB.Disp'" } | Select-Object -First 1
try { . ([scriptblock]::Create($disp.Extent.Text)); $modes = [R6PB.Disp]::Modes(); Check "Lee resoluciones del monitor ($($modes.Count) modos)" ([bool]('R6PB.Disp' -as [type])) } catch { Check 'Lee resoluciones del monitor' $false $_.Exception.Message }
if ($IsLinux -or $IsMacOS) { Write-Host '  (omitido: Equalizer APO / tareas programadas solo existen en Windows)' }
else {
    Check 'Existe Get-ScheduledTask (modo juego automático)' ([bool](Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue))
    Check 'Existe Get-PnpDevice (detectar mouse/audífonos)' ([bool](Get-Command Get-PnpDevice -ErrorAction SilentlyContinue))
}
Remove-Item $tmp -Recurse -Force

Write-Host ""
Write-Host "Resultado: $script:Passes correctas, $script:Fails fallidas"
if ($script:Fails -gt 0) { exit 1 }
