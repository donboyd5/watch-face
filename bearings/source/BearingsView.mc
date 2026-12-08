import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// A data-rich face laid out for the 466x466 round AMOLED display:
//
//          sunrise   (gap)   sunset
//    date                         condition
//    TIME                              temp
//                                     place
//    floors    heart rate           battery
//    steps   [ 7-day bars ]            goal
//               altitude
//   \_________ steps-to-goal arc _________/
//
// A dot travels round the bezel once a minute to mark the seconds.
// The gap at top centre is where the watch itself draws a green stopwatch
// icon whenever a stopwatch or timer is running.
// Coordinates are pixels on the 466x466 screen.
class BearingsView extends WatchUi.WatchFace {

    private const COLOR_ACCENT = 0x00C8FF;
    private const COLOR_DIM = 0x8A8A8A;
    private const COLOR_TRACK = 0x2A2A2A;
    private const COLOR_SUN = 0xFFAA00;
    private const COLOR_HEART = 0xFF3030;
    private const COLOR_GOOD = 0x00D060;
    private const COLOR_BAR = 0x3399FF;
    private const COLOR_BAR_MISSED = 0x1F4F80;
    private const COLOR_AOD = 0xAAAAAA;
    private const COLOR_GRID = 0x3A3A3A;
    private const COLOR_GOAL_TICK = 0xC8C8C8;

    private const LEFT = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
    private const RIGHT = Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER;
    private const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    private var _asleep as Boolean = false;
    private var _scaleFont as Graphics.VectorFont?;   // small type for the step chart's scale

