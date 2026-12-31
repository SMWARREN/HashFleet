package app.hashfleet.preview;

import java.util.List;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Load one projected series, never a second history store. */
final class FleetOverviewTrend {
    static FleetTrendMath load(MainActivity a, JSONArray fleet, long now, int minutes) throws JSONException {
        // Only one journal decode for the whole fleet. Demo never opens local history.
        Journal.Store store = a.demo ? null : Journal.Store.load(a);
        int asics = 0;
        for (int i = 0; i < fleet.length(); i++) if (!a.isCPU(i)) asics++;
        List<FleetTrendMath.Bins> all = FleetTrendMath.bins(asics, now, minutes);
        int slot = 0;
        for (int i = 0; i < fleet.length(); i++) {
            if (a.isCPU(i)) continue;
            FleetTrendMath.Bins miner = all.get(slot++);
            if (a.demo) FleetTrendMath.addDemo(miner, fleet.getJSONObject(i), now);
            else {
                Journal.Miner saved = store.miners.get(a.hosts.get(i));
                if (saved != null) for (JSONObject p : saved.samples) FleetTrendMath.addSaved(miner, p);
            }
        }
        return new FleetTrendMath(all, now, minutes);
    }
}
