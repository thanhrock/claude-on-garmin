import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Entry point. Runs in three contexts: the full app, the glance, and the
// background service that polls the relay every 5 minutes.
(:background)
class ClaudeUsageApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        registerBackground();
        var view = new UsageView();
        return [view, new UsageDelegate(view)];
    }

    (:glance)
    function getGlanceView() {
        registerBackground();
        return [new UsageGlanceView()];
    }

    function getServiceDelegate() {
        return [new UsageServiceDelegate()];
    }

    // Receives what the background service passed to Background.exit().
    function onBackgroundData(data) {
        UsageStore.save(data);
        WatchUi.requestUpdate();
    }

    // Called when the relay URL or token is edited in Garmin Connect: drop the stale error.
    function onSettingsChanged() {
        UsageStore.clearError();
        WatchUi.requestUpdate();
    }

    // 5 minutes is the shortest interval Connect IQ allows.
    function registerBackground() {
        try {
            Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        } catch (e) {
        }
    }
}
