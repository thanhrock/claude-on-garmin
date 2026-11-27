import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;

// One GET to the relay. The request goes through the paired phone (or Wi-Fi),
// and real devices require the relay URL to be https.
(:background)
module UsageFetcher {

    // Reported through the callback when the relay URL or read token has not been set.
    const NOT_CONFIGURED = -2;

    // callback: method(code, data) - code 200 with a Dictionary on success.
    function fetch(callback) {
        var url = Application.Properties.getValue("RelayUrl") as Lang.String?;
        var token = Application.Properties.getValue("ReadToken") as Lang.String?;
        if (url == null || token == null || url.length() == 0 || token.length() == 0) {
            callback.invoke(NOT_CONFIGURED, null);
            return;
        }
        // A URL typed with a trailing slash would otherwise request "//v1/usage".
        while (url.length() > 1 && url.substring(url.length() - 1, url.length()).equals("/")) {
            url = url.substring(0, url.length() - 1);
        }
        Communications.makeWebRequest(
            url + "/v1/usage",
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => { "Authorization" => "Bearer " + token },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            callback
        );
    }
}
