# Usage Meter Face - renders PC previews of the four styles into face/preview.
#
#   .\face\tools\preview.ps1
#
# The drawing code below is a line-by-line port of face/source/FaceDraw.mc on top of a small
# stand-in for Connect IQ's Dc that uses the real bitmap fonts from face/resources/fonts.
# It exists because layout work needs a picture and the simulator is not always available;
# keep the two in step. It is an approximation: the watch's own line and arc rendering differ
# a little.

param(
    [int]$Percent = 64,
    [string]$Time = '09:41',
    # Caption override, to preview the status texts ("NO RELAY SET", "ERR 401", "WAITING").
    [string]$Label,
    [switch]$Sleep
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public class BmFont
{
    public class G { public int X, Y, W, H, XOff, YOff, Adv; }
    public Dictionary<int, G> Glyphs = new Dictionary<int, G>();
    public int LineHeight;
    public Bitmap Atlas;

    public BmFont(string fntPath)
    {
        foreach (var line in File.ReadAllLines(fntPath))
        {
            var kv = new Dictionary<string, string>();
            foreach (var part in line.Split(' ')) { int i = part.IndexOf('='); if (i > 0) kv[part.Substring(0, i)] = part.Substring(i + 1); }
            if (line.StartsWith("common")) LineHeight = int.Parse(kv["lineHeight"]);
            if (line.StartsWith("char "))
                Glyphs[int.Parse(kv["id"])] = new G { X = int.Parse(kv["x"]), Y = int.Parse(kv["y"]), W = int.Parse(kv["width"]), H = int.Parse(kv["height"]), XOff = int.Parse(kv["xoffset"]), YOff = int.Parse(kv["yoffset"]), Adv = int.Parse(kv["xadvance"]) };
        }
        using (var raw = new Bitmap(Path.ChangeExtension(fntPath, ".png"))) Atlas = new Bitmap(raw);
    }

    public int Width(string text) { int w = 0; foreach (char c in text) { G g; if (Glyphs.TryGetValue(c, out g)) w += g.Adv; } return w; }
}

public class Fonts { public BmFont time, pct, num, text, small; public int textMid = 12; }

public class Data
{
    public int hour, minute, battery; public int? percent;
    public string time, date, batteryText, heartText, stepsText, percentText, label = "CLAUDE USED";
}

// Stand-in for Toybox.Graphics.Dc with the calls FaceDraw uses.
public class Dc
{
    public const int LEFT = 0, CENTER = 1, RIGHT = 2;
    public Bitmap Bmp; Graphics g; Color fg = Color.White; int pen = 1; int w, h;
    public Dc(int width, int height) { w = width; h = height; Bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb); g = Graphics.FromImage(Bmp); g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.Half; }
    static Color C(int rgb) { return Color.FromArgb(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255); }
    public int getWidth() { return w; }
    public int getHeight() { return h; }
    public void setColor(int rgb) { fg = C(rgb); }
    public void clear(int rgb) { g.Clear(C(rgb)); }
    public void setPenWidth(int p) { pen = p; }
    Pen P() { return new Pen(fg, pen); }
    public void drawLine(double x1, double y1, double x2, double y2) { using (var p = P()) g.DrawLine(p, (float)x1 + 0.5f, (float)y1 + 0.5f, (float)x2 + 0.5f, (float)y2 + 0.5f); }
    public void drawCircle(int cx, int cy, int r) { using (var p = P()) g.DrawEllipse(p, cx - r + 0.5f, cy - r + 0.5f, 2 * r, 2 * r); }
    public void fillCircle(int cx, int cy, int r) { using (var b = new SolidBrush(fg)) g.FillEllipse(b, cx - r, cy - r, 2 * r + 1, 2 * r + 1); }
    public void fillRectangle(int x, int y, int rw, int rh) { using (var b = new SolidBrush(fg)) g.FillRectangle(b, x, y, rw, rh); }
    static GraphicsPath Round(float x, float y, float rw, float rh, float r)
    {
        var path = new GraphicsPath(); float d = Math.Min(Math.Min(rw, rh), 2 * r);
        path.AddArc(x, y, d, d, 180, 90); path.AddArc(x + rw - d, y, d, d, 270, 90); path.AddArc(x + rw - d, y + rh - d, d, d, 0, 90); path.AddArc(x, y + rh - d, d, d, 90, 90); path.CloseFigure(); return path;
    }
    public void fillRoundedRectangle(int x, int y, int rw, int rh, int r) { using (var b = new SolidBrush(fg)) using (var path = Round(x, y, rw, rh, r)) g.FillPath(b, path); }
    public void drawRoundedRectangle(int x, int y, int rw, int rh, int r) { using (var p = P()) using (var path = Round(x + 0.5f, y + 0.5f, rw - 1, rh - 1, r)) g.DrawPath(p, path); }
    // Connect IQ angles: degrees counter-clockwise from 3 o'clock; drawn clockwise from start to end.
    public void drawArcClockwise(int cx, int cy, int r, int start, int end)
    {
        int sweep = ((start - end) % 360 + 360) % 360; if (sweep == 0) sweep = 360;
        using (var p = P()) g.DrawArc(p, cx - r + 0.5f, cy - r + 0.5f, 2 * r, 2 * r, -start, sweep);
    }
    public int getTextWidthInPixels(string text, BmFont f) { return f.Width(text); }
    public void drawText(int x, int y, BmFont f, string text, int justify)
    {
        g.Flush();
        int px = x; if (justify == CENTER) px = x - f.Width(text) / 2; else if (justify == RIGHT) px = x - f.Width(text);
        foreach (char c in text)
        {
            BmFont.G gl; if (!f.Glyphs.TryGetValue(c, out gl)) continue;
            for (int j = 0; j < gl.H; j++) for (int i = 0; i < gl.W; i++)
            {
                int a = f.Atlas.GetPixel(gl.X + i, gl.Y + j).G; if (a == 0) continue;
                int tx = px + gl.XOff + i, ty = y + gl.YOff + j; if (tx < 0 || ty < 0 || tx >= w || ty >= h) continue;
                Color d = Bmp.GetPixel(tx, ty);
                Bmp.SetPixel(tx, ty, Color.FromArgb(255, (d.R * (255 - a) + fg.R * a) / 255, (d.G * (255 - a) + fg.G * a) / 255, (d.B * (255 - a) + fg.B * a) / 255));
            }
            px += gl.Adv;
        }
    }
}

