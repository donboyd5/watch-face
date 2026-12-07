import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Runs in two contexts: the watch face itself, and a short-lived background
// task (PlaceService) that the watch starts when the face asks for a place
// name lookup.
(:background)
class BearingsApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        return [ new BearingsView() ];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new PlaceService() ];
    }

    // The background task hands back {"name", "lat", "lon"}; keep it so the
    // face can show the name and need not ask again for the same spot.
    function onBackgroundData(data as Application.PersistableType) as Void {
        if (data instanceof Dictionary) {
            Storage.setValue("place", data as Dictionary<Storage.KeyType, Storage.ValueType>);
            WatchUi.requestUpdate();
        }
    }
}
