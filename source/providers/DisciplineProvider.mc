import Toybox.ActivityMonitor;
import Toybox.Application.Storage;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;

//! Data provider for the three bottom discipline rings.
//! Supports Swimming, Cycling, Running, Daily Steps, and Daily Calories.
//! Aggregates discipline activities from native Garmin UserProfile history
//! based on user configuration (Monday-Today, Sunday-Today, or rolling 7 days),
//! while allowing external override via Application.Storage (if populated by the background service).
module DisciplineProvider {

    // Official Garmin FIT SDK Sport Type IDs (device-independent constants)
    const FIT_SPORT_RUNNING  = 1;
    const FIT_SPORT_CYCLING  = 2;
    const FIT_SPORT_SWIMMING = 5;
    const FIT_SPORT_E_BIKING = 21;

    //! Formats a distance in kilometers according to discipline decimal precision rules.
    //! If distance is 0 (or rounds to 0), returns "0" instead of "0.0" or "0.00".
    //! @param km Distance in kilometers.
    //! @param decimals Number of decimal digits (e.g., 2 for swim, 0 for bike, 1 for run).
    //! @return Formatted distance string.
    public function formatDisciplineDistance(km as Float, decimals as Number) as String {
        if (km <= 0.0f) {
            return "0";
        }
        var formatStr = (decimals == 2) ? "%.2f" : ((decimals == 1) ? "%.1f" : "%.0f");
        var str = km.format(formatStr);
        if (str.equals("0") || str.equals("0.0") || str.equals("0.00")) {
            return "0";
        }
        return str;
    }

    //! Retrieves visual and metric attributes for a given ring discipline ID.
    //! @param sportId One of SettingsManager.SPORT_* constants.
    //! @return A 3-element tuple:
    //!         [0] ringColor      (Number) - Graphics.COLOR_* constant
    //!         [1] iconChar       (String) - Character in GarminIcons font
    //!         [2] formattedValue (String) - Formatted distance or volume string
    public function getRingAttributes(sportId as Number) as [Number, String, String] {
        if (sportId == SettingsManager.SPORT_SWIM) {
            var km = getDisciplineDistanceKm(SettingsManager.SPORT_SWIM, "weekly_swim_km");
            return [Graphics.COLOR_BLUE, "E", formatDisciplineDistance(km, 2)];
        } else if (sportId == SettingsManager.SPORT_BIKE) {
            var km = getDisciplineDistanceKm(SettingsManager.SPORT_BIKE, "weekly_bike_km");
            return [Graphics.COLOR_DK_GREEN, "F", formatDisciplineDistance(km, 0)];
        } else if (sportId == SettingsManager.SPORT_RUN) {
            var km = getDisciplineDistanceKm(SettingsManager.SPORT_RUN, "weekly_run_km");
            return [Graphics.COLOR_RED, "G", formatDisciplineDistance(km, 1)];
        } else if (sportId == SettingsManager.SPORT_STEPS) {
            var actInfo = ActivityMonitor.getInfo();
            var steps = (actInfo != null && actInfo.steps != null) ? actInfo.steps : 0;
            var stepStr = (steps >= 10000) ? ((steps / 1000.0).format("%.1f") + "k") : steps.toString();
            return [Graphics.COLOR_YELLOW, "A", stepStr];
        } else if (sportId == SettingsManager.SPORT_CALORIES) {
            var actInfo = ActivityMonitor.getInfo();
            var cals = (actInfo != null && actInfo.calories != null) ? actInfo.calories : 0;
            return [Graphics.COLOR_ORANGE, "O", cals.toString()];
        }
        return [Graphics.COLOR_BLUE, "E", "0"];
    }

    //! Resolves distance (in km) for a triathlon discipline.
    //! Priority 1: External background sync value stored in Application.Storage.
    //! Priority 2: Native on-device calculation from UserProfile.getUserActivityHistory()
    //!             over the configured window (Mon-Today, Sun-Today, or rolling 7 days).
    //! @param sportId Discipline identifier.
    //! @param storageKey Key used in Application.Storage.
    //! @return Discipline distance in kilometers.
    public function getDisciplineDistanceKm(sportId as Number, storageKey as String) as Float {
        var stored = Storage.getValue(storageKey);
        if (stored instanceof Float || stored instanceof Number) {
            return stored.toFloat();
        }
        return calculateNativeWeeklyKm(sportId);
    }

    //! Calculates the number of days to look back from the given day of week
    //! to reach the start of the week (Monday or Sunday).
    //! @param dayOfWeek Gregorian day of week constant (1=Sunday, 2=Monday, ..., 7=Saturday).
    //! @param windowMode Distance window mode (DISTANCE_WINDOW_MON_TODAY or DISTANCE_WINDOW_SUN_TODAY).
    //! @return Number of days between 0 and 6.
    public function getDaysToSubtract(dayOfWeek as Number, windowMode as Number) as Number {
        if (windowMode == SettingsManager.DISTANCE_WINDOW_SUN_TODAY) {
            return dayOfWeek - Gregorian.DAY_SUNDAY;
        } else {
            // Default: DISTANCE_WINDOW_MON_TODAY (Monday to Today)
            return (dayOfWeek == Gregorian.DAY_SUNDAY) ? 6 : (dayOfWeek - Gregorian.DAY_MONDAY);
        }
    }

