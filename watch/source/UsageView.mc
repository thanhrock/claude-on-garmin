import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Full view: outer ring = 5-hour window, inner ring = 7-day window.
// Fetches on open; press Select/Start to fetch again.
class UsageView extends WatchUi.View {

    private var _timer as Timer.Timer;
    private var _loading as Lang.Boolean = false;

    function initialize() {
        View.initialize();
        _timer = new Timer.Timer();
    }

    function onShow() {
        refresh();
        // Keeps the reset countdowns moving while the view is open.
        _timer.start(method(:onTick), 30000, true);
    }

    function onHide() {
        _timer.stop();
    }

    function onTick() as Void {
        WatchUi.requestUpdate();
    }

    function refresh() {
        if (_loading) {
            return;
        }
        _loading = true;
        UsageFetcher.fetch(method(:onResponse));
        WatchUi.requestUpdate();
    }

    function onResponse(code, data) as Void {
        _loading = false;
        if (code == 200 && data instanceof Lang.Dictionary) {
            UsageStore.save(data);
        } else {
            UsageStore.save({ "err" => code });
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        dc.setColor(UsageUi.TEXT, UsageUi.BACKGROUND);
        dc.clear();

        var usage = UsageStore.load();
        var fiveHour = UsageStore.window(usage, "five_hour");
        var sevenDay = UsageStore.window(usage, "seven_day");

        var size = (w < h) ? w : h;
        var pen = size / 26;
        if (pen < 4) {
            pen = 4;
        }
        var outerRadius = size / 2 - pen;
        var innerRadius = outerRadius - pen * 2;
        drawRing(dc, cx, cy, outerRadius, pen, fiveHour, UsageUi.FIVE_HOUR);
        drawRing(dc, cx, cy, innerRadius, pen, sevenDay, UsageUi.SEVEN_DAY);

        var small = Graphics.FONT_XTINY;
        var medium = Graphics.FONT_SMALL;
        var large = Graphics.FONT_LARGE;
        var smallHeight = dc.getFontHeight(small);
        var mediumHeight = dc.getFontHeight(medium);
        var largeHeight = dc.getFontHeight(large);
        var center = Graphics.TEXT_JUSTIFY_CENTER;

        if (fiveHour == null && sevenDay == null) {
            dc.setColor(UsageUi.TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy - mediumHeight, medium, _loading ? "Loading..." : "No data", center);
            dc.setColor(UsageUi.MUTED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + 2, small, statusText(usage), center);
            return;
        }

        var y = cy - (smallHeight * 3 + largeHeight + mediumHeight) / 2;

        dc.setColor(UsageUi.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, small, "5H SESSION", center);
        y += smallHeight;

        dc.setColor(fiveHour == null ? UsageUi.MUTED : UsageUi.windowColor(UsageUi.FIVE_HOUR, fiveHour[0]), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, large, UsageUi.percentText(fiveHour), center);
        y += largeHeight;

        dc.setColor(UsageUi.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, small, resetText(fiveHour), center);
        y += smallHeight;

        dc.setColor(sevenDay == null ? UsageUi.MUTED : UsageUi.windowColor(UsageUi.SEVEN_DAY, sevenDay[0]), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, medium, "7D " + UsageUi.percentText(sevenDay) + "  " + resetText(sevenDay), center);
        y += mediumHeight;

        dc.setColor(UsageUi.MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, small, statusText(usage), center);
    }

    function resetText(win) {
        if (win == null || win[1] == null) {
            return "";
        }
        return "reset " + UsageStore.formatDuration(win[1]);
    }

    // Bottom line: how old the data is, or why there is none.
    function statusText(usage) {
        if (_loading) {
            return "updating...";
        }
        var err = UsageStore.lastError();
        if (err != null) {
            if (err == UsageFetcher.NOT_CONFIGURED) {
                return "set up in phone app";
            }
            return "error " + err;
        }
        var age = UsageStore.age(usage);
        if (age == null) {
            return "open Claude Code";
        }
        if (age < 60) {
            return "just now";
        }
        return UsageStore.formatDuration(age) + " ago";
    }

    function drawRing(dc, cx, cy, radius, pen, win, baseColor) {
        dc.setPenWidth(pen);
        dc.setColor(UsageUi.TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, radius);
        if (win == null) {
            return;
        }
        var percent = win[0];
        if (percent <= 0) {
            return;
        }
        dc.setColor(UsageUi.windowColor(baseColor, percent), Graphics.COLOR_TRANSPARENT);
        if (percent >= 100) {
            dc.drawCircle(cx, cy, radius);
            return;
        }
        // Clockwise from 12 o'clock (90 degrees in Connect IQ's angle system).
        var sweep = percent * 360 / 100;
        if (sweep < 2) {
            sweep = 2;
        }
        var endDegree = (90 - sweep + 360) % 360;
        dc.drawArc(cx, cy, radius, Graphics.ARC_CLOCKWISE, 90, endDegree);
    }
}
