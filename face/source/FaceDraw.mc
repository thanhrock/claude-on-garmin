import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// What one frame shows. Filled in by FaceView.collect().
class FaceData {
    var hour = 0;            // 0-23, for the analog hands
    var minute = 0;
    var time = "";           // "09:41"
    var date = "";           // "SAT 28"
    var battery = 0;         // 0-100
    var batteryText = "";    // "82%"
    var heartText = "";      // "72 bpm"
    var stepsText = "";      // "6,248"
    var percent = null;      // usage 0-100, or null when unknown
    var percentText = "";    // "64%"
    var label = "CLAUDE USED"; // caption of the usage number; a short status when there is none
}

// The bitmap fonts of the current style (see resources/fonts and tools/make-fonts.ps1).
// Every font has a tight line box: drawText puts the top of the tallest glyph at y.
class FaceFonts {
    var time = null;
    var pct = null;
    var num = null;
    var text = null;
    var small = null;
    var textMid = 12;        // from the top of a `text` line to the middle of its digits
}

// Drawing code for the four styles. Coordinates are for a 454 x 454 round display.
// tools/preview.ps1 mirrors these functions line by line to render previews on a PC,
// so change both together.
module FaceDraw {

    const ORANGE = 0xD97757;
    const INK = 0x141413;
    const IVORY = 0xFAF9F5;
    const PAPER = 0xF0EEE6;
    const MUTED_ON_DARK = 0xB0AEA5;
    const MUTED_ON_LIGHT = 0x5E5D59;
    const RULE_ON_DARK = 0x4A4A46;
    const RULE_ON_LIGHT = 0xC4C0B4;
    const TRACK_ON_DARK = 0x3A3A37;
    const TRACK_ON_LIGHT = 0xD6D2C6;
    const SLEEP_GRAY = 0x8C8C86;
    const SLEEP_ORANGE = 0x9A5540;

    // ---- shared pieces -------------------------------------------------------------

    // A 16-ray sunburst ornament.
    function starburst(dc, cx, cy, radius, color) {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        for (var i = 0; i < 16; i++) {
            var angle = i * Math.PI / 8;
            var outer = (i % 2 == 0) ? radius : radius * 0.7;
            var inner = radius * 0.18;
            dc.drawLine(cx + inner * Math.cos(angle), cy + inner * Math.sin(angle),
                        cx + outer * Math.cos(angle), cy + outer * Math.sin(angle));
        }
    }

    // Text with extra space between letters. x is the centre when centered, else the left edge.
    function spaced(dc, x, y, font, text, gap, centered) {
        var chars = text.toCharArray();
        var total = -gap;
        for (var i = 0; i < chars.size(); i++) {
            total += dc.getTextWidthInPixels(chars[i].toString(), font) + gap;
        }
        var px = centered ? x - total / 2 : x;
        for (var i = 0; i < chars.size(); i++) {
            var s = chars[i].toString();
            dc.drawText(px, y, font, s, Graphics.TEXT_JUSTIFY_LEFT);
            px += dc.getTextWidthInPixels(s, font) + gap;
        }
    }

