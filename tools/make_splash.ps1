param($out, $w = 690, $h = 1206)
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap $w, $h
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.InterpolationMode = 'HighQualityBicubic'
# background: night gradient
$rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, ([System.Drawing.Color]::FromArgb(255, 18, 12, 30)), ([System.Drawing.Color]::FromArgb(255, 44, 14, 52)), 90
$g.FillRectangle($bg, $rect)
# road lines in perspective, fading
for ($i = 0; $i -lt 9; $i++) {
  $a = [int](18 + $i * 6)
  $p = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb($a, 255, 79, 163)), 2
  $y = 760 + $i * $i * 7
  $g.DrawLine($p, 0, $y, $w, $y)
}
for ($i = -6; $i -le 6; $i++) {
  $p = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(40, 70, 200, 165)), 2
  $g.DrawLine($p, $w / 2 + $i * 18, 760, $w / 2 + $i * 160, $h)
}
# neon arcs, upper right (like the game's app covers)
foreach ($k in 0..2) {
  $c = if ($k % 2 -eq 0) { [System.Drawing.Color]::FromArgb(70, 255, 79, 163) } else { [System.Drawing.Color]::FromArgb(55, 70, 200, 165) }
  $p = New-Object System.Drawing.Pen $c, (34 - $k * 8)
  $r = 520 - $k * 110
  $g.DrawArc($p, $w - $r * 0.55, 120 - $r / 2 + 160, $r, $r, 90, 180)
}
# trailer silhouette (teal outline)
$teal = [System.Drawing.Color]::FromArgb(255, 70, 220, 180)
$pen = New-Object System.Drawing.Pen $teal, 7
$pen.LineJoin = 'Round'
$gp = New-Object System.Drawing.Drawing2D.GraphicsPath
$bx = 175; $by = 300; $bw = 340; $bh = 150; $rr = 26
$gp.AddArc($bx, $by, $rr * 2, $rr * 2, 180, 90); $gp.AddArc($bx + $bw - $rr * 2, $by, $rr * 2, $rr * 2, 270, 90)
$gp.AddLine($bx + $bw, $by + $bh, $bx, $by + $bh); $gp.CloseFigure()
$g.DrawPath($pen, $gp)
$g.DrawLine($pen, $bx + 30, $by + 45, $bx + $bw - 30, $by + 45)
$g.DrawLine($pen, $bx, $by + $bh - 25, $bx - 70, $by + $bh - 25)
$g.FillEllipse((New-Object System.Drawing.SolidBrush $teal), $bx - 86, $by + $bh - 34, 18, 18)
foreach ($wx in @(($bx + $bw - 150), ($bx + $bw - 85))) {
  $g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 18, 12, 30))), $wx, $by + $bh - 22, 56, 56)
  $g.DrawEllipse($pen, $wx, $by + $bh - 22, 56, 56)
}
# glow helper: draw a string several times, wider and fainter
function Glow($text, $font, $color, $x, $y, $fmt) {
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $path.AddString($text, $font.FontFamily, [int]$font.Style, $font.Size, (New-Object System.Drawing.PointF ($x, $y)), $fmt)
  foreach ($s in 26, 20, 15, 11, 8, 5) {
    $pn = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(16, $color.R, $color.G, $color.B)), $s
    $pn.LineJoin = 'Round'
    $g.DrawPath($pn, $path)
  }
  $g.FillPath((New-Object System.Drawing.SolidBrush $color), $path)
}
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = 'Center'
$white = [System.Drawing.Color]::FromArgb(255, 245, 245, 247)
$pink = [System.Drawing.Color]::FromArgb(255, 255, 79, 163)
$f1 = New-Object System.Drawing.Font 'Segoe UI Black', 92, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
Glow 'TRAILER' $f1 $white ($w / 2) 530 $fmt
$f2 = New-Object System.Drawing.Font 'Script MT Bold', 190, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
Glow 'Hoes' $f2 $pink ($w / 2) 600 $fmt
# a thin line and the tagline, spaced out like the game's "PREMIUM"
$lp = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(200, 245, 245, 247)), 2
$g.DrawLine($lp, 150, 878, $w - 150, 878); $g.DrawLine($lp, 150, 948, $w - 150, 948)
$f3 = New-Object System.Drawing.Font 'Bahnschrift SemiBold', 30, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
Glow 'H  A  U  L     I  T     H  O  M  E' $f3 $white ($w / 2) 893 $fmt
$g.Dispose()
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
# the game draws only pictures with power-of-two sizes safely (a 690x1206 one crashed it, 0.3.13):
# the picture is scaled to 512x1024 and stretched back over the display when drawn
$src = [System.Drawing.Image]::FromFile($out)
$pot = New-Object System.Drawing.Bitmap 512, 1024
$g2 = [System.Drawing.Graphics]::FromImage($pot)
$g2.InterpolationMode = 'HighQualityBicubic'
$g2.DrawImage($src, 0, 0, 512, 1024)
$g2.Dispose(); $src.Dispose()
$pot.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$pot.Dispose()
