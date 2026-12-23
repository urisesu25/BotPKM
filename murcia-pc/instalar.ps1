# Prepara una copia de Pokémon Murcia para jugar con amigos. No cambia tu juego ni tu partida: trabaja en una carpeta nueva.
param([string]$Juego, [string]$Destino, [switch]$SoloSkins, [switch]$Callado)
$ErrorActionPreference = 'Stop'
$aqui = Split-Path -Parent $MyInvocation.MyCommand.Path
$TITULO = 'Pokemon Murcia con amigos'
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
function Show-Aviso($t, $icono = 'Information') { if ($Callado) { Write-Output $t } else { [void][Windows.Forms.MessageBox]::Show($t, 'Pokémon Murcia con amigos', 'OK', $icono) } }

# El entrenador en combate: el perfil derecho de cada personaje, ampliado. Cinco cuadros de 160 x 160
function New-Skins($carpeta) {
  $dibujos = Join-Path $carpeta 'Graphics\Characters'
  $lista = [regex]::Matches([IO.File]::ReadAllText((Join-Path $aqui 'juntos\aspecto.rb')), '\["[^"]+", "([^"]+)"\]') | ForEach-Object { $_.Groups[1].Value }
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
  if ($SoloSkins) { New-Skins $Juego; return }
  if (-not $Juego) {
    $v = New-Object Windows.Forms.FolderBrowserDialog
    $v.Description = 'Elige la carpeta de tu Pokémon Murcia (donde está Game.exe)'
    if ($v.ShowDialog() -ne 'OK') { return }
    $Juego = $v.SelectedPath
  }
  $Juego = $Juego.TrimEnd('\')
  foreach ($f in 'Game.exe', 'Game.ini', 'Data\Scripts.rxdata', 'Graphics\Characters\A-Blanca.png') {
    if (-not (Test-Path -LiteralPath (Join-Path $Juego $f))) { throw "Esa carpeta no parece la de Pokémon Murcia: falta $f" }
  }
  if ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes((Join-Path $Juego 'Game.exe'))) -notmatch 'mkxp') { throw 'Tu Pokémon Murcia es de otra versión y no sirve para jugar juntos.' }
  $latin = [Text.Encoding]::GetEncoding(1252)
  $ini = [IO.File]::ReadAllText((Join-Path $Juego 'Game.ini'), $latin)
  $viejo = [regex]::Match($ini, '(?m)^Title=([^\r\n]*)').Groups[1].Value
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
  [IO.File]::WriteAllText((Join-Path $Destino 'mkxp.json'), "{`r`n    `"preloadScript`": [" + (($carga | ForEach-Object { "`"$_`"" }) -join ', ') + "]`r`n}`r`n")
  New-Skins $Destino
  # La partida: se copia una vez. La tuya de siempre se queda donde está
  $guardadas = Join-Path $env:USERPROFILE 'Saved Games'
  $mia = Join-Path $guardadas (([regex]::Replace($viejo, '[^\w ]', '_')) + '\Game.rxdata'); $suya = Join-Path $guardadas "$TITULO\Game.rxdata"; $extra = ''
  if ($viejo -ne $TITULO -and (Test-Path -LiteralPath $mia) -and -not (Test-Path -LiteralPath $suya)) {
    [void](New-Item -ItemType Directory -Force (Split-Path -Parent $suya)); Copy-Item -LiteralPath $mia $suya
    $extra = "`n`nSe ha copiado tu partida. La de siempre sigue igual en tu juego normal."
  }
  Show-Aviso "Listo. Abre Game.exe en:`n$Destino`n`nDentro del juego, abre el menú y elige «Jugar juntos».$extra"
  if (-not $Callado) { Start-Process explorer.exe "`"$Destino`"" }
} catch { Show-Aviso $_.Exception.Message 'Error'; exit 1 }
