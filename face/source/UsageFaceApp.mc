import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Entry point of the watch face. A watch face cannot call the network itself, so the
// background service (shared with the widget) polls the relay every 5 minutes.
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
        registerBackground();
        return [new FaceView()];
    }

    function getServiceDelegate() {
        return [new UsageServiceDelegate()];
    }

    // Receives what the background service passed to Background.exit().
    function onBackgroundData(data) {
        UsageStore.save(data);
        WatchUi.requestUpdate();
    }

    function onSettingsChanged() {
        UsageStore.clearError();
        WatchUi.requestUpdate();
    }

    // On-watch settings: pick one of the four styles without the phone.
    function getSettingsView() {
        return [new StyleMenu(), new StyleMenuDelegate()];
    }

    // 5 minutes is the shortest interval Connect IQ allows.
    function registerBackground() {
        try {
            Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        } catch (e) {
        }
    }
}