    //! Calculates the start timestamp (in seconds) for the active distance calculation window.
    //! @param windowMode Distance window mode (DISTANCE_WINDOW_MON_TODAY, DISTANCE_WINDOW_SUN_TODAY, or DISTANCE_WINDOW_LAST_7_DAYS).
    //! @param nowVal Current timestamp in seconds.
    //! @return Timestamp in seconds representing the start of the window.
    public function getWindowStartTimeSec(windowMode as Number, nowVal as Number) as Number {
        if (windowMode == SettingsManager.DISTANCE_WINDOW_LAST_7_DAYS) {
            return nowVal - (7 * 86400);
        }

        var now = Time.now();
        var todayMidnight = Time.today();
        var info = Gregorian.info(now, Time.FORMAT_SHORT);

        var daysToSubtract = getDaysToSubtract(info.day_of_week, windowMode);
        if (daysToSubtract <= 0) {
            return todayMidnight.value();
        }

        var targetMoment = todayMidnight.subtract(new Time.Duration(daysToSubtract * 86400));
        var targetInfo = Gregorian.info(targetMoment, Time.FORMAT_SHORT);
        var targetSec = targetMoment.value();

        // Adjust for any daylight saving time (DST) discrepancy to ensure exactly 00:00:00
        if (targetInfo.hour != 0) {
            if (targetInfo.hour == 23) {
                targetSec += (3600 - (targetInfo.min * 60) - targetInfo.sec);
            } else {
                targetSec -= ((targetInfo.hour * 3600) + (targetInfo.min * 60) + targetInfo.sec);
            }
        }

        return targetSec;
    }

    //! Resolves weekly distance (in km) from Garmin's native system Complications API.
    //! Supported for Cycling and Running; returns null for Swimming or if unavailable.
    //! @param sportId Discipline identifier.
    //! @return Distance in kilometers as a Float, or null if unsupported/unavailable.
    public function getComplicationDistanceKm(sportId as Number) as Float? {
        var compType = null;
        if (sportId == SettingsManager.SPORT_BIKE) {
            compType = Complications.COMPLICATION_TYPE_WEEKLY_BIKE_DISTANCE;
        } else if (sportId == SettingsManager.SPORT_RUN) {
            compType = Complications.COMPLICATION_TYPE_WEEKLY_RUN_DISTANCE;
        } else {
            return null;
        }

        try {
            var comp = Complications.getComplication(new Complications.Id(compType));
            if (comp != null && comp.value != null) {
                var val = comp.value;
                if (val instanceof Float || val instanceof Number || val instanceof Double) {
                    return val.toFloat() / 1000.0f;
                }
            }
        } catch (ex) {
            // Fall back to activity history if complication is missing or fails
        }
        return null;
    }

    //! Iterates through the device's native activity history to sum distance over the configured window.
    //! Window is determined by the "DistanceWindowMode" user setting (default: Monday to Today).
    //! When set to DISTANCE_WINDOW_GARMIN_COMPLICATION, queries Garmin native Complications first
    //! (falling back to Monday-Today history for Swimming or if the complication is unavailable).
    //! @param sportId Discipline identifier (SPORT_SWIM, SPORT_BIKE, SPORT_RUN).
    //! @return Total distance in kilometers as a Float.
    public function calculateNativeWeeklyKm(sportId as Number) as Float {
        var mode = SettingsManager.getDistanceWindowMode();
        if (mode == SettingsManager.DISTANCE_WINDOW_GARMIN_COMPLICATION) {
            var compKm = getComplicationDistanceKm(sportId);
            if (compKm != null) {
                return compKm;
            }
            return calculateNativeWeeklyKmForWindow(sportId, SettingsManager.DISTANCE_WINDOW_MON_TODAY);
        }
        return calculateNativeWeeklyKmForWindow(sportId, mode);
    }

    //! Iterates through the device's native activity history for a specific window mode.
    //! @param sportId Discipline identifier (SPORT_SWIM, SPORT_BIKE, SPORT_RUN).
    //! @param windowMode Window mode (DISTANCE_WINDOW_MON_TODAY, DISTANCE_WINDOW_SUN_TODAY, DISTANCE_WINDOW_LAST_7_DAYS).
    //! @return Total distance in kilometers as a Float.
    public function calculateNativeWeeklyKmForWindow(sportId as Number, windowMode as Number) as Float {
        var iter = UserProfile.getUserActivityHistory();
        var totalMeters = 0.0f;
        var nowVal = Time.now().value();
        var startVal = getWindowStartTimeSec(windowMode, nowVal);

        var sample = iter.next();
        while (sample != null) {
            var startTime = sample.startTime;
            var distance = sample.distance;
            var actType = sample.type;

            if (startTime != null && distance != null && actType != null) {
                var startSec = startTime.value();
                // No upper bound: synced activities may carry a slightly "future" timestamp
                // (e.g. local time stored as UTC) and must still be counted.
                if (startSec >= startVal) {
                    if (matchesSportType(sportId, actType as Number)) {
                        totalMeters += distance.toFloat();
                    }
                }
            }
            sample = iter.next();
        }

        return totalMeters / 1000.0f;
    }

    //! Checks whether a Garmin FIT activity type constant matches the requested triathlon discipline.
    public function matchesSportType(sportId as Number, activityType as Number) as Boolean {
        if (sportId == SettingsManager.SPORT_SWIM) {
            return (activityType == FIT_SPORT_SWIMMING);
        } else if (sportId == SettingsManager.SPORT_BIKE) {
            // Indoor/virtual rides (Zwift, trainer) keep sport=CYCLING with a sub-sport;
            // e-bike rides use a dedicated sport id.
            return (activityType == FIT_SPORT_CYCLING || activityType == FIT_SPORT_E_BIKING);
        } else if (sportId == SettingsManager.SPORT_RUN) {
            return (activityType == FIT_SPORT_RUNNING);
        }
        return false;
    }
}
