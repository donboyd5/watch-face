import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Background task: turns the coordinates of the weather reading into a town
// name by asking BigDataCloud's free reverse-geocoding service (through the
// phone's connection). It runs once per request from the face, not on a timer.
(:background)
class PlaceService extends System.ServiceDelegate {

    private var _lat as Float = 0.0;
    private var _lon as Float = 0.0;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var want = Storage.getValue("want");
        if (!(want instanceof Array) || want.size() != 2) {
            Background.exit(null);
            return;
        }
        _lat = want[0] as Float;
        _lon = want[1] as Float;
        Communications.makeWebRequest(
            "https://api.bigdatacloud.net/data/reverse-geocode-client",
            {"latitude" => _lat, "longitude" => _lon, "localityLanguage" => "en"},
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse));
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        if (code != 200 || !(data instanceof Dictionary)) {
            Background.exit(null);
            return;
        }
        var name = data["city"];
        if (!(name instanceof String) || name.length() == 0) {
            name = data["locality"];
        }
        Background.exit({
            "name" => name instanceof String ? tidy(name) : "",
            "lat" => _lat,
            "lon" => _lon
        });
    }

    // "City of Montpelier" -> "Montpelier"; capped to keep the reply small.
    private function tidy(name as String) as String {
        var prefixes = ["City of ", "Town of ", "Village of ", "Township of "];
        for (var i = 0; i < prefixes.size(); i++) {
            var prefix = prefixes[i];
            if (name.find(prefix) == 0) {
                name = name.substring(prefix.length(), name.length()) as String;
                break;
            }
        }
        if (name.length() > 24) {
            name = name.substring(0, 24) as String;
        }
        return name;
    }
}
