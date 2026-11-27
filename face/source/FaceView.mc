import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// The watch face: gathers the data for one frame and hands it to the current style.
// Styles: 0 Paper, 1 Orbit, 2 Terminal, 3 Dial (the "Style" setting).
class FaceView extends WatchUi.WatchFace {

    private var _style = -1;
    private var _fonts = new FaceFonts();
    private var _asleep = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onEnterSleep() {
        _asleep = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() {
        _asleep = false;
        WatchUi.requestUpdate();
    }

    function setting(key, fallback) {
        var value = Application.Properties.getValue(key);
        return (value == null) ? fallback : value;
    }

    // Only the fonts of the current style are kept in memory.
    function loadFonts(style) {
        _fonts = new FaceFonts();
        if (style == 2) {
            _fonts.time = WatchUi.loadResource(Rez.Fonts.PixelTime);
            _fonts.pct = WatchUi.loadResource(Rez.Fonts.PixelPct);
            _fonts.text = WatchUi.loadResource(Rez.Fonts.PixelText);
            _fonts.textMid = 8;
        } else if (style == 3) {
            _fonts.num = WatchUi.loadResource(Rez.Fonts.SerifNum);
            _fonts.text = WatchUi.loadResource(Rez.Fonts.SerifText);
            _fonts.small = WatchUi.loadResource(Rez.Fonts.SerifSmall);
        } else {
            _fonts.time = WatchUi.loadResource(Rez.Fonts.SerifTime);
            _fonts.pct = WatchUi.loadResource(Rez.Fonts.SerifPct);
            _fonts.text = WatchUi.loadResource(Rez.Fonts.SerifText);
        }
        _style = style;
    }

    // The sources to choose from: the one named in the "Source" setting, or all of them.
    function candidates() {
        var sources = UsageStore.sources(UsageStore.load());
        var wanted = setting("Source", "");
        if (wanted instanceof Lang.String && wanted.length() > 0) {
            wanted = wanted.toUpper();
            for (var i = 0; i < sources.size(); i++) {
                if (UsageStore.sourceLabel(sources[i]).toUpper().equals(wanted)) {
                    return [sources[i]];
                }
            }
        }
        return sources;
    }

    // Highest percentage of one window ("five_hour" / "seven_day") across sources, or null.
    function highest(sources, key) {
        var best = null;
        for (var i = 0; i < sources.size(); i++) {
            var window = UsageStore.window(sources[i], key);
            if (window != null && (best == null || window[0] > best)) {
                best = window[0];
            }
        }
        return best;
    }

    // Fills in the usage number and its caption. Without a number, the caption says why.
    function fillUsage(d) {
        var sevenDay = (setting("Metric", 0) == 1);
        var sources = candidates();
        var percent = highest(sources, sevenDay ? "seven_day" : "five_hour");
        if (percent == null) {
            // Claude Code does not always report both windows: fall back to the other one
            // and name it in the caption.
            percent = highest(sources, sevenDay ? "five_hour" : "seven_day");
            if (percent != null) {
                d.label = sevenDay ? "5H USED" : "7D USED";
            }
        }
        if (percent != null) {
            d.percent = percent;
            d.percentText = percent.format("%d") + "%";
            return;
        }

        d.percentText = "--%";
        var url = setting("RelayUrl", "");
        var token = setting("ReadToken", "");
        var error = UsageStore.lastError();
        if (!(url instanceof Lang.String) || url.length() == 0 || !(token instanceof Lang.String) || token.length() == 0) {
            d.label = "NO RELAY SET";
        } else if (error != null) {
            d.label = "ERR " + error;
        } else {
            d.label = "WAITING";
        }
    }

    function grouped(value) {
        if (value >= 1000) {
            return (value / 1000).format("%d") + "," + (value % 1000).format("%03d");
        }
        return value.format("%d");
    }

    function collect() {
        var d = new FaceData();

        var clock = System.getClockTime();
        var hour = clock.hour;
        d.hour = hour;
        d.minute = clock.min;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        d.time = hour.format("%02d") + ":" + clock.min.format("%02d");

        // English day names, because the fonts only carry A-Z.
        var days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        var today = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        d.date = days[(today.day_of_week - 1) % 7] + " " + today.day.format("%d");

        d.battery = (System.getSystemStats().battery + 0.5).toNumber();
        d.batteryText = d.battery.format("%d") + "%";

        var activity = Activity.getActivityInfo();
        var heartRate = (activity != null) ? activity.currentHeartRate : null;
        d.heartText = (heartRate != null) ? heartRate.format("%d") + " bpm" : "-- bpm";

        var steps = ActivityMonitor.getInfo().steps;
        d.stepsText = (steps != null) ? grouped(steps) : "--";

        fillUsage(d);
        return d;
    }

    function onUpdate(dc) {
        var style = setting("Style", 0);
        if (!(style instanceof Lang.Number) || style < 0 || style > 3) {
            style = 0;
        }
        if (style != _style) {
            loadFonts(style);
        }
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        // A one-off "fetch now" event is used up once it has run; make sure polling goes on.
        FaceSchedule.ensure();

        var d = collect();
        var settings = System.getDeviceSettings();
        if (_asleep && (settings has :requiresBurnInProtection) && settings.requiresBurnInProtection) {
            FaceDraw.sleep(dc, d, _fonts, style);
        } else if (style == 1) {
            FaceDraw.orbit(dc, d, _fonts);
        } else if (style == 2) {
            FaceDraw.terminal(dc, d, _fonts);
        } else if (style == 3) {
            FaceDraw.dial(dc, d, _fonts);
        } else {
            FaceDraw.paper(dc, d, _fonts);
        }
    }
}
