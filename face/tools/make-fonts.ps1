# Usage Meter Face - builds the bitmap fonts in face/resources/fonts from the OFL fonts in
# face/fonts-src. Run it again after changing a size or a character set:
#
#   .\face\tools\make-fonts.ps1
#
# Output per font: <name>.fnt (BMFont text format) and <name>.png (8-bit grayscale atlas, the
# same format as the font in the Connect IQ SDK's Analog sample), plus fonts.xml.
#
# Every font gets a tight line box: drawText(x, y) puts the top of the tallest glyph exactly
# at y, and the font height is the distance from there to the lowest glyph bottom. That keeps
# the layout maths in the watch face simple and lets face/tools/preview.ps1 reproduce it.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;

public static class FontBaker
{
    class Glyph { public char Ch; public int W, H, Top, Left, Advance, X, Y; public byte[] Px; }

    // Renders `chars` at `px` pixels and writes <outBase>.fnt and <outBase>.png.
    // threshold > 0 makes a 1-level (pixel-art) font; letterSpacing is added to every advance.
    public static string Bake(FontFamily family, FontStyle style, float px, string chars, string outBase, int threshold, int letterSpacing)
    {
        var glyphs = new List<Glyph>();
        int pad = (int)Math.Ceiling(px);
        int cell = pad * 3;
        using (var font = new Font(family, px, style, GraphicsUnit.Pixel))
        using (var fmt = (StringFormat)StringFormat.GenericTypographic.Clone())
        {
            fmt.FormatFlags |= StringFormatFlags.MeasureTrailingSpaces | StringFormatFlags.NoClip;
            foreach (char ch in chars)
            {
                using (var bmp = new Bitmap(cell, cell, PixelFormat.Format32bppArgb))
                using (var g = Graphics.FromImage(bmp))
                {
                    g.Clear(Color.Black);
                    g.TextRenderingHint = TextRenderingHint.AntiAlias;
                    g.DrawString(ch.ToString(), font, Brushes.White, pad, pad, fmt);
                    float adv = g.MeasureString(ch.ToString(), font, new PointF(0, 0), fmt).Width;
                    var data = bmp.LockBits(new Rectangle(0, 0, cell, cell), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                    var raw = new byte[data.Stride * cell];
                    Marshal.Copy(data.Scan0, raw, 0, raw.Length);
                    bmp.UnlockBits(data);
                    int minX = cell, minY = cell, maxX = -1, maxY = -1;
                    var gray = new byte[cell * cell];
                    for (int y = 0; y < cell; y++)
                        for (int x = 0; x < cell; x++)
                        {
                            byte v = raw[y * data.Stride + x * 4 + 1];
                            if (threshold > 0) v = (byte)(v >= threshold ? 255 : 0);
                            gray[y * cell + x] = v;
                            if (v > 8) { if (x < minX) minX = x; if (x > maxX) maxX = x; if (y < minY) minY = y; if (y > maxY) maxY = y; }
                        }
                    var gl = new Glyph { Ch = ch, Advance = (int)Math.Round(adv) + letterSpacing };
                    if (maxX >= 0)
                    {
                        gl.W = maxX - minX + 1; gl.H = maxY - minY + 1; gl.Left = minX - pad; gl.Top = minY - pad;
                        gl.Px = new byte[gl.W * gl.H];
                        for (int y = 0; y < gl.H; y++) Array.Copy(gray, (minY + y) * cell + minX, gl.Px, y * gl.W, gl.W);
                    }
                    glyphs.Add(gl);
                }
            }
        }

        // Tight line box shared by all glyphs of this font.
        int lineTop = int.MaxValue, lineBottom = int.MinValue;
        foreach (var gl in glyphs) if (gl.Px != null) { lineTop = Math.Min(lineTop, gl.Top); lineBottom = Math.Max(lineBottom, gl.Top + gl.H); }
        int lineHeight = lineBottom - lineTop;

        // Shelf packing into a power-of-two atlas.
        int atlasW = 256; long area = 0;
        foreach (var gl in glyphs) area += (gl.W + 1) * (gl.H + 1);
        while ((long)atlasW * atlasW < area * 2 && atlasW < 1024) atlasW *= 2;
        int cx = 0, cy = 0, rowH = 0;
        foreach (var gl in glyphs)
        {
            if (gl.Px == null) continue;
            if (cx + gl.W > atlasW) { cx = 0; cy += rowH + 1; rowH = 0; }
            gl.X = cx; gl.Y = cy; cx += gl.W + 1; rowH = Math.Max(rowH, gl.H);
        }
        int usedH = cy + rowH, atlasH = 32;
        while (atlasH < usedH) atlasH *= 2;
        var atlas = new byte[atlasW * atlasH];
        foreach (var gl in glyphs)
            if (gl.Px != null) for (int y = 0; y < gl.H; y++) Array.Copy(gl.Px, y * gl.W, atlas, (gl.Y + y) * atlasW + gl.X, gl.W);

        string name = Path.GetFileName(outBase);
        WriteGrayPng(outBase + ".png", atlas, atlasW, atlasH);
        var sb = new StringBuilder();
        sb.AppendFormat("info face=\"{0}\" size={1} bold=0 italic=0 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0\n", family.Name, (int)px);
        sb.AppendFormat("common lineHeight={0} base={0} scaleW={1} scaleH={2} pages=1 packed=0 alphaChnl=1 redChnl=0 greenChnl=0 blueChnl=0\n", lineHeight, atlasW, atlasH);
        sb.AppendFormat("page id=0 file=\"{0}.png\"\n", name);
        sb.AppendFormat("chars count={0}\n", glyphs.Count);
        foreach (var gl in glyphs)
            sb.AppendFormat("char id={0} x={1} y={2} width={3} height={4} xoffset={5} yoffset={6} xadvance={7} page=0 chnl=15\n",
                (int)gl.Ch, gl.X, gl.Y, gl.W, gl.H, gl.Px == null ? 0 : gl.Left, gl.Px == null ? 0 : gl.Top - lineTop, gl.Advance);
        File.WriteAllText(outBase + ".fnt", sb.ToString(), new UTF8Encoding(false));
        return string.Format("{0,-12} {1,3}px  {2,3} glyphs  line {3,3}px  atlas {4}x{5}  ink {6:N0} px", name, (int)px, glyphs.Count, lineHeight, atlasW, atlasH, InkArea(glyphs));
    }

    static long InkArea(List<Glyph> glyphs) { long a = 0; foreach (var g in glyphs) a += g.W * g.H; return a; }

    static void WriteGrayPng(string path, byte[] gray, int w, int h)
    {
        var raw = new byte[(w + 1) * h];
        for (int y = 0; y < h; y++) Array.Copy(gray, y * w, raw, y * (w + 1) + 1, w);   // filter byte 0 per row
        byte[] deflated;
        using (var ms = new MemoryStream())
        {
            using (var ds = new DeflateStream(ms, CompressionLevel.Optimal, true)) ds.Write(raw, 0, raw.Length);
            deflated = ms.ToArray();
        }
        uint a = 1, b = 0;
        foreach (byte v in raw) { a = (a + v) % 65521; b = (b + a) % 65521; }
        var idat = new byte[deflated.Length + 6];
        idat[0] = 0x78; idat[1] = 0x9C;
        Array.Copy(deflated, 0, idat, 2, deflated.Length);
        uint adler = (b << 16) | a;
        idat[idat.Length - 4] = (byte)(adler >> 24); idat[idat.Length - 3] = (byte)(adler >> 16); idat[idat.Length - 2] = (byte)(adler >> 8); idat[idat.Length - 1] = (byte)adler;
        using (var fs = File.Create(path))
        {
            fs.Write(new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }, 0, 8);
            var ihdr = new byte[13];
            ihdr[0] = (byte)(w >> 24); ihdr[1] = (byte)(w >> 16); ihdr[2] = (byte)(w >> 8); ihdr[3] = (byte)w;
            ihdr[4] = (byte)(h >> 24); ihdr[5] = (byte)(h >> 16); ihdr[6] = (byte)(h >> 8); ihdr[7] = (byte)h;
            ihdr[8] = 8; ihdr[9] = 0;   // 8-bit grayscale
            Chunk(fs, "IHDR", ihdr); Chunk(fs, "IDAT", idat); Chunk(fs, "IEND", new byte[0]);
        }
    }

