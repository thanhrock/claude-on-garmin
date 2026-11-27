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

    // The per-source snapshots in a relay response, one per computer / Claude account.
    // A relay from before multiple sources returns a single snapshot at the top level,
    // which is treated as one unnamed source.
    function sources(usage) {
        if (!(usage instanceof Lang.Dictionary)) {
            return [];
        }
        var list = usage["sources"];
        if (list instanceof Lang.Array && list.size() > 0) {
            return list;
        }
        if (usage["five_hour"] != null || usage["seven_day"] != null) {
            return [usage];
        }
        return [];
    }

    // The label a snapshot was pushed with ("PC", "MAC"), or "" for an unnamed source.
    function sourceLabel(snapshot) {
        if (!(snapshot instanceof Lang.Dictionary)) {
            return "";
        }
        var label = snapshot["source"];
        if (label instanceof Lang.String) {
            return label;
        }
        return "";
    }

    // The source whose fullest window is highest: the one worth showing in the glance.
    function busiest(usage) {
        var list = sources(usage);
        var best = null;
        var bestPeak = -1;
        for (var i = 0; i < list.size(); i++) {
            var peak = 0;
            var fiveHour = window(list[i], "five_hour");
            var sevenDay = window(list[i], "seven_day");
            if (fiveHour != null && fiveHour[0] > peak) {
                peak = fiveHour[0];
            }
            if (sevenDay != null && sevenDay[0] > peak) {
                peak = sevenDay[0];
            }
            if (peak > bestPeak) {
                bestPeak = peak;
                best = list[i];
            }
        }
        return best;
    }

    // Which source the full view was last showing.
    function page() {
        var value = Application.Storage.getValue("page");
        if (value instanceof Lang.Number) {
            return value;
        }
        return 0;
    }

    function setPage(value) {
        try {
            Application.Storage.setValue("page", value);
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
