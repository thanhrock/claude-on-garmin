import Toybox.Lang;
import Toybox.WatchUi;

// Select/Start (or a tap on touch devices) refreshes the data.
// Down / Up (or a swipe) moves between sources when there is more than one.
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

    function onNextPage() {
        _view.changePage(1);
        return true;
    }

    function onPreviousPage() {
        _view.changePage(-1);
        return true;
    }
}
