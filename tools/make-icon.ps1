$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# Draws Calculator.ico: a rounded accent tile with a display and four keys.
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$icoPath = Join-Path $root 'Calculator.ico'

function New-RoundedPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function New-IconBitmap([int]$Size) {
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)

    $s = [float]$Size
    $m = $s * 0.04
    $w = $s - 2 * $m

    $tile = New-RoundedPath $m $m $w $w ($w * 0.22)
    $tileBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0x62, 0xCD, 0xF9))
    $g.FillPath($tileBrush, $tile)
    $tile.Dispose()
    $tileBrush.Dispose()

    $ink = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0x06, 0x22, 0x2E))

    $display = New-RoundedPath ($m + $w * 0.16) ($m + $w * 0.16) ($w * 0.68) ($w * 0.20) ($w * 0.06)
    $g.FillPath($ink, $display)
    $display.Dispose()

    $key = $w * 0.28
    $gapX = $w * 0.12
    $row1 = $m + $w * 0.44
    $row2 = $m + $w * 0.68
    $col1 = $m + $w * 0.16
    $col2 = $col1 + $key + $gapX
    foreach ($ky in @($row1, $row2)) {
        foreach ($kx in @($col1, $col2)) {
            $shape = New-RoundedPath $kx $ky $key ($w * 0.16) ($w * 0.05)
            $g.FillPath($ink, $shape)
            $shape.Dispose()
        }
    }

    $ink.Dispose()
    $g.Dispose()
    return $bmp
}

function Get-IconDib([System.Drawing.Bitmap]$Bitmap) {
    $size = $Bitmap.Width
    $rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
    $data = $Bitmap.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $data.Stride
    $pixels = New-Object byte[] ($stride * $size)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $pixels, 0, $pixels.Length)
    $Bitmap.UnlockBits($data)

    $maskStride = [int]([Math]::Floor(($size + 31) / 32) * 4)
    $mask = New-Object byte[] ($maskStride * $size)
    $stream = New-Object System.IO.MemoryStream
    $writer = New-Object System.IO.BinaryWriter($stream)

    # BITMAPINFOHEADER: height is doubled because the DIB also carries the AND mask.
    $writer.Write([int]40)
    $writer.Write([int]$size)
    $writer.Write([int]($size * 2))
    $writer.Write([int16]1)
    $writer.Write([int16]32)
    $writer.Write([int]0)
    $writer.Write([int]($size * $size * 4))
    $writer.Write([int]0)
    $writer.Write([int]0)
    $writer.Write([int]0)
    $writer.Write([int]0)

    for ($y = $size - 1; $y -ge 0; $y--) {
        $writer.Write($pixels, $y * $stride, $size * 4)
    }

    $writer.Write($mask, 0, $mask.Length)
    $writer.Flush()
    $bytes = $stream.ToArray()
    $writer.Dispose()
    $stream.Dispose()
    return $bytes
}

function Get-IconPng([System.Drawing.Bitmap]$Bitmap) {
    $stream = New-Object System.IO.MemoryStream
    $Bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
    $bytes = $stream.ToArray()
    $stream.Dispose()
    return $bytes
}

$sizes = @(16, 20, 24, 32, 40, 48, 64, 128, 256)
$images = @()
foreach ($size in $sizes) {
    $bitmap = New-IconBitmap -Size $size
    if ($size -ge 64) {
        $bytes = Get-IconPng -Bitmap $bitmap
    }
    else {
        $bytes = Get-IconDib -Bitmap $bitmap
    }
    $images += , @($size, $bytes)
    $bitmap.Dispose()
}

$file = [System.IO.File]::Create($icoPath)
$writer = New-Object System.IO.BinaryWriter($file)
$writer.Write([uint16]0)
$writer.Write([uint16]1)
$writer.Write([uint16]$sizes.Count)

$offset = 6 + (16 * $sizes.Count)
foreach ($entry in $images) {
    $size = [int]$entry[0]
    $bytes = [byte[]]$entry[1]
    $dimension = if ($size -ge 256) { 0 } else { $size }
    $writer.Write([byte]$dimension)
    $writer.Write([byte]$dimension)
    $writer.Write([byte]0)
    $writer.Write([byte]0)
    $writer.Write([uint16]1)
    $writer.Write([uint16]32)
    $writer.Write([uint32]$bytes.Length)
    $writer.Write([uint32]$offset)
    $offset += $bytes.Length
}
foreach ($entry in $images) {
    $writer.Write([byte[]]$entry[1])
}
$writer.Flush()
$writer.Dispose()
$file.Dispose()

Write-Host "Created $icoPath ($((Get-Item $icoPath).Length) bytes)"
