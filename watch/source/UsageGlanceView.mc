import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Glance: one text line ("5h 24%   7d 41%") over two thin bars.
// It only reads stored data; the background service keeps it fresh.
(:glance)
class UsageGlanceView extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        // With several sources, the glance shows the one that is closest to a limit.
        var snapshot = UsageStore.busiest(UsageStore.load());
        var fiveHour = UsageStore.window(snapshot, "five_hour");
        var sevenDay = UsageStore.window(snapshot, "seven_day");

        var font = Graphics.FONT_GLANCE;
        var fontHeight = dc.getFontHeight(font);
        var barHeight = h / 10;
        if (barHeight < 3) {
            barHeight = 3;
        }
        var gap = 3;
        var top = (h - fontHeight - 2 * (barHeight + gap)) / 2;
        if (top < 0) {
            top = 0;
        }

        var text = "No data yet";
        if (fiveHour != null || sevenDay != null) {
            text = "5h " + UsageUi.percentText(fiveHour) + "   7d " + UsageUi.percentText(sevenDay);
            var label = UsageStore.sourceLabel(snapshot);
            if (label.length() > 0) {
                text = label + "  " + text;
            }
        }
        dc.setColor(UsageUi.TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, top, font, text, Graphics.TEXT_JUSTIFY_LEFT);

        var y = top + fontHeight + gap;
        drawBar(dc, y, w, barHeight, fiveHour, UsageUi.FIVE_HOUR);
        drawBar(dc, y + barHeight + gap, w, barHeight, sevenDay, UsageUi.SEVEN_DAY);
    }

    function drawBar(dc, y, width, height, win, baseColor) {
        dc.setColor(UsageUi.TRACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, y, width, height);
        if (win == null) {
            return;
        }
        var percent = win[0];
        if (percent > 100) {
            percent = 100;
        }
        if (percent <= 0) {
            return;
        }
        dc.setColor(UsageUi.windowColor(baseColor, percent), Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, y, width * percent / 100, height);
    }
}
