# Prueba con un monitor simulado "difícil": ignora órdenes que llegan a menos de 50 ms de la anterior
# y, al cambiar el modo de imagen, reinicia su brillo y sus colores (como muchos monitores reales).
# Se corre en un proceso aparte para no chocar con el código real del monitor.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'R6PingBooster.ps1'), [ref]$null, [ref]$null)
$fails = 0
function Check([string]$name, [bool]$cond, $detail = '') {
    if ($cond) { Write-Host "  OK    $name" } else { $script:fails++; Write-Host "  FALLA $name  $detail" -ForegroundColor Red }
}
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic;
namespace R6PBM {
  public static class Mon {
    public static Dictionary<int, int> V = new Dictionary<int, int>();
    public static int Drops = 0; static DateTime last = DateTime.MinValue;
    // Como el monitor del usuario: en el modo de usuario 12 los colores no se pueden escribir,
    // el brillo los mueve solos, y volver a elegir la temperatura recarga los colores guardados (20).
    public static bool LikeUser = false;
    public static void Reset() {
      V.Clear(); V[0x10] = 50; V[0x12] = 60; V[0x87] = 40; V[0x16] = 90; V[0x18] = 95; V[0x1A] = 85; V[0xDC] = 0; V[0x14] = 11;
      Drops = 0; last = DateTime.MinValue; LikeUser = false;
    }
    public static void ResetLikeUser() {
      Reset(); LikeUser = true; V[0x10] = 55; V[0x12] = 50; V[0x16] = 20; V[0x18] = 20; V[0x1A] = 20; V[0xDC] = 0; V[0x14] = 12;
    }
    public static string[] List() { return new string[] { "0|Monitor PnP genérico" }; }
    public static int[] Get(int i, int c) { int v; if (!V.TryGetValue(c, out v)) return null; return new int[] { v, (c == 0xDC || c == 0x14) ? 255 : 100 }; }
    public static bool Set(int i, int c, int v) {
      DateTime now = DateTime.Now; bool tooFast = (now - last).TotalMilliseconds < 50; last = now;
      if (!V.ContainsKey(c)) return false;     // código que el monitor no tiene
      if (tooFast) { Drops++; return true; }   // el monitor dice que sí, pero no hace nada
      if (LikeUser && (c == 0x16 || c == 0x18 || c == 0x1A)) return true;   // no deja escribir colores
      V[c] = v;
      if (LikeUser && c == 0x10) { V[0x16] = 30; V[0x18] = 30; V[0x1A] = 30; }   // el brillo mueve los colores
      if (LikeUser && c == 0x14) { V[0x16] = 20; V[0x18] = 20; V[0x1A] = 20; }   // elegir la temperatura los recarga
      if (c == 0xDC) { V[0x10] = 80; V[0x16] = 100; V[0x18] = 100; V[0x1A] = 100; }   // el modo reinicia brillo y colores
      return true;
    }
    public static string Caps(int i) { return ""; }
    public static ushort[] GetRamp() { ushort[] a = new ushort[768]; for (int i = 0; i < 768; i++) a[i] = (ushort)((i % 256) * 257); return a; }
    public static bool SetRamp(ushort[] a) { return true; }
    public static bool SetGamma(double g) { return true; }
    public static bool SaveGamma() { return true; }
    public static bool RestoreGamma() { return true; }
    public static int[] Refresh() { return new int[] { 144, 144 }; }
    public static int SetRefresh(int hz, bool p) { return 0; }
  }
}
'@
foreach ($a in $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$MonProfileFns' }) { . ([scriptblock]::Create($a.Extent.Text)) }
. ([scriptblock]::Create($MonProfileFns))
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -in 'New-MonProfile', 'Get-MonSnapshot', 'Restore-MonSnapshot', 'Get-Monitors', 'Get-RefreshInfo', 'Set-MonOne', 'Compare-MonSnapshot', 'ConvertTo-MonProfileFromSnapshot' }, $false)) { . ([scriptblock]::Create($f.Extent.Text)) }
function Get-CimInstance { $null }
function State { ('brillo {0}, contraste {1}, rojo {2}, verde {3}, azul {4}, modo {5}, temp {6}' -f [R6PBM.Mon]::V[0x10], [R6PBM.Mon]::V[0x12], [R6PBM.Mon]::V[0x16], [R6PBM.Mon]::V[0x18], [R6PBM.Mon]::V[0x1A], [R6PBM.Mon]::V[0xDC], [R6PBM.Mon]::V[0x14]) }

