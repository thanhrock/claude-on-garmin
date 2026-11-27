import Toybox.Application;
import Toybox.Lang;
import Toybox.Time;

// Persists the last snapshot from the relay and turns it into display values.
//
// Snapshot shape (see relay/worker.js):
//   { "updated_at": 1764200000,
//     "five_hour": { "pct": 23.5, "resets_at": 1764210000 },
//     "seven_day": { "pct": 41.2, "resets_at": 1764700000 } }
// A failed fetch is saved as { "err": <code> } and keeps the previous snapshot.
(:background)
module UsageStore {

    function save(data) {
        if (!(data instanceof Lang.Dictionary)) {
            return;
        }
        try {
            if (data.hasKey("err")) {
                Application.Storage.setValue("err", data["err"]);
            } else {
                Application.Storage.setValue("usage", data);
                Application.Storage.deleteValue("err");
            }
        } catch (e) {
        }
    }

    function load() {
        return Application.Storage.getValue("usage");
    }

    function lastError() {
        return Application.Storage.getValue("err");
    }

    function clearError() {
        try {
            Application.Storage.deleteValue("err");
        } catch (e) {
        }
    }

    // Returns [percent, secondsUntilReset or null], or null when the window is unknown.
    // Once resets_at has passed the window has rolled over, so usage is 0 until new data arrives.
    function window(usage, key) {
        if (!(usage instanceof Lang.Dictionary)) {
            return null;
        }
        var w = usage[key];
        if (!(w instanceof Lang.Dictionary)) {
            return null;
        }
        var pct = w["pct"];
        if (pct == null) {
            return null;
        }
        var percent = (pct + 0.5).toNumber();
        var resets = w["resets_at"];
        if (resets == null) {
            return [percent, null];
        }
        var remaining = (resets - Time.now().value()).toNumber();
        if (remaining <= 0) {
            return [0, null];
        }
        return [percent, remaining];
    }

    // Seconds since the PC last saw this data, or null.
    function age(usage) {
        if (!(usage instanceof Lang.Dictionary)) {
            return null;
        }
        var updated = usage["updated_at"];
        if (updated == null) {
            return null;
        }
        var secs = (Time.now().value() - updated).toNumber();
        return secs < 0 ? 0 : secs;
    }

    function formatDuration(secs) {
        if (secs == null) {
            return "--";
        }
        var m = secs / 60;
        if (m >= 1440) {
            return (m / 1440).format("%d") + "d " + ((m % 1440) / 60).format("%d") + "h";
        }
        if (m >= 60) {
            return (m / 60).format("%d") + "h " + (m % 60).format("%02d") + "m";
        }
        return m.format("%d") + "m";
    }
}