// ---- port of face/source/FaceDraw.mc ---------------------------------------------------
public static class FaceDraw
{
    const int ORANGE = 0xD97757, INK = 0x141413, IVORY = 0xFAF9F5, PAPER = 0xF0EEE6;
    const int RULE_ON_DARK = 0x4A4A46, RULE_ON_LIGHT = 0xC4C0B4, TRACK_ON_DARK = 0x3A3A37, TRACK_ON_LIGHT = 0xD6D2C6;
    const int SLEEP_GRAY = 0x8C8C86, SLEEP_ORANGE = 0x9A5540;

    static void starburst(Dc dc, int cx, int cy, int radius, int color)
    {
        dc.setColor(color); dc.setPenWidth(3);
        for (int i = 0; i < 16; i++)
        {
            double angle = i * Math.PI / 8, outer = (i % 2 == 0) ? radius : radius * 0.7, inner = radius * 0.18;
            dc.drawLine(cx + inner * Math.Cos(angle), cy + inner * Math.Sin(angle), cx + outer * Math.Cos(angle), cy + outer * Math.Sin(angle));
        }
    }
    static void spaced(Dc dc, int x, int y, BmFont font, string text, int gap, bool centered)
    {
        int total = -gap; foreach (char c in text) total += dc.getTextWidthInPixels(c.ToString(), font) + gap;
        int px = centered ? x - total / 2 : x;
        foreach (char c in text) { dc.drawText(px, y, font, c.ToString(), Dc.LEFT); px += dc.getTextWidthInPixels(c.ToString(), font) + gap; }
    }
    static void battery(Dc dc, int x, int y, int percent)
    {
        dc.setPenWidth(2); dc.drawRoundedRectangle(x, y, 27, 16, 3); dc.fillRectangle(x + 28, y + 5, 3, 6);
        int fill = 19 * percent / 100; if (fill > 0) dc.fillRectangle(x + 4, y + 4, fill, 8);
    }
    static void heart(Dc dc, int x, int y)
    {
        dc.setPenWidth(2); double px = 0, py = 0;
        for (int i = 0; i <= 24; i++)
        {
            double t = i * Math.PI / 12, s = Math.Sin(t);
            double nx = x + 12 + 11.5 * s * s * s;
            double ny = y + 9 - 0.72 * (13 * Math.Cos(t) - 5 * Math.Cos(2 * t) - 2 * Math.Cos(3 * t) - Math.Cos(4 * t));
            if (i > 0) dc.drawLine(px, py, nx, ny);
            px = nx; py = ny;
        }
    }
    static void shoe(Dc dc, int x, int y)
    {
        dc.setPenWidth(2); int[] pts = { 0, 14, 1, 7, 6, 8, 12, 1, 17, 6, 25, 9, 30, 12, 30, 15, 0, 15 }; int count = pts.Length / 2;
        for (int i = 0; i < count; i++) { int j = (i + 1) % count; dc.drawLine(x + pts[i * 2], y + pts[i * 2 + 1], x + pts[j * 2], y + pts[j * 2 + 1]); }
    }
    static void stat(Dc dc, int cx, int cy, Fonts f, int kind, string text, Data d, int textColor, int iconColor)
    {
        int iconWidth = (kind == 1) ? 24 : 31;
        int left = cx - (iconWidth + 8 + dc.getTextWidthInPixels(text, f.text)) / 2;
        dc.setColor(iconColor);
        if (kind == 0) battery(dc, left, cy - 8, d.battery); else if (kind == 1) heart(dc, left, cy - 10); else shoe(dc, left, cy - 8);
        dc.setColor(textColor); dc.drawText(left + iconWidth + 8, cy - f.textMid, f.text, text, Dc.LEFT);
    }
    static void statsRow(Dc dc, int cx, int cy, Fonts f, Data d, int textColor, int iconColor, int heartColor, int ruleColor)
    {
        stat(dc, cx - 126, cy, f, 0, d.batteryText, d, textColor, iconColor);
        stat(dc, cx, cy, f, 1, d.heartText, d, textColor, heartColor);
        stat(dc, cx + 126, cy, f, 2, d.stepsText, d, textColor, iconColor);
        dc.setColor(ruleColor); dc.setPenWidth(1);
        dc.drawLine(cx - 66, cy - 15, cx - 66, cy + 15); dc.drawLine(cx + 66, cy - 15, cx + 66, cy + 15);
    }
    static void hand(Dc dc, int cx, int cy, double angle, int length, int tail, int pen, int color)
    {
        double s = Math.Sin(angle), c = Math.Cos(angle); dc.setColor(color); dc.setPenWidth(pen);
        dc.drawLine(cx - tail * s, cy + tail * c, cx + length * s, cy - length * c);
    }
    static void hands(Dc dc, int cx, int cy, Data d, int hourColor, int minuteColor, int hourPen, int minutePen)
    {
        hand(dc, cx, cy, ((d.hour % 12) * 60 + d.minute) * Math.PI / 360, 104, 20, hourPen, hourColor);
        hand(dc, cx, cy, d.minute * Math.PI / 30, 160, 26, minutePen, minuteColor);
    }
    static int usagePercent(Data d) { return d.percent == null ? 0 : (d.percent.Value > 100 ? 100 : d.percent.Value); }

