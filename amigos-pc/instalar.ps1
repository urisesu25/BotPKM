# Prepara una copia de Pokémon Murcia, Ópalo o Añil para jugar con amigos. No cambia tu juego ni tu partida: trabaja en una carpeta nueva.
param([string]$Juego, [string]$Destino, [switch]$SoloSkins, [switch]$Callado)
$ErrorActionPreference = 'Stop'
$aqui = Split-Path -Parent $MyInvocation.MyCommand.Path
# Por cada juego: su ficha, cómo se llama, un archivo que solo tiene él y dónde guarda la partida
$JUEGOS = @(
  @{ Ficha = 'juego_murcia.rb'; Nombre = 'Murcia'; Bonito = 'Pokémon Murcia'; Prueba = 'Graphics\Characters\A-Blanca.png'; Partidas = (Join-Path $env:USERPROFILE 'Saved Games'); Archivos = 'Game.rxdata' }
  @{ Ficha = 'juego_opalo.rb'; Nombre = 'Opalo'; Bonito = 'Pokémon Ópalo'; Prueba = 'Graphics\Characters\galaow.png'; Partidas = (Join-Path $env:USERPROFILE 'Saved Games'); Archivos = 'Game*.rxdata' }
  @{ Ficha = 'juego_anil.rb'; Nombre = 'Anil'; Bonito = 'Pokémon Añil'; Prueba = 'Data\PluginScripts.rxdata'; Partidas = $env:APPDATA; Archivos = '*.rxdata' }
) | Where-Object { Test-Path -LiteralPath (Join-Path $aqui "juntos\$($_.Ficha)") }
$NOMBRES = ($JUEGOS | ForEach-Object { $_.Bonito }) -join ', '
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
function Show-Aviso($t, $icono = 'Information') { if ($Callado) { Write-Output $t } else { [void][Windows.Forms.MessageBox]::Show($t, 'Jugar con amigos', 'OK', $icono) } }

# El entrenador en combate: el perfil derecho de cada personaje, ampliado. Cinco cuadros de 160 x 160
function New-Skins($carpeta) {
  $dibujos = Join-Path $carpeta 'Graphics\Characters'
  $lista = [regex]::Matches([IO.File]::ReadAllText((Join-Path $aqui "juntos\$($J.Ficha)")), '\["[^"]+", "([^"]+)"\]') | ForEach-Object { $_.Groups[1].Value }
  foreach ($d in $lista) {
    $origen = Join-Path $dibujos "$d.png"
    if (-not (Test-Path -LiteralPath $origen)) { continue }
    $b = New-Object Drawing.Bitmap $origen
    $w = [int][math]::Floor($b.Width / 4); $h = [int][math]::Floor($b.Height / 4); $alto = 0
    for ($y = 0; $y -lt $h; $y++) { $hay = $false; for ($x = 0; $x -lt $w; $x++) { if ($b.GetPixel($x, 2 * $h + $y).A -gt 0) { $hay = $true; break } }; if ($hay) { $alto = $y; break } }
    $ancho = [math]::Min($w, 53); $dentro = [math]::Min(46, $h - $alto)
    $r = New-Object Drawing.Bitmap 800, 160
    $g = [Drawing.Graphics]::FromImage($r); $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
    $i = 0
    foreach ($c in 0, 1, 2, 3, 0) {
      $a = New-Object Drawing.Rectangle ($i * 160 + [int](160 - $ancho * 3) / 2), (160 - $dentro * 3), ($ancho * 3), ($dentro * 3)
      $de = New-Object Drawing.Rectangle ($c * $w + [int][math]::Floor(($w - $ancho) / 2)), (2 * $h + $alto), $ancho, $dentro
      $g.DrawImage($b, $a, $de, [Drawing.GraphicsUnit]::Pixel); $i++
    }
    $g.Dispose(); $b.Dispose(); $r.Save((Join-Path $dibujos "trbackjuntos_$d.png"), [Drawing.Imaging.ImageFormat]::Png); $r.Dispose()
  }
}

