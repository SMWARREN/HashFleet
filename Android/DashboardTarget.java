package app.hashfleet.preview;

import java.util.List;

/** Capture the roster identity, not a grid position, sort rank, or editable display name. */
final class DashboardTarget {
    final String host, key;
    private final int index;

    DashboardTarget(int rosterIndex, String savedHost) {
        index = rosterIndex;
        host = savedHost;
        key = host == null ? "sample:" + index : "saved:" + host;
    }

    int resolve(boolean demo, int sampleCount, List<String> hosts) {
        if (demo != (host == null)) return -1;
        if (demo) return index >= 0 && index < sampleCount ? index : -1;
        return hosts.indexOf(host);
    }
}