Write-Host 'Monitor simulado (ignora órdenes muy seguidas y el modo reinicia el brillo):'
# 1) Probar un perfil con modo de imagen y regresarlo
[R6PBM.Mon]::Reset(); $orig = State
$p = New-MonProfile 'Prueba'
$p.UseMode = $true; $p.Mode = 5; $p.UseBrightness = $true; $p.Brightness = 100; $p.UseContrast = $true; $p.Contrast = 75; $p.UseRGB = $true; $p.Red = 70; $p.Green = 70; $p.Blue = 70
$prev = Invoke-MonProfile $p '*'
Check 'El perfil se aplica completo' ([R6PBM.Mon]::V[0xDC] -eq 5 -and [R6PBM.Mon]::V[0x10] -eq 100 -and [R6PBM.Mon]::V[0x12] -eq 75 -and [R6PBM.Mon]::V[0x16] -eq 70) (State)
Check 'Guarda el brillo de ANTES de cambiar el modo (50, no 80)' (@($prev | Where-Object { $_.Code -eq 0x10 })[0].Val -eq 50)
Undo-MonProfile $prev
Check 'Al quitar la prueba todo regresa' ((State) -eq $orig) "quedó: $(State) / original: $orig"
Check 'No reporta fallas' (@($script:MonUndoFailed).Count -eq 0)

# 2) Vista en vivo: foto, varios cambios rápidos y regresar
[R6PBM.Mon]::Reset(); $orig = State
$snap = Get-MonSnapshot '*'
foreach ($k in 'Brightness', 'Contrast', 'RGB', 'Mode') { [void](Set-MonOne $k $p '*' $snap) }
[void](Restore-MonSnapshot $snap $false)
Check 'Ver en vivo: al apagarlo todo regresa' ((State) -eq $orig) "quedó: $(State) / original: $orig"

# 3) "Regresar a como estaba" desde el archivo guardado (como lo hace el botón)
[R6PBM.Mon]::Reset(); $orig = State
$json = (Get-MonSnapshot '*') | ConvertTo-Json -Depth 5 -Compress
[void](Invoke-MonProfile $p '*')
Check 'El monitor quedó cambiado antes de regresar' ((State) -ne $orig)
$fromFile = $json | ConvertFrom-Json
[void](Restore-MonSnapshot $fromFile $true)
Check 'Regresar desde el archivo deja todo como estaba' ((State) -eq $orig) "quedó: $(State) / original: $orig"
$cmp = Compare-MonSnapshot $fromFile
Check 'La comprobación final no encuentra diferencias' ($cmp.Bad.Count -eq 0 -and $cmp.Ok.Count -eq 8) "bien: $($cmp.Ok.Count) mal: $($cmp.Bad -join ', ')"

# 4) Monitor como el del usuario (registro del 28 dic): colores no escribibles que el brillo mueve
[R6PBM.Mon]::ResetLikeUser(); $orig = State
$mine = New-MonProfile 'Mi perfil R6'; $mine.UseBrightness = $true; $mine.Brightness = 90; $mine.UseGamma = $true; $mine.Gamma = 1.15
$snap = Get-MonSnapshot '*'
foreach ($k in 'Brightness', 'Contrast', 'Sharpness', 'Gamma', 'RGB', 'Mode', 'Preset', 'Hz') { [void](Set-MonOne $k $mine '*' $snap) }
Check 'El brillo movió los colores (como en tu monitor)' ([R6PBM.Mon]::V[0x16] -eq 30)
[void](Restore-MonSnapshot $snap $false)
Check 'Plan B: al volver a elegir la temperatura, los colores regresan a 20' ((State) -eq $orig) "quedó: $(State) / original: $orig"
Check 'Ya no reporta fallas de colores' (@($script:MonUndoFailed).Count -eq 0) (@($script:MonUndoFailed | ForEach-Object { $_.Code }) -join ',')

# 5) "Como estaba" en el desplegable: la foto se convierte en perfil con los mismos valores
[R6PBM.Mon]::ResetLikeUser()
$cp = ConvertTo-MonProfileFromSnapshot (Get-MonSnapshot '*')
Check '"Como estaba" muestra brillo 55, contraste 50, colores 20, temperatura 12' ($cp.Brightness -eq 55 -and $cp.Contrast -eq 50 -and $cp.Red -eq 20 -and $cp.UseRGB -and $cp.Preset -eq 12 -and $cp.UsePreset) "$($cp.Brightness) $($cp.Contrast) $($cp.Red) $($cp.Preset)"
Check '"Como estaba" con gamma normal = 1.00' ([double]$cp.Gamma -eq 1.0) $cp.Gamma

# 6) Un monitor que de plano no acepta un valor: se reporta en vez de quedar callado
[R6PBM.Mon]::Reset()
$bad = @([pscustomobject]@{ Index = 0; Code = 0x99; Val = 3 })
Undo-MonProfile $bad
Check 'Reporta lo que el monitor no quiso regresar' (@($script:MonUndoFailed).Count -eq 1)

Write-Host "  (órdenes ignoradas por el monitor simulado en la última prueba: $([R6PBM.Mon]::Drops))"
if ($fails -gt 0) { Write-Host "Monitor simulado: $fails fallas"; exit 1 }
Write-Host 'Monitor simulado: todo regresa bien'
exit 0
