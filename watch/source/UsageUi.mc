import Toybox.Graphics;
import Toybox.Lang;

// Colours and drawing helpers shared by the glance and the full view.
//
// The palette follows Anthropic's published brand colours so the app feels familiar next to
// Claude: dark #141413, light #FAF9F5, light gray #E8E6DC, mid gray #B0AEA5, orange #D97757.
// The 7-day window uses the warm light gray rather than the brand blue (#6A9BCC), because
// orange on cream is the combination people know from the Claude apps.
// TRACK and CRITICAL are not brand colours: a dim ring track and a warning red.
// Displays with a limited palette (MIP) show the nearest colour they have.
(:glance)
module UsageUi {

    const BACKGROUND = 0x141413;
    const TEXT = 0xFAF9F5;
    const MUTED = 0xB0AEA5;
    const TRACK = 0x3A3A37;
    const FIVE_HOUR = 0xD97757;   // Claude orange
    const SEVEN_DAY = 0xE8E6DC;
    const CRITICAL = 0xD64545;

    // Each window keeps its own colour until it is nearly used up.
    const CRITICAL_PERCENT = 90;

    function windowColor(baseColor, percent) {
        if (percent >= CRITICAL_PERCENT) {
            return CRITICAL;
        }
        return baseColor;
    }

    // win is the [percent, secondsUntilReset] pair from UsageStore.window(), or null.
    function percentText(win) {
        if (win == null) {
            return "--";
        }
        return win[0].format("%d") + "%";
    }
}