    public static void paper(Dc dc, Data d, Fonts f)
    {
        int cx = dc.getWidth() / 2;
        dc.clear(PAPER);
        starburst(dc, cx, 68, 24, ORANGE);
        dc.setColor(INK);
        spaced(dc, cx, 108, f.text, d.date, 5, true);
        dc.drawText(cx, 142, f.time, d.time, Dc.CENTER);
        statsRow(dc, cx, 268, f, d, INK, INK, ORANGE, RULE_ON_LIGHT);
        dc.setColor(RULE_ON_LIGHT); dc.setPenWidth(1); dc.drawLine(66, 300, 388, 300);
        dc.setColor(INK); spaced(dc, 58, 334, f.text, d.label, 2, false);
        dc.setColor(ORANGE); dc.drawText(404, 316, f.pct, d.percentText, Dc.RIGHT);
        dc.setColor(TRACK_ON_LIGHT); dc.fillRoundedRectangle(112, 384, 230, 12, 6);
        int fill = 230 * usagePercent(d) / 100;
        if (fill > 0) { if (fill < 12) fill = 12; dc.setColor(ORANGE); dc.fillRoundedRectangle(112, 384, fill, 12, 6); }
    }

    public static void orbit(Dc dc, Data d, Fonts f)
    {
        int cx = dc.getWidth() / 2, cy = dc.getHeight() / 2;
        dc.clear(INK);
        dc.setPenWidth(12); dc.setColor(TRACK_ON_DARK); dc.drawCircle(cx, cy, 217);
        int sweep = 360 * usagePercent(d) / 100;
        if (sweep >= 360) { dc.setColor(ORANGE); dc.drawCircle(cx, cy, 217); }
        else if (sweep > 0) { dc.setColor(ORANGE); dc.drawArcClockwise(cx, cy, 217, 90, (90 - sweep + 360) % 360); }
        starburst(dc, cx, 92, 22, ORANGE);
        dc.setColor(IVORY);
        spaced(dc, cx, 128, f.text, d.date, 5, true);
        dc.drawText(cx, 160, f.time, d.time, Dc.CENTER);
        statsRow(dc, cx, 282, f, d, IVORY, IVORY, ORANGE, RULE_ON_DARK);
        dc.setColor(IVORY); spaced(dc, cx, 314, f.text, d.label, 3, true);
        dc.setColor(ORANGE); dc.drawText(cx, 346, f.pct, d.percentText, Dc.CENTER);
    }