try {
  if (-not $Juego) {
    $v = New-Object Windows.Forms.FolderBrowserDialog
    $v.Description = "Elige la carpeta de tu juego, donde está Game.exe ($NOMBRES)"
    if ($v.ShowDialog() -ne 'OK') { return }
    $Juego = $v.SelectedPath
  }
  $Juego = $Juego.TrimEnd('\')
  foreach ($f in 'Game.exe', 'Game.ini') {
    if (-not (Test-Path -LiteralPath (Join-Path $Juego $f))) { throw "Esa carpeta no es la del juego: falta $f" }
  }
  if ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes((Join-Path $Juego 'Game.exe'))) -notmatch 'mkxp') { throw 'Tu juego es de otra versión y no sirve para jugar juntos.' }
  $latin = [Text.Encoding]::GetEncoding(1252)
  $ini = [IO.File]::ReadAllText((Join-Path $Juego 'Game.ini'), $latin)
  $viejo = [regex]::Match($ini, '(?m)^Title=([^\r\n]*)').Groups[1].Value
  $J = $JUEGOS | Where-Object { $viejo -match "Pokemon $($_.Nombre)\b" -and (Test-Path -LiteralPath (Join-Path $Juego $_.Prueba)) } | Select-Object -First 1
  if (-not $J) { throw "Esa carpeta no es de ninguno de estos juegos: $NOMBRES." }
  $TITULO = "Pokemon $($J.Nombre) con amigos"
  if ($SoloSkins) { New-Skins $Juego; return }
  if ($viejo -eq $TITULO) { $Destino = $Juego }                                # ya es la copia: solo se pone al día
  elseif (-not $Destino) { $Destino = Join-Path (Split-Path -Parent $Juego) $TITULO }
  $nueva = -not (Test-Path -LiteralPath $Destino)
  if (-not $nueva -and $Destino -ne $Juego) {
    $otro = Join-Path $Destino 'Game.ini'
    if (-not (Test-Path -LiteralPath $otro) -or [IO.File]::ReadAllText($otro, $latin) -notmatch "(?m)^Title=$TITULO") { throw "La carpeta $Destino ya existe y no es la copia del juego. Cámbiale el nombre y repite." }
  }
  if ($nueva) {
    Write-Output 'Copiando el juego. Tarda un poco...'
    robocopy $Juego $Destino /E /A-:RH /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw 'No se ha podido copiar el juego. ¿Queda sitio en el disco?' }
    [IO.File]::WriteAllText((Join-Path $Destino 'Game.ini'), [regex]::Replace($ini, '(?m)^Title=[^\r\n]*', "Title=$TITULO"), $latin)
  }
  $mod = Join-Path $Destino 'juntos'
  [void](New-Item -ItemType Directory -Force $mod)
  Copy-Item (Join-Path $aqui 'juntos\*') $mod -Force
  # Si tu juego ya lleva los añadidos de Twitch, teclas o guardado seguro, siguen funcionando en la copia
  $carga = @('juntos/carga.rb') + @('Twitch/twitch.rb', 'Teclas/teclas.rb', 'Guardado/guardado.rb' | Where-Object { Test-Path -LiteralPath (Join-Path $Destino $_) })
  # mkxp.json: se cambia solo la línea de lo que se carga al empezar; lo demás se queda como lo trae el juego
  $f = Join-Path $Destino 'mkxp.json'; $linea = '"preloadScript": [' + (($carga | ForEach-Object { "`"$_`"" }) -join ', ') + ']'
  $t = if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { "{`r`n}`r`n" }
  $activo = [regex]::Replace($t, '(?m)^\s*//.*$', '')
  if ($activo -match '"preloadScript"') {
    $lista = [regex]'(?m)^([^/\r\n]*)"preloadScript"\s*:\s*\[[^\]]*\]'
    if (-not $lista.IsMatch($t)) { throw 'No sé cambiar el mkxp.json de este juego.' }
    $m = $lista.Match($t); $t = $t.Substring(0, $m.Index) + $m.Groups[1].Value + $linea + $t.Substring($m.Index + $m.Length)
  } else {
    $i = [regex]::Match($t, '(?m)^\s*\{').Index; $i = $t.IndexOf('{', $i); $coma = if ($activo -match '"\s*:') { ',' } else { '' }
    $t = $t.Substring(0, $i + 1) + "`r`n    $linea$coma" + $t.Substring($i + 1)
  }
  [IO.File]::WriteAllText($f, $t)
  New-Skins $Destino
  # La partida: se copia una vez. La tuya de siempre se queda donde está
  $mia = Join-Path $J.Partidas ([regex]::Replace($viejo, '[^\w ]', '_')); $suya = Join-Path $J.Partidas $TITULO; $extra = ''
  $partidas = @(if (Test-Path -LiteralPath $mia) { Get-ChildItem -LiteralPath $mia -File | Where-Object { $_.Name -like $J.Archivos } })
  $tiene = (Test-Path -LiteralPath $suya) -and @(Get-ChildItem -LiteralPath $suya -File | Where-Object { $_.Name -like $J.Archivos }).Count -gt 0
  if ($viejo -ne $TITULO -and $partidas -and -not $tiene) {
    [void](New-Item -ItemType Directory -Force $suya); $partidas | Copy-Item -Destination $suya
    $extra = "`n`nSe han copiado tus partidas. Las de siempre siguen igual en tu juego normal."
  }
  Show-Aviso "Listo. Abre Game.exe en:`n$Destino`n`nDentro del juego, abre el menú y elige «$(if ($J.Nombre -eq 'Anil') { 'Amigos' } else { 'Jugar juntos' })».$extra"
  if (-not $Callado) { Start-Process explorer.exe "`"$Destino`"" }
} catch { Show-Aviso $_.Exception.Message 'Error'; exit 1 }