    // 31 x 16 battery outline with a level bar.
    function battery(dc, x, y, percent) {
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x, y, 27, 16, 3);
        dc.fillRectangle(x + 28, y + 5, 3, 6);
        var fill = 19 * percent / 100;
        if (fill > 0) {
            dc.fillRectangle(x + 4, y + 4, fill, 8);
        }
    }

    // 24 x 21 heart outline.
    function heart(dc, x, y) {
        dc.setPenWidth(2);
        var px = 0.0;
        var py = 0.0;
        for (var i = 0; i <= 24; i++) {
            var t = i * Math.PI / 12;
            var s = Math.sin(t);
            var nx = x + 12 + 11.5 * s * s * s;
            var ny = y + 9 - 0.72 * (13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t));
            if (i > 0) {
                dc.drawLine(px, py, nx, ny);
            }
            px = nx;
            py = ny;
        }
    }

    // 31 x 16 running-shoe outline.
    function shoe(dc, x, y) {
        dc.setPenWidth(2);
        var pts = [0, 14, 1, 7, 6, 8, 12, 1, 17, 6, 25, 9, 30, 12, 30, 15, 0, 15];
        var count = pts.size() / 2;
        for (var i = 0; i < count; i++) {
            var j = (i + 1) % count;
            dc.drawLine(x + pts[i * 2], y + pts[i * 2 + 1], x + pts[j * 2], y + pts[j * 2 + 1]);
        }
    }

    // One "icon + value" group centred on cx. kind: 0 battery, 1 heart, 2 steps.
    function stat(dc, cx, cy, f, kind, text, d, textColor, iconColor) {
        var iconWidth = (kind == 1) ? 24 : 31;
        var left = cx - (iconWidth + 8 + dc.getTextWidthInPixels(text, f.text)) / 2;
        dc.setColor(iconColor, Graphics.COLOR_TRANSPARENT);
        if (kind == 0) {
            battery(dc, left, cy - 8, d.battery);
        } else if (kind == 1) {
            heart(dc, left, cy - 10);
        } else {
            shoe(dc, left, cy - 8);
        }
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + iconWidth + 8, cy - f.textMid, f.text, text, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Battery | heart rate | steps in one row with thin dividers.
    function statsRow(dc, cx, cy, f, d, textColor, iconColor, heartColor, ruleColor) {
        stat(dc, cx - 126, cy, f, 0, d.batteryText, d, textColor, iconColor);
        stat(dc, cx, cy, f, 1, d.heartText, d, textColor, heartColor);
        stat(dc, cx + 126, cy, f, 2, d.stepsText, d, textColor, iconColor);
        dc.setColor(ruleColor, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(cx - 66, cy - 15, cx - 66, cy + 15);
        dc.drawLine(cx + 66, cy - 15, cx + 66, cy + 15);
    }

    // One clock hand; angle in radians clockwise from 12 o'clock.
    function hand(dc, cx, cy, angle, length, tail, pen, color) {
        var s = Math.sin(angle);
        var c = Math.cos(angle);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        dc.drawLine(cx - tail * s, cy + tail * c, cx + length * s, cy - length * c);
    }

    function hands(dc, cx, cy, d, hourColor, minuteColor, hourPen, minutePen) {
        hand(dc, cx, cy, ((d.hour % 12) * 60 + d.minute) * Math.PI / 360, 104, 20, hourPen, hourColor);
        hand(dc, cx, cy, d.minute * Math.PI / 30, 160, 26, minutePen, minuteColor);
    }

    function usagePercent(d) {
        return (d.percent == null) ? 0 : ((d.percent > 100) ? 100 : d.percent);
    }

    // ---- 01 Paper: cream background, serif type, a bar at the bottom ----------------

    function paper(dc, d, f) {
        var cx = dc.getWidth() / 2;
        dc.setColor(INK, PAPER);
        dc.clear();
        starburst(dc, cx, 68, 24, ORANGE);
        dc.setColor(INK, Graphics.COLOR_TRANSPARENT);
        spaced(dc, cx, 108, f.text, d.date, 5, true);
        dc.drawText(cx, 142, f.time, d.time, Graphics.TEXT_JUSTIFY_CENTER);
        statsRow(dc, cx, 268, f, d, INK, INK, ORANGE, RULE_ON_LIGHT);

        dc.setColor(RULE_ON_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(66, 300, 388, 300);

        dc.setColor(INK, Graphics.COLOR_TRANSPARENT);
        spaced(dc, 58, 334, f.text, d.label, 2, false);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(404, 316, f.pct, d.percentText, Graphics.TEXT_JUSTIFY_RIGHT);

        dc.setColor(TRACK_ON_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(112, 384, 230, 12, 6);
        var fill = 230 * usagePercent(d) / 100;
        if (fill > 0) {
            if (fill < 12) {
                fill = 12;
            }
            dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(112, 384, fill, 12, 6);
        }
    }

    // ---- 02 Orbit: dark background, usage as a ring around the edge -----------------

    function orbit(dc, d, f) {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setColor(IVORY, INK);
        dc.clear();

        dc.setPenWidth(12);
        dc.setColor(TRACK_ON_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, 217);
        var sweep = 360 * usagePercent(d) / 100;
        if (sweep >= 360) {
            dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(cx, cy, 217);
        } else if (sweep > 0) {
            dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, 217, Graphics.ARC_CLOCKWISE, 90, (90 - sweep + 360) % 360);
        }

        starburst(dc, cx, 92, 22, ORANGE);
        dc.setColor(IVORY, Graphics.COLOR_TRANSPARENT);
        spaced(dc, cx, 128, f.text, d.date, 5, true);
        dc.drawText(cx, 160, f.time, d.time, Graphics.TEXT_JUSTIFY_CENTER);
        statsRow(dc, cx, 282, f, d, IVORY, IVORY, ORANGE, RULE_ON_DARK);
        dc.setColor(IVORY, Graphics.COLOR_TRANSPARENT);
        spaced(dc, cx, 314, f.text, d.label, 3, true);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 346, f.pct, d.percentText, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // ---- 03 Terminal: dark background, pixel type, a segmented bar ------------------

    function terminal(dc, d, f) {
        var cx = dc.getWidth() / 2;
        dc.setColor(IVORY, INK);
        dc.clear();
        starburst(dc, cx, 64, 22, ORANGE);
        dc.setColor(IVORY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 100, f.text, d.date, Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(cx, 136, f.time, d.time, Graphics.TEXT_JUSTIFY_CENTER);

        // Two rows on the left, one on the right, split by a vertical rule.
        battery(dc, 92, 228, d.battery);
        dc.drawText(136, 236 - f.textMid, f.text, d.batteryText, Graphics.TEXT_JUSTIFY_LEFT);
        shoe(dc, 92, 262);
        dc.drawText(136, 270 - f.textMid, f.text, d.stepsText, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(294, 236 - f.textMid, f.text, d.heartText.toUpper(), Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        heart(dc, 258, 226);

        dc.setColor(RULE_ON_DARK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(240, 222, 240, 286);
        dc.drawLine(66, 304, 388, 304);

        dc.setColor(IVORY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(58, 330, f.text, d.label, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(398, 320, f.pct, d.percentText, Graphics.TEXT_JUSTIFY_RIGHT);

        // Ten segments, one per 10%.
        var lit = (usagePercent(d) + 5) / 10;
        for (var i = 0; i < 10; i++) {
            dc.setColor(i < lit ? ORANGE : RULE_ON_DARK, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(99 + i * 26, 376, 22, 12);
        }
    }

    // ---- 04 Dial: cream background, analog hands, a gauge at the bottom -------------

    function dial(dc, d, f) {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setColor(INK, PAPER);
        dc.clear();

        dc.setPenWidth(3);
        for (var i = 0; i < 12; i++) {
            var angle = i * Math.PI / 6;
            var inner = (i % 3 == 0) ? 205 : 197;
            dc.drawLine(cx + inner * Math.sin(angle), cy - inner * Math.cos(angle),
                        cx + 217 * Math.sin(angle), cy - 217 * Math.cos(angle));
        }
        dc.drawText(cx, 30, f.num, "12", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(420, cy - 14, f.num, "3", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(34, cy - 14, f.num, "9", Graphics.TEXT_JUSTIFY_LEFT);

        starburst(dc, cx, 108, 20, ORANGE);
        dc.setColor(INK, Graphics.COLOR_TRANSPARENT);
        spaced(dc, cx, 140, f.text, d.date, 5, true);
        statsRow(dc, cx, 290, f, d, INK, INK, INK, RULE_ON_LIGHT);

        // Half-circle gauge, filling from the left.
        dc.setPenWidth(10);
        dc.setColor(TRACK_ON_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, 404, 84, Graphics.ARC_CLOCKWISE, 180, 0);
        var sweep = 180 * usagePercent(d) / 100;
        if (sweep > 0) {
            dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, 404, 84, Graphics.ARC_CLOCKWISE, 180, 180 - sweep);
        }
        dc.setColor(INK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 364, f.small, d.label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 382, f.num, d.percentText, Graphics.TEXT_JUSTIFY_CENTER);

        hands(dc, cx, cy, d, INK, ORANGE, 9, 5);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 9);
    }

    // ---- always-on (low power) mode for AMOLED displays ------------------------------
    // Few, dim pixels on black, and the digital layout moves a little every minute.

    function sleep(dc, d, f, style) {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (style == 3) {
            hands(dc, cx, cy, d, SLEEP_GRAY, SLEEP_GRAY, 3, 3);
            return;
        }
        var dx = ((d.minute % 5) - 2) * 8;
        var dy = (((d.minute / 5) % 5) - 2) * 8;
        dc.setColor(SLEEP_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, cy - 44 + dy, f.pct, d.time, Graphics.TEXT_JUSTIFY_CENTER);
        if (d.percent != null) {
            dc.setColor(SLEEP_ORANGE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + dx, cy + 26 + dy, f.text, d.percentText, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}