    static uint[] crcTable;
    static void Chunk(Stream s, string type, byte[] data)
    {
        if (crcTable == null)
        {
            crcTable = new uint[256];
            for (uint n = 0; n < 256; n++) { uint c = n; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1; crcTable[n] = c; }
        }
        var t = Encoding.ASCII.GetBytes(type);
        var len = new byte[] { (byte)(data.Length >> 24), (byte)(data.Length >> 16), (byte)(data.Length >> 8), (byte)data.Length };
        s.Write(len, 0, 4); s.Write(t, 0, 4); s.Write(data, 0, data.Length);
        uint crc = 0xFFFFFFFF;
        foreach (byte v in t) crc = crcTable[(crc ^ v) & 0xFF] ^ (crc >> 8);
        foreach (byte v in data) crc = crcTable[(crc ^ v) & 0xFF] ^ (crc >> 8);
        crc ^= 0xFFFFFFFF;
        s.Write(new byte[] { (byte)(crc >> 24), (byte)(crc >> 16), (byte)(crc >> 8), (byte)crc }, 0, 4);
    }
}
'@

$face = Split-Path $PSScriptRoot -Parent
$out = Join-Path $face 'resources\fonts'
New-Item -ItemType Directory -Force -Path $out | Out-Null

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile((Join-Path $face 'fonts-src\newsreader\Newsreader-Variable.ttf'))
$pfc.AddFontFile((Join-Path $face 'fonts-src\silkscreen\Silkscreen-Regular.ttf'))
function Get-Family($name) {
    $f = $pfc.Families | Where-Object { $_.Name -eq $name } | Select-Object -First 1
    if (-not $f) { throw "Font family '$name' not found. Available: $(($pfc.Families | ForEach-Object Name) -join ', ')" }
    return $f
}

