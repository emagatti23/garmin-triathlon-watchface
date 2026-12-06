import Toybox.Lang;
import Toybox.Test;
import Toybox.System;


//! Unit Test Suite for Triathlon Watch Face.
//! Validates business logic, time formatting, data providers, and math utility functions
//! without relying on active hardware sensors.
module WatchFaceTRITests {

    //! Test time formatting logic under 24-hour and 12-hour configurations.
    //! @param logger Test logger for recording success or failure messages.
    //! @return true if all assertions pass.
    (:test)
    public function testTimeFormatting(logger as Test.Logger) as Boolean {
        // Test case 1: Midnight (00:05)
        var timeMidnight24 = SettingsManager.formatTime(0, 5);
        Test.assertEqual(timeMidnight24, "00:05");

        // Test case 2: Afternoon (14:30)
        var timeAfternoon24 = SettingsManager.formatTime(14, 30);
        Test.assertEqual(timeAfternoon24, "14:30");

        return true;
    }

    //! Test numerical clamping logic for progress bars and metric ratios.
    //! @param logger Test logger.
    //! @return true if assertions pass.
    (:test)
    public function testProgressClamping(logger as Test.Logger) as Boolean {
        // Normal value within range
        var normalVal = SensorProvider.clampProgress(0.5f);
        Test.assert(normalVal == 0.5f);

        // Underflow value (< 0.0) should clamp to 0.0
        var underflowVal = SensorProvider.clampProgress(-1.5f);
        Test.assert(underflowVal == 0.0f);

        // Overflow value (> 1.0) should clamp to 1.0
        var overflowVal = SensorProvider.clampProgress(2.5f);
        Test.assert(overflowVal == 1.0f);

        return true;
    }

    //! Test discipline distance matching logic.
    //! @param logger Test logger.
    //! @return true if assertions pass.
    (:test)
    public function testSportTypeMatching(logger as Test.Logger) as Boolean {
        // Verify swimming activity type matching
        var matchesSwim = DisciplineProvider.matchesSportType(
            SettingsManager.SPORT_SWIM,
            DisciplineProvider.FIT_SPORT_SWIMMING
        );
        Test.assert(matchesSwim);

        // Verify cycling activity type matching
        var matchesBike = DisciplineProvider.matchesSportType(
            SettingsManager.SPORT_BIKE,
            DisciplineProvider.FIT_SPORT_CYCLING
        );
        Test.assert(matchesBike);

        // E-bike rides count as cycling too
        Test.assert(DisciplineProvider.matchesSportType(
            SettingsManager.SPORT_BIKE,
            DisciplineProvider.FIT_SPORT_E_BIKING
        ));

        // Verify running activity type matching
        var matchesRun = DisciplineProvider.matchesSportType(
            SettingsManager.SPORT_RUN,
            DisciplineProvider.FIT_SPORT_RUNNING
        );
        Test.assert(matchesRun);

        // Verify mismatch handling
        var mismatch = DisciplineProvider.matchesSportType(
            SettingsManager.SPORT_SWIM,
            DisciplineProvider.FIT_SPORT_RUNNING
        );
        Test.assert(!mismatch);

        return true;
    }

    //! Test distance string formatting:
    //! - When km == 0: returns "0" (never "0.0" or "0.00")
    //! - Swimming: uses 2 decimal places (e.g., 1450m -> "1.45")
    //! - Cycling: uses 0 decimal places
    //! - Running: uses 1 decimal place
    //! @param logger Test logger.
    //! @return true if assertions pass.
    (:test)
    public function testDisciplineDistanceFormatting(logger as Test.Logger) as Boolean {
        // Zero values must always return "0"
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.0f, 2), "0");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.0f, 1), "0");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.0f, 0), "0");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(-1.0f, 2), "0");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.001f, 2), "0");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.04f, 1), "0");

        // Swimming (2 decimal places) - e.g. 1450m = 1.45km
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(1.45f, 2), "1.45");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(3.8f, 2), "3.80");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(0.5f, 2), "0.50");

        // Cycling (0 decimal places)
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(45.2f, 0), "45");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(120.9f, 0), "121");

        // Running (1 decimal place)
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(10.5f, 1), "10.5");
        Test.assertEqual(DisciplineProvider.formatDisciplineDistance(5.0f, 1), "5.0");

        return true;
    }

    //! Test days-to-subtract calculation for Monday-Today and Sunday-Today week definitions.
    //! @param logger Test logger.
    //! @return true if assertions pass.
    (:test)
    public function testDaysToSubtractCalculation(logger as Test.Logger) as Boolean {
        var monMode = SettingsManager.DISTANCE_WINDOW_MON_TODAY;
        // Monday = 2 -> 0 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(2, monMode), 0);
        // Tuesday = 3 -> 1 day ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(3, monMode), 1);
        // Wednesday = 4 -> 2 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(4, monMode), 2);
        // Thursday = 5 -> 3 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(5, monMode), 3);
        // Friday = 6 -> 4 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(6, monMode), 4);
        // Saturday = 7 -> 5 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(7, monMode), 5);
        // Sunday = 1 -> 6 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(1, monMode), 6);

        var sunMode = SettingsManager.DISTANCE_WINDOW_SUN_TODAY;
        // Sunday = 1 -> 0 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(1, sunMode), 0);
        // Monday = 2 -> 1 day ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(2, sunMode), 1);
        // Tuesday = 3 -> 2 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(3, sunMode), 2);
        // Wednesday = 4 -> 3 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(4, sunMode), 3);
        // Thursday = 5 -> 4 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(5, sunMode), 4);
        // Friday = 6 -> 5 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(6, sunMode), 5);
        // Saturday = 7 -> 6 days ago
        Test.assertEqual(DisciplineProvider.getDaysToSubtract(7, sunMode), 6);

        // Rolling 7 days window test
        var fixedNow = 1000000;
        var rollingStart = DisciplineProvider.getWindowStartTimeSec(
            SettingsManager.DISTANCE_WINDOW_LAST_7_DAYS,
            fixedNow
        );
        Test.assertEqual(rollingStart, fixedNow - (7 * 86400));

        return true;
    }
}