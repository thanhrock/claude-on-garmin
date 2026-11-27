import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// On-watch style picker, opened from the watch face's settings entry.
class StyleMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => "Style" });
        var names = ["Paper", "Orbit", "Terminal", "Dial"];
        for (var i = 0; i < names.size(); i++) {
            addItem(new WatchUi.MenuItem(names[i], null, i, null));
        }
    }
}

class StyleMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        Application.Properties.setValue("Style", item.getId());
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
