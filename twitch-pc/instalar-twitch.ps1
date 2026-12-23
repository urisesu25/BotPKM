# Añade los canjes de Twitch a un juego de Pokémon Essentials de ordenador que use mkxp. No cambia la partida.
param([string]$Juego, [switch]$Callado)
$ErrorActionPreference = 'Stop'
$aqui = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Type -AssemblyName System.Windows.Forms
function Show-Aviso($t, $icono = 'Information') { if ($Callado) { Write-Output $t } else { [void][Windows.Forms.MessageBox]::Show($t, 'Twitch para tu juego', 'OK', $icono) } }
function Test-Mkxp($f) { [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($f)) -match 'mkxp' }

try {
  if (-not $Juego) {
    $v = New-Object Windows.Forms.FolderBrowserDialog
    $v.Description = 'Elige la carpeta de tu juego (donde está el .exe con el que lo abres)'
    if ($v.ShowDialog() -ne 'OK') { return }
    $Juego = $v.SelectedPath
  }
  $Juego = $Juego.TrimEnd('\')
  $exes = @(Get-ChildItem -LiteralPath $Juego -Filter *.exe | Sort-Object { $_.Name -ne 'Game.exe' })
  if (-not $exes) { throw 'En esa carpeta no hay ningún .exe.' }
  $exe = $exes | Where-Object { Test-Mkxp $_.FullName } | Select-Object -First 1
  if (-not $exe) { throw 'Este juego no sirve: solo funciona con juegos de Pokémon Essentials que usan mkxp.' }

  # mkxp.json: se añade twitch.rb a lo que ya hubiera, y se guarda antes una copia
  $f = Join-Path $Juego 'mkxp.json'; $linea = '"Twitch/twitch.rb"'
  $t = if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { "{`r`n}`r`n" }
  $activo = [regex]::Replace($t, '(?m)^\s*//.*$', '')
  if (-not $activo.Contains($linea)) {
    $lista = [regex]'(?m)^([^/\r\n]*"preloadScript"\s*:\s*\[)([^\]]*)\]'
    $m = $lista.Match($t)
    if ($m.Success) {
      $ya = $m.Groups[2].Value.TrimEnd(); $coma = if ($ya.Trim()) { ', ' } else { '' }
      $n = $t.Substring(0, $m.Index) + $m.Groups[1].Value + $ya.TrimEnd(',') + $coma + $linea + ']' + $t.Substring($m.Index + $m.Length)
    } elseif ($activo -match '"preloadScript"') { throw 'No sé cambiar el mkxp.json de este juego. No se ha tocado nada.' }
    else {
      $i = $t.IndexOf('{'); $coma = if ($activo -match '"\s*:') { ',' } else { '' }
      $n = $t.Substring(0, $i + 1) + "`r`n    `"preloadScript`": [$linea]$coma" + $t.Substring($i + 1)
    }
    if (Test-Path -LiteralPath $f) { Copy-Item -LiteralPath $f "$f.antes-twitch-$(Get-Date -Format yyyyMMdd-HHmmss)" }
    if (Test-Path -LiteralPath $f) { (Get-Item -LiteralPath $f -Force).IsReadOnly = $false }
    [IO.File]::WriteAllText($f, $n)
  }
  $dest = Join-Path $Juego 'Twitch'
  [void](New-Item -ItemType Directory -Force $dest)
  Copy-Item (Join-Path $aqui 'Twitch\*') $dest -Force
  $bat = "@echo off`r`nrem Abre los canjes de Twitch (deja esa ventana abierta) y el juego.`r`ncd /d `"%~dp0`"`r`nstart `"Twitch - Pokemon`" cmd /c `"`"%~dp0Twitch\Iniciar Twitch.bat`"`"`r`ntimeout /t 2 /nobreak >nul`r`nstart `"`" /d `"%~dp0`" `"%~dp0$($exe.Name)`"`r`n"
  [IO.File]::WriteAllText((Join-Path $Juego 'Jugar con Twitch.bat'), $bat, [Text.Encoding]::Default)
  $falta = if (Get-Command node -ErrorAction SilentlyContinue) { '' } else { "`n`nTe falta Node.js: instálalo desde nodejs.org antes de jugar." }
  Show-Aviso "Listo. Desde ahora abre el juego con «Jugar con Twitch.bat», que está en:`n$Juego$falta"
} catch { Show-Aviso $_.Exception.Message 'Error'; exit 1 }