    public static void terminal(Dc dc, Data d, Fonts f)
    {
        int cx = dc.getWidth() / 2;
        dc.clear(INK);
        starburst(dc, cx, 64, 22, ORANGE);
        dc.setColor(IVORY);
        dc.drawText(cx, 100, f.text, d.date, Dc.CENTER);
        dc.drawText(cx, 136, f.time, d.time, Dc.CENTER);
        battery(dc, 92, 228, d.battery);
        dc.drawText(136, 236 - f.textMid, f.text, d.batteryText, Dc.LEFT);
        shoe(dc, 92, 262);
        dc.drawText(136, 270 - f.textMid, f.text, d.stepsText, Dc.LEFT);
        dc.drawText(294, 236 - f.textMid, f.text, d.heartText.ToUpper(), Dc.LEFT);
        dc.setColor(ORANGE); heart(dc, 258, 226);
        dc.setColor(RULE_ON_DARK); dc.setPenWidth(1);
        dc.drawLine(240, 222, 240, 286); dc.drawLine(66, 304, 388, 304);
        dc.setColor(IVORY); dc.drawText(58, 330, f.text, d.label, Dc.LEFT);
        dc.setColor(ORANGE); dc.drawText(398, 320, f.pct, d.percentText, Dc.RIGHT);
        int lit = (usagePercent(d) + 5) / 10;
        for (int i = 0; i < 10; i++) { dc.setColor(i < lit ? ORANGE : RULE_ON_DARK); dc.fillRectangle(99 + i * 26, 376, 22, 12); }
    }

    public static void dial(Dc dc, Data d, Fonts f)
    {
        int cx = dc.getWidth() / 2, cy = dc.getHeight() / 2;
        dc.clear(PAPER); dc.setColor(INK);
        dc.setPenWidth(3);
        for (int i = 0; i < 12; i++)
        {
            double angle = i * Math.PI / 6; int inner = (i % 3 == 0) ? 205 : 197;
            dc.drawLine(cx + inner * Math.Sin(angle), cy - inner * Math.Cos(angle), cx + 217 * Math.Sin(angle), cy - 217 * Math.Cos(angle));
        }
        dc.drawText(cx, 30, f.num, "12", Dc.CENTER);
        dc.drawText(420, cy - 14, f.num, "3", Dc.RIGHT);
        dc.drawText(34, cy - 14, f.num, "9", Dc.LEFT);
        starburst(dc, cx, 108, 20, ORANGE);
        dc.setColor(INK);
        spaced(dc, cx, 140, f.text, d.date, 5, true);
        statsRow(dc, cx, 290, f, d, INK, INK, INK, RULE_ON_LIGHT);
        dc.setPenWidth(10); dc.setColor(TRACK_ON_LIGHT); dc.drawArcClockwise(cx, 404, 84, 180, 0);
        int sweep = 180 * usagePercent(d) / 100;
        if (sweep > 0) { dc.setColor(ORANGE); dc.drawArcClockwise(cx, 404, 84, 180, 180 - sweep); }
        dc.setColor(INK); dc.drawText(cx, 364, f.small, d.label, Dc.CENTER);
        dc.setColor(ORANGE); dc.drawText(cx, 382, f.num, d.percentText, Dc.CENTER);
        hands(dc, cx, cy, d, INK, ORANGE, 9, 5);
        dc.setColor(ORANGE); dc.fillCircle(cx, cy, 9);
    }

    public static void sleep(Dc dc, Data d, Fonts f, int style)
    {
        int cx = dc.getWidth() / 2, cy = dc.getHeight() / 2;
        dc.clear(0x000000);
        if (style == 3) { hands(dc, cx, cy, d, SLEEP_GRAY, SLEEP_GRAY, 3, 3); return; }
        int dx = ((d.minute % 5) - 2) * 8, dy = (((d.minute / 5) % 5) - 2) * 8;
        dc.setColor(SLEEP_GRAY); dc.drawText(cx + dx, cy - 44 + dy, f.pct, d.time, Dc.CENTER);
        if (d.percent != null) { dc.setColor(SLEEP_ORANGE); dc.drawText(cx + dx, cy + 26 + dy, f.text, d.percentText, Dc.CENTER); }
    }
}

