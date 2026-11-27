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

    // The snapshot to show: the source named in the "Source" setting, or else the one
    // closest to a limit.
    function pickSnapshot() {
        var usage = UsageStore.load();
        var wanted = setting("Source", "");
        if (wanted instanceof Lang.String && wanted.length() > 0) {
            wanted = wanted.toUpper();
            var sources = UsageStore.sources(usage);
            for (var i = 0; i < sources.size(); i++) {
                if (UsageStore.sourceLabel(sources[i]).toUpper().equals(wanted)) {
                    return sources[i];
                }
            }
        }
        return UsageStore.busiest(usage);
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

        var key = (setting("Metric", 0) == 1) ? "seven_day" : "five_hour";
        var window = UsageStore.window(pickSnapshot(), key);
        if (window != null) {
            d.percent = window[0];
            d.percentText = window[0].format("%d") + "%";
        } else {
            d.percentText = "--%";
        }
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
