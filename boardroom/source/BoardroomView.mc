import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// A quiet face for meetings: white time in a thin typeface, with the date,
// temperature and battery in grey. No colour and nothing that moves.
// Positions are in pixels for the 466 x 466 fenix 9 Pro 51mm.
class BoardroomView extends WatchUi.WatchFace {

    private const COLOR_TIME = 0xFFFFFF;
    private const COLOR_TEXT = 0xA0A0A0;
    private const COLOR_RULE = 0x4A4A4A;
    private const COLOR_AOD = 0x9A9A9A;

    // The label and value fonts carry extra space after every character.
    // Half of it is added back so that centred text is truly centred.
    private const LABEL_NUDGE = 2;
    private const VALUE_NUDGE = 1;

    private var _timeFont as FontResource?;
    private var _labelFont as FontResource?;
    private var _valueFont as FontResource?;

    private var _asleep as Boolean = false;
    private var _cachedMinute as Number = -1;
    private var _date as String = "";
    private var _temperature as String = "--°";

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        _timeFont = WatchUi.loadResource(Rez.Fonts.Time) as FontResource;
        _labelFont = WatchUi.loadResource(Rez.Fonts.Label) as FontResource;
        _valueFont = WatchUi.loadResource(Rez.Fonts.Value) as FontResource;
    }

    function onUpdate(dc as Dc) as Void {
        var cx = dc.getWidth() / 2;
        var centre = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setAntiAlias(true);

        var timeFont = _timeFont;
        var labelFont = _labelFont;
        var valueFont = _valueFont;
        if (timeFont == null || labelFont == null || valueFont == null) {
            return;
        }

        var clock = System.getClockTime();

        if (_asleep) {
            // Always-on display: the time alone, dimmed, and moved a few
            // pixels each minute so no pixel stays lit long enough to burn in.
            var dx = ((clock.min % 5) - 2) * 4;
            var dy = (((clock.min / 5) % 5) - 2) * 4;
            dc.setColor(COLOR_AOD, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + dx, 233 + dy, timeFont, timeText(clock), centre);
            return;
        }

        if (clock.min != _cachedMinute) {
            _cachedMinute = clock.min;
            refreshSlowData();
        }

        dc.setColor(COLOR_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + LABEL_NUDGE, 118, labelFont, _date, centre);

        dc.setColor(COLOR_TIME, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 216, timeFont, timeText(clock), centre);

        dc.setColor(COLOR_RULE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx - 62, 306, cx + 62, 306);

        var battery = System.getSystemStats().battery.format("%d") + "%";
        dc.setColor(COLOR_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx - 66 + VALUE_NUDGE, 348, valueFont, _temperature, centre);
        dc.drawText(cx + 66 + VALUE_NUDGE, 348, valueFont, battery, centre);
    }

    // Things that change slowly are worked out once a minute.
    private function refreshSlowData() as Void {
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        _date = Lang.format("$1$ $2$ $3$", [today.day_of_week, today.day, today.month]).toUpper();

        _temperature = "--°";
        var conditions = Weather.getCurrentConditions();
        if (conditions != null) {
            var celsius = conditions.temperature;
            if (celsius != null) {
                var value = celsius.toFloat();
                if (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE) {
                    value = value * 9.0 / 5.0 + 32.0;
                }
                _temperature = Math.round(value).format("%d") + "°";
            }
        }
    }

    private function timeText(clock as System.ClockTime) as String {
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        return Lang.format("$1$:$2$", [hour, clock.min.format("%02d")]);
    }

    function onExitSleep() as Void {
        _asleep = false;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        _asleep = true;
        WatchUi.requestUpdate();
    }
}
