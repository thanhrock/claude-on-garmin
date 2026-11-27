import Toybox.Background;
import Toybox.Lang;
import Toybox.System;

// Background service: wakes every 5 minutes, fetches the snapshot and hands it
// to the app through Background.exit() (received in onBackgroundData).
(:background)
class UsageServiceDelegate extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() {
        UsageFetcher.fetch(method(:onResponse));
    }

    function onResponse(code, data) as Void {
        if (code == 200 && data instanceof Lang.Dictionary) {
            Background.exit(data);
        } else {
            Background.exit({ "err" => code });
        }
    }
}
