package app.hashfleet.preview;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;

/** One vote per miner-minute, regardless of poll frequency. No interpolation across gaps. */
final class DailyPower {
    private DailyPower() {}

    static final class Bucket {
        long lastMinute = -1;
        int minutes, count;
        double mean, wattMinutes;

        boolean record(long observed, double watts) {
            if (observed <= 0 || !Double.isFinite(watts) || watts < 0 || watts > 1e9) return false;
            long minute = observed / 60000;
            if (minute < lastMinute) return false;
            if (minute != lastMinute) {
                lastMinute = minute;
                minutes++;
                count = 0;
                mean = 0;
            }
            double delta = (watts - mean) / ++count;
            mean += delta;
            wattMinutes += delta;
            return true;
        }
    }

    static final class Day {
        final LocalDate date;
        final long elapsedSeconds;
        final long expected;
        int covered;
        double kWh;

        Day(LocalDate date, ZoneId zone, Instant now, int miners) {
            this.date = date;
            Instant start = date.atStartOfDay(zone).toInstant();
            Instant end = date.plusDays(1).atStartOfDay(zone).toInstant();
            elapsedSeconds = Math.max(0, Duration.between(start, now.isBefore(end) ? now : end).getSeconds());
            expected = elapsedSeconds / 60 * miners;
        }

        void add(Bucket bucket) {
            if (bucket.minutes <= 0 || bucket.minutes > 1560 || !Double.isFinite(bucket.wattMinutes) || bucket.wattMinutes < 0) return;
            covered += bucket.minutes;
            kWh += bucket.wattMinutes / 60000;
        }

        double coverage() { return expected > 0 ? Math.min(1, (double) covered / expected) : 0; }
        double averageWatts() { return coverage() >= 0.9 ? kWh * 3600000 / elapsedSeconds : Double.NaN; }
    }
}
