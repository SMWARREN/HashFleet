package app.hashfleet.preview;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;

public final class DailyPowerProbe {
    private DailyPowerProbe() {}
    public static void main(String[] args) {
        DailyPower.Bucket miner = new DailyPower.Bucket();
        assert !miner.record(1000, Double.NaN) && !miner.record(1000, -1);
        assert miner.record(60000, 20) && miner.record(61000, 40);
        assert miner.record(180000, 0) && !miner.record(60000, 20);
        assert miner.minutes == 2 && miner.wattMinutes == 30;
        ZoneId zone = ZoneId.of("America/New_York");
        Instant now = Instant.parse("2026-12-31T05:02:00Z");
        DailyPower.Day today = new DailyPower.Day(LocalDate.parse("2026-12-31"), zone, now, 1);
        today.add(miner);
        assert today.kWh == 0.0005 && today.coverage() == 1 && today.averageWatts() == 15;
        DailyPower.Day partial = new DailyPower.Day(today.date, zone, now, 2);
        partial.add(miner);
        assert partial.coverage() == 0.5 && Double.isNaN(partial.averageWatts());
        assert new DailyPower.Day(LocalDate.parse("2026-03-08"), zone, now, 1).expected == 23 * 60;
        assert new DailyPower.Day(LocalDate.parse("2026-11-01"), zone, now, 1).expected == 25 * 60;
        System.out.println("PASS miner-minute averages, gaps, zero, invalid samples, DST and partial coverage");
    }
}
