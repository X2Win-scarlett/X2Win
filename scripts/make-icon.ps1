# Packs X2Win's logo (launcher\logo\symbol-*.png, our own art) into one Windows icon file for the
# engines' builds. The usual layout: 32, 64 and 128 as 32-bit bitmaps, 256 as PNG.
# The .ico is made at build time, so the repository keeps only the PNGs.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot

# A 32-bit bottom-up DIB with an all-clear AND mask, as icons store them.
function ConvertTo-IconDib([string]$Png) {
    $bmp = New-Object System.Drawing.Bitmap $Png
    try {
        $n = $bmp.Width
        $ms = New-Object IO.MemoryStream
        $w = New-Object IO.BinaryWriter $ms
        $maskRow = [int]([math]::Ceiling($n / 32.0) * 4)
        $w.Write([uint32]40); $w.Write([int32]$n); $w.Write([int32]($n * 2))
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]0)
        $w.Write([uint32]($n * $n * 4 + $maskRow * $n))
        $w.Write([int32]0); $w.Write([int32]0); $w.Write([uint32]0); $w.Write([uint32]0)
        for ($y = $n - 1; $y -ge 0; $y--) {
            for ($x = 0; $x -lt $n; $x++) {
                $c = $bmp.GetPixel($x, $y)
                $w.Write([byte]$c.B); $w.Write([byte]$c.G); $w.Write([byte]$c.R); $w.Write([byte]$c.A)
            }
        }
        $w.Write((New-Object byte[] ($maskRow * $n)))
        $w.Flush()
        return ,$ms.ToArray()
    } finally { $bmp.Dispose() }
}

$sizes = 32, 64, 128, 256
$images = foreach ($n in $sizes) {
    $png = Join-Path $root "launcher\logo\symbol-$n.png"
    if ($n -eq 256) { ,[IO.File]::ReadAllBytes($png) } else { ConvertTo-IconDib $png }
}
$stream = New-Object IO.MemoryStream
$w = New-Object IO.BinaryWriter $stream
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $n = $sizes[$i]
    $w.Write([byte]($n % 256)); $w.Write([byte]($n % 256))   # 256 is written as 0
    $w.Write([byte]0); $w.Write([byte]0)                     # no palette, reserved
    $w.Write([uint16]1); $w.Write([uint16]32)                # planes, bits per pixel
    $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $w.Write($image) }
$w.Flush()
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Out) | Out-Null
[IO.File]::WriteAllBytes($Out, $stream.ToArray())
$w.Dispose()
