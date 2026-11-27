import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Entry point of the watch face. A watch face cannot call the network itself, so the
// background service (shared with the widget) polls the relay.
(:background)
class UsageFaceApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        FaceSchedule.fetchSoon();
        return [new FaceView()];
    }

    function getServiceDelegate() {
        return [new UsageServiceDelegate()];
    }

    // Receives what the background service passed to Background.exit().
    function onBackgroundData(data) {
        UsageStore.save(data);
        FaceSchedule.every5Minutes();
        WatchUi.requestUpdate();
    }

    // The relay URL, token or source was edited: drop the old error and try right away.
    function onSettingsChanged() {
        UsageStore.clearError();
        FaceSchedule.fetchSoon();
        WatchUi.requestUpdate();
    }

    // On-watch settings: pick one of the four styles without the phone.
    function getSettingsView() {
        return [new StyleMenu(), new StyleMenuDelegate()];
    }
}

// When the background service runs. Connect IQ allows one run per 5 minutes.
module FaceSchedule {

    const INTERVAL = 300;

    // Runs the service now if 5 minutes have passed since its last run, else on schedule.
    function fetchSoon() {
        try {
            var last = Background.getLastTemporalEventTime();
            if (last == null || Time.now().value() - last.value() >= INTERVAL) {
                Background.registerForTemporalEvent(Time.now());
            } else {
                every5Minutes();
            }
        } catch (e) {
        }
    }

    function every5Minutes() {
        try {
            Background.registerForTemporalEvent(new Time.Duration(INTERVAL));
        } catch (e) {
        }
    }

    // Called on every screen update: if nothing is registered (a one-off run ended without
    // delivering data, for example with the phone out of range), start polling again.
    function ensure() {
        try {
            if (Background.getTemporalEventRegisteredTime() == null) {
                every5Minutes();
            }
        } catch (e) {
        }
    }
}