$digits = '0123456789'
$caps = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
# id, family, pixel size, characters, antialias (false = crisp pixel font), extra letter spacing.
# Sizes are for a 454 x 454 display (Forerunner 965 and the like).
$fonts = @(
    @{ id = 'SerifTime';  family = 'Newsreader Medium';   px = 118; chars = "$digits`:";            aa = $true;  spacing = 0 },
    @{ id = 'SerifPct';   family = 'Newsreader SemiBold'; px = 66;  chars = "$digits%:-";           aa = $true;  spacing = 0 },
    @{ id = 'SerifNum';   family = 'Newsreader Medium';   px = 38;  chars = "$digits%-";            aa = $true;  spacing = 0 },
    @{ id = 'SerifText';  family = 'Newsreader';          px = 27;  chars = "$caps$digits %,:-bpm"; aa = $true;  spacing = 0 },
    @{ id = 'SerifSmall'; family = 'Newsreader Medium';   px = 17;  chars = "$caps$digits -";        aa = $true;  spacing = 0 },
    @{ id = 'PixelTime';  family = 'Silkscreen';          px = 96;  chars = "$digits`:";            aa = $false; spacing = 0 },
    @{ id = 'PixelPct';   family = 'Silkscreen';          px = 56;  chars = "$digits%:-";           aa = $false; spacing = 0 },
    @{ id = 'PixelText';  family = 'Silkscreen';          px = 24;  chars = "$caps$digits %,:-";    aa = $false; spacing = 0 }
)

$xml = @('<resources>', '    <!-- Generated by tools/make-fonts.ps1. Newsreader and Silkscreen, SIL Open Font License. -->', '    <fonts>')
foreach ($f in $fonts) {
    $base = Join-Path $out $f.id.ToLower()
    $threshold = 0; if (-not $f.aa) { $threshold = 128 }
    [FontBaker]::Bake((Get-Family $f.family), [System.Drawing.FontStyle]::Regular, $f.px, $f.chars, $base, $threshold, $f.spacing)
    $xml += ('        <font id="{0}" filename="{1}.fnt" antialias="{2}"/>' -f $f.id, $f.id.ToLower(), $f.aa.ToString().ToLower())
}
$xml += @('    </fonts>', '</resources>')
[System.IO.File]::WriteAllText((Join-Path $out 'fonts.xml'), ($xml -join "`n") + "`n", (New-Object System.Text.UTF8Encoding($false)))
"Wrote $($fonts.Count) fonts to $out"