    // Slow-changing data, refreshed once a minute rather than every second.
    private var _cachedMinute as Number = -1;
    private var _sunrise as String = "--";
    private var _sunset as String = "--";
    private var _condition as String = "";
    private var _temperature as String = "--";
    private var _place as String = "";
    private var _altitude as String = "--";
    private var _lookupAsked as Number = 0;   // when a place lookup was last requested
    private var _pastSteps as Array<Number> = [] as Array<Number>;   // oldest first
    private var _pastGoals as Array<Number> = [] as Array<Number>;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        // Smaller than the smallest built-in font, so the scale stays quiet.
        _scaleFont = Graphics.getVectorFont({ :face => ["RobotoCondensedRegular", "RobotoRegular"], :size => 22 });
    }

    function onUpdate(dc as Dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var clock = System.getClockTime();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setAntiAlias(true);

        if (_asleep) {
            drawAlwaysOn(dc, cx, cy, clock);
            return;
        }

        if (clock.min != _cachedMinute) {
            refreshSlowData();
            _cachedMinute = clock.min;
        }

        var monitor = ActivityMonitor.getInfo();
        var steps = monitor.steps != null ? monitor.steps as Number : 0;
        var goal = monitor.stepGoal != null ? monitor.stepGoal as Number : 0;

        drawSecondsDot(dc, cx, cy, clock.sec);
        drawStepsArc(dc, cx, cy, steps, goal);

        // Sunrise and sunset, either side of the gap kept clear for the
        // watch's own stopwatch icon (roughly x 205-261).
        var gapLeft = 201;
        var gapRight = 265;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gapLeft, 62, Graphics.FONT_XTINY, _sunrise, RIGHT);
        dc.drawText(gapRight, 62, Graphics.FONT_XTINY, _sunset, LEFT);
        drawSun(dc, gapLeft - dc.getTextWidthInPixels(_sunrise, Graphics.FONT_XTINY) - 18, 62, true);
        drawSun(dc, gapRight + dc.getTextWidthInPixels(_sunset, Graphics.FONT_XTINY) + 18, 62, false);

        // Date and time
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        var dateText = Lang.format("$1$, $2$ $3$", [today.day_of_week, today.day, today.month]);
        dc.drawText(62, 112, Graphics.FONT_TINY, dateText, LEFT);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(300, 190, Graphics.FONT_NUMBER_HOT, timeText(clock), RIGHT);

        // Weather column
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(432, 130, Graphics.FONT_XTINY, _condition, RIGHT);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(448, 184, Graphics.FONT_LARGE, _temperature, RIGHT);
        dc.setColor(COLOR_DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(448, 232, Graphics.FONT_XTINY, fitted(dc, _place, 146), RIGHT);

        // Floors, heart rate, battery
        var floors = monitor.floorsClimbed;
        var hr = heartRate();
        drawStairs(dc, 52, 282);
        drawHeart(dc, 178, 280);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(86, 282, Graphics.FONT_TINY, floors != null ? floors.toString() : "--", LEFT);
        dc.drawText(200, 282, Graphics.FONT_TINY, hr != null ? hr.toString() : "--", LEFT);
        var battery = System.getSystemStats().battery;
        dc.drawText(394, 282, Graphics.FONT_TINY, battery.format("%d") + "%", RIGHT);
        drawBattery(dc, 402, 282, battery);

        // Steps, 7-day history, goal
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(112, 332, Graphics.FONT_TINY, steps.toString(), CENTER);
        dc.setColor(COLOR_DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(356, 332, Graphics.FONT_TINY, goal > 0 ? goal.toString() : "--", CENTER);
        drawStepBars(dc, cx, 392, steps, goal);

        // Altitude, with a small mountain beside it
        var altW = dc.getTextWidthInPixels(_altitude, Graphics.FONT_XTINY);
        var altX = cx - (altW + 30) / 2;
        drawMountain(dc, altX + 12, 420);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(altX + 30, 420, Graphics.FONT_XTINY, _altitude, LEFT);
    }

    // Always-on display: time and date only, dimmed, and nudged a few pixels
    // each minute so no pixel stays lit long enough to burn in.
    private function drawAlwaysOn(dc as Dc, cx as Number, cy as Number, clock as System.ClockTime) as Void {
        var dx = ((clock.min % 5) - 2) * 4;
        var dy = (((clock.min / 5) % 5) - 2) * 4;
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        dc.setColor(COLOR_DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, cy - 80 + dy, Graphics.FONT_TINY,
            Lang.format("$1$, $2$ $3$", [today.day_of_week, today.day, today.month]), CENTER);
        dc.setColor(COLOR_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, cy + dy, Graphics.FONT_NUMBER_HOT, timeText(clock), CENTER);
    }

    // ---- slow data ---------------------------------------------------------

    private function refreshSlowData() as Void {
        var location = null as Position.Location?;
        var conditions = Weather.getCurrentConditions();
        if (conditions != null) {
            var code = conditions.condition;
            _condition = code != null ? conditionName(code) : "";

            var celsius = conditions.temperature;
            if (celsius != null) {
                if (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE) {
                    _temperature = Math.round(celsius * 9.0 / 5.0 + 32).format("%d") + "°F";
                } else {
                    _temperature = celsius.format("%d") + "°C";
                }
            }

            // Where the reading was taken: the place name if the watch supplies
            // one, otherwise a looked-up town name, otherwise the coordinates.
            location = conditions.observationLocationPosition;
            var name = conditions.observationLocationName;
            if (name != null && name.length() > 0) {
                var comma = name.find(",");
                if (comma != null) {
                    name = name.substring(0, comma) as String;
                }
                _place = name;
            } else if (location != null) {
                _place = placeFor(location);
            } else {
                _place = "no location";
            }
        }

        if (location == null) {
            var activity = Activity.getActivityInfo();
            if (activity != null) {
                location = activity.currentLocation;
            }
        }
        if (location != null) {
            var now = Time.now();
            _sunrise = momentText(Weather.getSunrise(location, now));
            _sunset = momentText(Weather.getSunset(location, now));
        }

        // Altitude: the barometer's latest logged reading (a few minutes old at
        // most), falling back to the activity value.
        var meters = null as Float?;
        var sample = SensorHistory.getElevationHistory(
            {:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}).next();
        if (sample != null) {
            var data = sample.data;
            if (data != null) {
                meters = data.toFloat();
            }
        }
        if (meters == null) {
            var activity = Activity.getActivityInfo();
            if (activity != null) {
                meters = activity.altitude;
            }
        }
        if (meters != null) {
            if (System.getDeviceSettings().elevationUnits == System.UNIT_STATUTE) {
                _altitude = Math.round(meters * 3.28084).format("%d") + " ft";
            } else {
                _altitude = Math.round(meters).format("%d") + " m";
            }
        }

        // Up to six previous days, oldest first; today is added when drawing.
        var history = ActivityMonitor.getHistory();
        var count = history.size() < 6 ? history.size() : 6;
        var pastSteps = [] as Array<Number>;
        var pastGoals = [] as Array<Number>;
        for (var i = count - 1; i >= 0; i--) {
            var day = history[i];
            pastSteps.add(day.steps != null ? day.steps as Number : 0);
            pastGoals.add(day.stepGoal != null ? day.stepGoal as Number : 0);
        }
        _pastSteps = pastSteps;
        _pastGoals = pastGoals;
    }

    // The saved town name if we have one for this spot; otherwise the
    // coordinates, after asking the background task to look the name up.
    private function placeFor(location as Position.Location) as String {
        var degrees = location.toDegrees();
        // Two decimals (about a kilometre) is plenty to name a town.
        var lat = (Math.round(degrees[0] * 100) / 100).toFloat();
        var lon = (Math.round(degrees[1] * 100) / 100).toFloat();
        var coordinates = lat.format("%.1f") + ", " + lon.format("%.1f");

        var saved = Storage.getValue("place");
        if (saved instanceof Dictionary) {
            var savedLat = saved["lat"];
            var savedLon = saved["lon"];
            var savedName = saved["name"];
            if (savedLat instanceof Float && savedLon instanceof Float && savedName instanceof String
                    && (savedLat - lat).abs() < 0.05 && (savedLon - lon).abs() < 0.05) {
                // Same spot as the last lookup (an empty name means the
                // service had none, so don't keep asking).
                return savedName.length() > 0 ? savedName : coordinates;
            }
        }
        requestPlaceLookup(lat, lon);
        return coordinates;
    }

    // Ask the watch to run the background lookup. Retried at most every
    // 15 minutes, and only while the phone is connected.
    private function requestPlaceLookup(lat as Float, lon as Float) as Void {
        var now = Time.now();
        if (now.value() - _lookupAsked < 900 || !System.getDeviceSettings().phoneConnected) {
            return;
        }
        _lookupAsked = now.value();
        Storage.setValue("want", [lat, lon]);

        // The watch allows one background run per five minutes.
        var when = now;
        var last = Background.getLastTemporalEventTime();
        if (last != null) {
            var earliest = last.add(new Time.Duration(300));
            if (earliest.greaterThan(when)) {
                when = earliest;
            }
        }
        try {
            Background.registerForTemporalEvent(when);
        } catch (e) {
            // Too soon after the last background run; retried in 15 minutes.
        }
    }

    // Trim text from the right until it fits the given width.
    private function fitted(dc as Dc, text as String, maxWidth as Number) as String {
        while (text.length() > 1 && dc.getTextWidthInPixels(text, Graphics.FONT_XTINY) > maxWidth) {
            text = text.substring(0, text.length() - 1) as String;
        }
        return text;
    }

    // ---- drawing -----------------------------------------------------------

    private function drawSecondsDot(dc as Dc, cx as Number, cy as Number, sec as Number) as Void {
        var angle = Math.toRadians(sec * 6);
        var r = cx - 6;
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx + r * Math.sin(angle), cy - r * Math.cos(angle), 5);
    }

    // Arc across the bottom, filling left to right as steps approach the goal.
    private function drawStepsArc(dc as Dc, cx as Number, cy as Number, steps as Number, goal as Number) as Void {
        var r = cx - 18;
        var start = 215;
        var span = 110;
        dc.setPenWidth(6);
        dc.setColor(COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, start, start + span);
        if (goal > 0 && steps > 0) {
            var filled = steps >= goal ? span : (span * steps / goal);
            if (filled > 0) {
                dc.setColor(COLOR_GOOD, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, start, start + filled);
            }
        }
        dc.setPenWidth(1);
    }

    // Seven bars: six previous days then today. Bright when the goal was met.
    // A light tick across each bar marks that day's goal. Faint lines mark the
    // top and bottom of the chart, with their values in small type at the left.
    private function drawStepBars(dc as Dc, cx as Number, baseY as Number, steps as Number, goal as Number) as Void {
        var barW = 12;
        var gap = 7;
        var maxH = 46;
        var n = _pastSteps.size() + 1;
        var width = n * barW + (n - 1) * gap;
        var left = cx - width / 2;

        var peak = steps > goal ? steps : goal;
        for (var i = 0; i < _pastSteps.size(); i++) {
            if (_pastSteps[i] > peak) {
                peak = _pastSteps[i];
            }
        }
        var top = scaleTop(peak);

        // Scale: top and bottom lines, and what they stand for
        dc.setPenWidth(1);
        dc.setColor(COLOR_GRID, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(left - 4, baseY - maxH, left + width + 4, baseY - maxH);
        dc.drawLine(left - 4, baseY, left + width + 4, baseY);
        var scaleFont = _scaleFont;
        if (scaleFont != null) {
            dc.setColor(COLOR_DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left - 9, baseY - maxH + 9, scaleFont, (top / 1000).toString() + "k", RIGHT);
            dc.drawText(left - 9, baseY - 9, scaleFont, "0", RIGHT);
        }

        var x = left;
        for (var i = 0; i < n; i++) {
            var isToday = (i == n - 1);
            var s = isToday ? steps : _pastSteps[i];
            var g = isToday ? goal : _pastGoals[i];
            var barH = maxH * s / top;
            if (barH < 3) {
                barH = 3;
            }
            var color = (g > 0 && s >= g) ? COLOR_BAR : COLOR_BAR_MISSED;
            if (isToday) {
                color = COLOR_GOOD;
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, baseY - barH, barW, barH, 3);

            if (g > 0) {
                var goalY = baseY - maxH * g / top;
                dc.setColor(COLOR_GOAL_TICK, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(x - 2, goalY - 1, barW + 4, 2);
            }
            x += barW + gap;
        }
    }

    // The chart's top value: the highest count rounded up to a round number.
    private function scaleTop(peak as Number) as Number {
        var unit = 1000;
        if (peak > 20000) {
            unit = 5000;
        } else if (peak > 10000) {
            unit = 2000;
        }
        var top = ((peak + unit - 1) / unit) * unit;
        return top < unit ? unit : top;
    }

    // Half sun on a horizon with an arrow: up for sunrise, down for sunset.
    private function drawSun(dc as Dc, x as Number, y as Number, rising as Boolean) as Void {
        dc.setColor(COLOR_SUN, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y + 7, 8);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x - 10, y + 8, 21, 10);
        dc.setColor(COLOR_SUN, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(x - 13, y + 9, x + 14, y + 9);
        dc.drawLine(x, y - 14, x, y - 5);
        if (rising) {
            dc.drawLine(x - 4, y - 10, x, y - 14);
            dc.drawLine(x + 4, y - 10, x, y - 14);
        } else {
            dc.drawLine(x - 4, y - 9, x, y - 5);
            dc.drawLine(x + 4, y - 9, x, y - 5);
        }
        dc.setPenWidth(1);
    }

    private function drawMountain(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(COLOR_DIM, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x - 12, y + 9], [x - 3, y - 9], [x + 3, y], [x + 6, y - 4], [x + 13, y + 9]]);
    }

    private function drawStairs(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y + 4, 9, 7);
        dc.fillRectangle(x + 9, y - 3, 9, 14);
        dc.fillRectangle(x + 18, y - 10, 9, 21);
    }

    private function drawHeart(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(COLOR_HEART, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x - 6, y - 3, 7);
        dc.fillCircle(x + 6, y - 3, 7);
        dc.fillPolygon([[x - 13, y], [x + 13, y], [x, y + 14]]);
    }

    private function drawBattery(dc as Dc, x as Number, y as Number, battery as Float) as Void {
        var color = COLOR_GOOD;
        if (battery <= 10) {
            color = Graphics.COLOR_RED;
        } else if (battery <= 20) {
            color = Graphics.COLOR_ORANGE;
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x, y - 9, 34, 18, 3);
        dc.fillRectangle(x + 34, y - 4, 3, 8);
        dc.setPenWidth(1);
        var fill = (28 * battery / 100).toNumber();
        if (fill > 0) {
            dc.fillRectangle(x + 3, y - 6, fill, 12);
        }
    }

    // ---- text helpers ------------------------------------------------------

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

    // "7:09a" / "4:19p", or "07:09" / "16:19" on a 24-hour watch.
    private function momentText(moment as Time.Moment?) as String {
        if (moment == null) {
            return "--";
        }
        var t = Gregorian.info(moment, Time.FORMAT_SHORT);
        var hour = t.hour;
        var min = t.min.format("%02d");
        if (System.getDeviceSettings().is24Hour) {
            return hour.format("%02d") + ":" + min;
        }
        var suffix = hour < 12 ? "a" : "p";
        hour = hour % 12;
        if (hour == 0) {
            hour = 12;
        }
        return hour + ":" + min + suffix;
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

    // Short labels, to fit the narrow weather column.
    private function conditionName(code as Number) as String {
        var names = {
            Weather.CONDITION_CLEAR => "clear",
            Weather.CONDITION_FAIR => "fair",
            Weather.CONDITION_MOSTLY_CLEAR => "m clear",
            Weather.CONDITION_PARTLY_CLEAR => "pt clear",
            Weather.CONDITION_PARTLY_CLOUDY => "pt cloudy",
            Weather.CONDITION_MOSTLY_CLOUDY => "m cloudy",
            Weather.CONDITION_CLOUDY => "cloudy",
            Weather.CONDITION_THIN_CLOUDS => "thin cloud",
            Weather.CONDITION_RAIN => "rain",
            Weather.CONDITION_LIGHT_RAIN => "lt rain",
            Weather.CONDITION_HEAVY_RAIN => "hvy rain",
            Weather.CONDITION_DRIZZLE => "drizzle",
            Weather.CONDITION_FREEZING_RAIN => "frz rain",
            Weather.CONDITION_SHOWERS => "showers",
            Weather.CONDITION_LIGHT_SHOWERS => "showers",
            Weather.CONDITION_HEAVY_SHOWERS => "showers",
            Weather.CONDITION_SCATTERED_SHOWERS => "showers",
            Weather.CONDITION_CHANCE_OF_SHOWERS => "showers?",
            Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN => "rain?",
            Weather.CONDITION_THUNDERSTORMS => "t-storms",
            Weather.CONDITION_SCATTERED_THUNDERSTORMS => "t-storms",
            Weather.CONDITION_CHANCE_OF_THUNDERSTORMS => "t-storms?",
            Weather.CONDITION_SNOW => "snow",
            Weather.CONDITION_LIGHT_SNOW => "lt snow",
            Weather.CONDITION_HEAVY_SNOW => "hvy snow",
            Weather.CONDITION_FLURRIES => "flurries",
            Weather.CONDITION_CHANCE_OF_SNOW => "snow?",
            Weather.CONDITION_CLOUDY_CHANCE_OF_SNOW => "snow?",
            Weather.CONDITION_RAIN_SNOW => "rain/snow",
            Weather.CONDITION_LIGHT_RAIN_SNOW => "rain/snow",
            Weather.CONDITION_HEAVY_RAIN_SNOW => "rain/snow",
            Weather.CONDITION_CHANCE_OF_RAIN_SNOW => "mix?",
            Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW => "mix?",
            Weather.CONDITION_WINTRY_MIX => "wintry",
            Weather.CONDITION_SLEET => "sleet",
            Weather.CONDITION_ICE => "ice",
            Weather.CONDITION_ICE_SNOW => "ice/snow",
            Weather.CONDITION_HAIL => "hail",
            Weather.CONDITION_UNKNOWN_PRECIPITATION => "precip",
            Weather.CONDITION_WINDY => "windy",
            Weather.CONDITION_SQUALL => "squall",
            Weather.CONDITION_FOG => "fog",
            Weather.CONDITION_MIST => "mist",
            Weather.CONDITION_HAZY => "hazy",
            Weather.CONDITION_HAZE => "haze",
            Weather.CONDITION_SMOKE => "smoke",
            Weather.CONDITION_DUST => "dust",
            Weather.CONDITION_SAND => "sand",
            Weather.CONDITION_SANDSTORM => "sandstorm",
            Weather.CONDITION_VOLCANIC_ASH => "ash",
            Weather.CONDITION_TORNADO => "tornado",
            Weather.CONDITION_HURRICANE => "hurricane",
            Weather.CONDITION_TROPICAL_STORM => "trop storm"
        };
        var name = names[code];
        return name != null ? name as String : "";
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
