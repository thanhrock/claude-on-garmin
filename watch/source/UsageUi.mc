import Toybox.Graphics;
import Toybox.Lang;

// Drawing helpers shared by the glance and the full view.
(:glance)
module UsageUi {

    function levelColor(percent) {
        if (percent >= 90) {
            return Graphics.COLOR_RED;
        }
        if (percent >= 70) {
            return Graphics.COLOR_YELLOW;
        }
        return Graphics.COLOR_GREEN;
    }

    // win is the [percent, secondsUntilReset] pair from UsageStore.window(), or null.
    function percentText(win) {
        if (win == null) {
            return "--";
        }
        return win[0].format("%d") + "%";
    }
}
