package app.hashfleet.preview;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/** Host-JDK fixture. Does not load JNI, Android APIs, storage, or transport. */
public final class DashboardProbe {
    public static void main(String[] args) {
        Locale.setDefault(Locale.US);
        DashboardSummary mix = new DashboardSummary(6);
        mix.add(0, false, true, 750, Long.MAX_VALUE, 0, "Yes");
        mix.add(1, true, true, 99_000, Long.MAX_VALUE, 900, "Yes");
        mix.add(2, false, true, 250, 1, null, "No");
        mix.add(3, false, true, 0, null, 0, "unknown");
        mix.add(4, false, false, 100, 100, 100, "Yes"); // No current snapshot.
        mix.add(5, false, true, null, -1, 1.2, "private-marker");
        equal(mix.reporting, 5);
        equal(mix.asics, 5);
        equal(mix.allocation(0), "75% of reported ASIC hashrate");
        equal(mix.allocation(2), "25% of reported ASIC hashrate");
        equal(mix.allocation(3), "0% of reported ASIC hashrate");
        for (int i : new int[]{1, 4, 5}) equal(mix.allocation(i), "Share not reported");
        equal(mix.accepted.display(mix.asics), "9,223,372,036,854,775,808 (2 of 5 reporting)");
        equal(mix.rejected.display(mix.asics), "0 (2 of 5 reporting)");
        equal(mix.fallbackKnown, 2);
        equal(mix.fallbackYes, 1);

        DashboardSummary zeros = new DashboardSummary(4);
        Object[] invalid = {0, Double.NaN, "20", -42};
        for (int i = 0; i < invalid.length; i++) zeros.add(i, false, true, invalid[i], null, null, null);
        equal(zeros.allocation(0), "No positive ASIC hashrate");
        for (int i = 1; i < invalid.length; i++) equal(zeros.allocation(i), "Share not reported");
        equal(zeros.accepted.display(4), "Not reported");
        DashboardSummary tiny = new DashboardSummary(2);
        tiny.add(0, false, true, 0.001, 0, 1, "No");
        tiny.add(1, false, true, 10_000, 0, 1, "No");
        equal(tiny.allocation(0), "<0.1% of reported ASIC hashrate");
        equal(tiny.accepted.display(2), "0");
        equal(tiny.rejected.display(2), "2");

        // The first visible card after sorting/filtering is roster index 2, not 0.
        List<String> hosts = new ArrayList<>(Arrays.asList("host-a", "host-b", "host-c"));
        DashboardTarget saved = new DashboardTarget(2, hosts.get(2));
        DashboardTarget demo = new DashboardTarget(2, null);
        equal(saved.resolve(false, 3, hosts), 2);
        Collections.swap(hosts, 0, 2);
        equal(saved.resolve(false, 3, hosts), 0);
        equal(saved.key, new DashboardTarget(0, hosts.get(0)).key);
        equal(saved.resolve(true, 3, hosts), -1);
        equal(demo.resolve(true, 3, null), 2); // Sample route doesn't inspect saved hosts.
        equal(demo.resolve(false, 3, hosts), -1);
        equal(demo.resolve(true, 2, hosts), -1);
        equal(demo.key.equals(saved.key), false);
        hosts.remove(0);
        equal(saved.resolve(false, 3, hosts), -1);
        System.out.println("PASS dashboard allocation, zero/missing/partial/CPU, share counters and fallback, sorted and stale targets, demo isolation");
    }

    private static void equal(Object actual, Object expected) {
        if (!expected.equals(actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }
}
