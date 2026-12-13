# The phone icon (packages\vise_trailer\assets\icon.png, 256x256) in the app's look (0.4.1): a dark violet
# disc with a neon pink ring, the trailer in pink neon and a small crown above it.
# Run: powershell -ExecutionPolicy Bypass -File tools\make_icon.ps1 packages\vise_trailer\assets\icon.png
param($out, $size = 256)
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
$g.Clear([System.Drawing.Color]::Transparent)
$s = $size / 256.0
function C($a, $r, $gg, $b) { [System.Drawing.Color]::FromArgb($a, $r, $gg, $b) }
$pink = C 255 236 24 158
$pale = C 255 255 214 236

# disc: violet, lighter at the top
$disc = New-Object System.Drawing.Rectangle ([int](8 * $s)), ([int](8 * $s)), ([int](240 * $s)), ([int](240 * $s))
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddEllipse($disc)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $disc, (C 255 92 22 120), (C 255 30 4 44), 90
$g.FillPath($grad, $path)
# soft glow inside the rim, then the neon ring
foreach ($k in 0..5) {
  $p = New-Object System.Drawing.Pen (C (10 + $k * 4) 236 24 158), ((22 - $k * 3) * $s)
  $g.DrawEllipse($p, 14 * $s, 14 * $s, 228 * $s, 228 * $s)
}
$g.DrawEllipse((New-Object System.Drawing.Pen $pink, (7 * $s)), 12 * $s, 12 * $s, 232 * $s, 232 * $s)

# the trailer, drawn twice: a wide faint pen for the glow, then the line itself
function Draw-Trailer($pen, $brush) {
  $bx = 48 * $s; $by = 98 * $s; $bw = 124 * $s; $bh = 66 * $s; $rr = 18 * $s
  $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
  $gp.AddArc($bx, $by, $rr * 2, $rr * 2, 180, 90)
  $gp.AddArc($bx + $bw - $rr * 2, $by, $rr * 2, $rr * 2, 270, 90)
  $gp.AddLine($bx + $bw, $by + $bh, $bx, $by + $bh)
  $gp.CloseFigure()
  $g.DrawPath($pen, $gp)
  # window
  $g.DrawRectangle($pen, $bx + 18 * $s, $by + 16 * $s, 40 * $s, 22 * $s)
  # tow bar and hitch
  $g.DrawLine($pen, $bx + $bw, $by + $bh - 10 * $s, $bx + $bw + 30 * $s, $by + $bh - 10 * $s)
  $g.FillEllipse($brush, $bx + $bw + 26 * $s, $by + $bh - 17 * $s, 14 * $s, 14 * $s)
  # wheel
  $g.DrawEllipse($pen, $bx + 66 * $s, $by + $bh - 6 * $s, 30 * $s, 30 * $s)
}
foreach ($k in 0..3) {
  $glow = New-Object System.Drawing.Pen (C (22 + $k * 10) 236 24 158), ((26 - $k * 6) * $s)
  $glow.LineJoin = 'Round'; $glow.StartCap = 'Round'; $glow.EndCap = 'Round'
  Draw-Trailer $glow (New-Object System.Drawing.SolidBrush (C 30 236 24 158))
}
$line = New-Object System.Drawing.Pen $pink, (8 * $s)
$line.LineJoin = 'Round'; $line.StartCap = 'Round'; $line.EndCap = 'Round'
Draw-Trailer $line (New-Object System.Drawing.SolidBrush $pink)
$core = New-Object System.Drawing.Pen $pale, (2.5 * $s)
$core.LineJoin = 'Round'
Draw-Trailer $core (New-Object System.Drawing.SolidBrush $pale)

# crown above the trailer, pale pink with a pink glow
$crown = New-Object System.Drawing.Drawing2D.GraphicsPath
$cx = 128 * $s; $cy = 62 * $s
$pts = @(
  (New-Object System.Drawing.PointF ($cx - 30 * $s), ($cy + 18 * $s)),
  (New-Object System.Drawing.PointF ($cx - 34 * $s), ($cy - 10 * $s)),
  (New-Object System.Drawing.PointF ($cx - 15 * $s), ($cy + 4 * $s)),
  (New-Object System.Drawing.PointF ($cx), ($cy - 18 * $s)),
  (New-Object System.Drawing.PointF ($cx + 15 * $s), ($cy + 4 * $s)),
  (New-Object System.Drawing.PointF ($cx + 34 * $s), ($cy - 10 * $s)),
  (New-Object System.Drawing.PointF ($cx + 30 * $s), ($cy + 18 * $s))
)
$crown.AddPolygon($pts)
foreach ($k in 0..2) {
  $p = New-Object System.Drawing.Pen (C (30 + $k * 20) 236 24 158), ((16 - $k * 5) * $s)
  $p.LineJoin = 'Round'
  $g.DrawPath($p, $crown)
}
$g.FillPath((New-Object System.Drawing.SolidBrush $pale), $crown)

$g.Dispose()
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