public static class Sheet
{
    // Clips a face to its round display and adds a bezel, like a photo of the watch.
    public static Bitmap Round(Bitmap face)
    {
        int n = face.Width, pad = 14; var outBmp = new Bitmap(n + 2 * pad, n + 2 * pad, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(outBmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias; g.Clear(Color.Transparent);
            using (var b = new SolidBrush(Color.FromArgb(38, 38, 36))) g.FillEllipse(b, 0, 0, n + 2 * pad, n + 2 * pad);
            using (var path = new GraphicsPath()) { path.AddEllipse(pad, pad, n, n); g.SetClip(path); g.DrawImage(face, pad, pad, n, n); }
        }
        return outBmp;
    }
}
'@

$face = Split-Path $PSScriptRoot -Parent
$fontDir = Join-Path $face 'resources\fonts'
$outDir = Join-Path $face 'preview'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
function Get-BmFont($id) { New-Object BmFont (Join-Path $fontDir "$($id.ToLower()).fnt") }

$serif = New-Object Fonts; $serif.time = Get-BmFont 'SerifTime'; $serif.pct = Get-BmFont 'SerifPct'; $serif.text = Get-BmFont 'SerifText'
$pixel = New-Object Fonts; $pixel.time = Get-BmFont 'PixelTime'; $pixel.pct = Get-BmFont 'PixelPct'; $pixel.text = Get-BmFont 'PixelText'; $pixel.textMid = 8
$dialFonts = New-Object Fonts; $dialFonts.num = Get-BmFont 'SerifNum'; $dialFonts.text = Get-BmFont 'SerifText'; $dialFonts.small = Get-BmFont 'SerifSmall'

$d = New-Object Data
$d.time = $Time; $d.hour = [int]$Time.Substring(0, 2); $d.minute = [int]$Time.Substring(3, 2)
$d.date = 'SAT 28'; $d.battery = 82; $d.batteryText = '82%'; $d.heartText = '72 bpm'; $d.stepsText = '6,248'
$d.percent = $Percent; $d.percentText = "$Percent%"
if ($Label) { $d.label = $Label; $d.percent = $null; $d.percentText = '--%' }

$styles = @(
    @{ name = 'paper';    title = '01  PAPER';    fonts = $serif;     index = 0 },
    @{ name = 'orbit';    title = '02  ORBIT';    fonts = $serif;     index = 1 },
    @{ name = 'terminal'; title = '03  TERMINAL'; fonts = $pixel;     index = 2 },
    @{ name = 'dial';     title = '04  DIAL';     fonts = $dialFonts; index = 3 })

$suffix = ''; if ($Sleep) { $suffix = '-sleep' }
$rounds = @()
foreach ($s in $styles) {
    $dc = New-Object Dc 454, 454
    if ($Sleep) { [FaceDraw]::sleep($dc, $d, $s.fonts, $s.index) }
    else {
        switch ($s.index) { 0 { [FaceDraw]::paper($dc, $d, $s.fonts) } 1 { [FaceDraw]::orbit($dc, $d, $s.fonts) } 2 { [FaceDraw]::terminal($dc, $d, $s.fonts) } 3 { [FaceDraw]::dial($dc, $d, $s.fonts) } }
    }
    $round = [Sheet]::Round($dc.Bmp)
    $round.Save((Join-Path $outDir "$($s.name)$suffix.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $rounds += $round
}

# 2 x 2 contact sheet with captions.
$cell = 520; $sheet = New-Object System.Drawing.Bitmap ($cell * 2), ($cell * 2 + 40)
$g = [System.Drawing.Graphics]::FromImage($sheet); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
$g.Clear([System.Drawing.ColorTranslator]::FromHtml('#FAF9F5'))
$caption = New-Object System.Drawing.Font 'Georgia', 16; $fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = 'Center'
$ink = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#141413'))
for ($i = 0; $i -lt 4; $i++) {
    $x = ($i % 2) * $cell; $y = [math]::Floor($i / 2) * ($cell + 20)
    $g.DrawImage($rounds[$i], $x + 19, $y + 14, 482, 482)
    $g.DrawString($styles[$i].title, $caption, $ink, ($x + $cell / 2), ($y + 502), $fmt)
}
$g.Dispose(); $sheetPath = Join-Path $outDir "faces$suffix.png"; $sheet.Save($sheetPath, [System.Drawing.Imaging.ImageFormat]::Png)
"Wrote $sheetPath"
