import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// A clean digital face: date, large time, and a row of heart rate / steps /
// battery, with a battery ring around the bezel. All positions are fractions
// of the screen size, so the layout scales to other round displays.
class DigitalBasicView extends WatchUi.WatchFace {

    private const COLOR_ACCENT = 0x00C8FF;
    private const COLOR_LABEL = 0x8A8A8A;
    private const COLOR_RING_BG = 0x2A2A2A;
    private const COLOR_AOD = 0xAAAAAA;

    private var _asleep as Boolean = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setAntiAlias(true);

        var clock = System.getClockTime();

        if (_asleep) {
            drawAlwaysOn(dc, cx, cy, clock);
            return;
        }

        var stats = System.getSystemStats();
        drawBatteryRing(dc, cx, cy, stats.battery);

        // Date
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dateText = Lang.format("$1$ $2$ $3$", [today.day_of_week, today.month, today.day]).toUpper();
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.20, Graphics.FONT_SMALL, dateText,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Time, with small seconds to its right. The pair is centred together.
        // onUpdate runs once a second only while the watch is awake, so the
        // seconds cost nothing in always-on mode (where they are not drawn).
        var time = timeText(clock);
        var secs = clock.sec.format("%02d");
        var timeW = dc.getTextWidthInPixels(time, Graphics.FONT_NUMBER_THAI_HOT);
        var secW = dc.getTextWidthInPixels(secs, Graphics.FONT_TINY);
        var gap = 6;
        var left = cx - (timeW + gap + secW) / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left, h * 0.45, Graphics.FONT_NUMBER_THAI_HOT, time,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + timeW + gap, h * 0.50, Graphics.FONT_TINY, secs,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Data row
        var hr = heartRate();
        var steps = ActivityMonitor.getInfo().steps;
        drawField(dc, w * 0.27, h, "HR", hr != null ? hr.toString() : "--");
        drawField(dc, cx, h, "STEPS", steps != null ? steps.toString() : "--");
        drawField(dc, w * 0.73, h, "BATT", stats.battery.format("%d") + "%");

        // Compass probe: watch faces are not given the compass sensor, but the
        // activity info sometimes carries a heading. Shows "--" when it doesn't.
        dc.setColor(COLOR_LABEL, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.87, Graphics.FONT_XTINY, headingText(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // e.g. "NE 47°", or "HDG --" when the watch gives a watch face no heading.
    private function headingText() as String {
        var info = Activity.getActivityInfo();
        if (info != null) {
            var heading = info.currentHeading;
            if (heading != null) {
                var deg = Math.round(Math.toDegrees(heading)).toNumber();
                deg = ((deg % 360) + 360) % 360;
                var points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
                var point = points[((deg + 22) / 45) % 8];
                return point + " " + deg + "°";
            }
        }
        return "HDG --";
    }

    // Always-on display: time only, dimmed, and nudged a few pixels each
    // minute so no pixel stays lit long enough to burn in.
    private function drawAlwaysOn(dc as Dc, cx as Number, cy as Number, clock as System.ClockTime) as Void {
        var dx = ((clock.min % 5) - 2) * 4;
        var dy = (((clock.min / 5) % 5) - 2) * 4;
        dc.setColor(COLOR_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, cy + dy, Graphics.FONT_NUMBER_HOT, timeText(clock),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawField(dc as Dc, x as Numeric, h as Number, label as String, value as String) as Void {
        dc.setColor(COLOR_LABEL, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, h * 0.68, Graphics.FONT_XTINY, label,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, h * 0.76, Graphics.FONT_SMALL, value,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Ring starts at 12 o'clock and runs clockwise in proportion to charge.
    private function drawBatteryRing(dc as Dc, cx as Number, cy as Number, battery as Float) as Void {
        var penWidth = 8;
        var radius = cx - penWidth / 2 - 2;
        dc.setPenWidth(penWidth);
        dc.setColor(COLOR_RING_BG, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, radius);

        var color = COLOR_ACCENT;
        if (battery <= 10) {
            color = Graphics.COLOR_RED;
        } else if (battery <= 20) {
            color = Graphics.COLOR_ORANGE;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var sweep = (battery * 3.6).toNumber();
        if (sweep >= 360) {
            dc.drawCircle(cx, cy, radius);
        } else if (sweep > 0) {
            dc.drawArc(cx, cy, radius, Graphics.ARC_CLOCKWISE, 90, 90 - sweep);
        }
        dc.setPenWidth(1);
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

    // Live reading if there is one, otherwise the most recent logged sample.
    private function heartRate() as Number? {
        var info = Activity.getActivityInfo();
        if (info != null) {
            var live = info.currentHeartRate;
            if (live != null) {
                return live;
            }
        }
        var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
        if (sample != null) {
            var logged = sample.heartRate;
            if (logged != null && logged != ActivityMonitor.INVALID_HR_SAMPLE) {
                return logged;
            }
        }
        return null;
    }

    function onEnterSleep() as Void {
        _asleep = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _asleep = false;
        WatchUi.requestUpdate();
    }
}
