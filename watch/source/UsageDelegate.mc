import Toybox.Lang;
import Toybox.WatchUi;

// Select/Start (or a tap on touch devices) refreshes the data.
class UsageDelegate extends WatchUi.BehaviorDelegate {

    private var _view;

    function initialize(view) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() {
        _view.refresh();
        return true;
    }
}
