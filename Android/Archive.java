package app.hashfleet.preview;

import android.app.AlertDialog;
import android.content.*;
import android.widget.*;
import java.time.LocalDate;
import java.util.Locale;
import org.json.*;

/** One private UTC-day bucket per miner. Missing observations never dilute a mean. */
final class Archive {
    private static final long DAY = 86400000L;
    private static final String[] METRICS = {"rate", "watts", "temp"};
    private static SharedPreferences store(Context c, String host) {
        return c.getSharedPreferences("daily-" + host, Context.MODE_PRIVATE);
    }
    static void erase(Context c, String host) { store(c,host).edit().clear().apply(); }
    static void save(Context c, String host, JSONObject point) {
        long day = point.optLong("observed") / DAY;
        String key = Long.toString(day);
        SharedPreferences prefs = store(c,host);
        SharedPreferences.Editor edit = prefs.edit();
        if (!prefs.contains(key)) {
            for (String old : prefs.getAll().keySet()) {
                try {
                    long d = Long.parseLong(old);
                    if (d <= day - 365 || d > day) edit.remove(old);
                } catch (NumberFormatException invalid) { edit.remove(old); }
            }
        }
        try {
            JSONObject bucket = new JSONObject(prefs.getString(key,"{}"));
            for (String metric : METRICS) {
                double value = point.optDouble(metric,Double.NaN);
                if (!Double.isFinite(value) || value < 0) continue;
                int count = bucket.optInt(metric+"Count") + 1;
                double mean = bucket.optDouble(metric,0);
                bucket.put(metric+"Count",count).put(metric,mean + (value-mean)/count);
            }
            edit.putString(key,bucket.toString()).apply();
        } catch (JSONException invalid) { edit.remove(key).apply(); }
    }
    static void controls(MainActivity a,int index,JSONArray points) {
        boolean cpu = a.isCPU(index);
        a.action(a.body,"Explore history",false,() -> {
            String[] metrics = cpu ? new String[]{"Hashrate"} : new String[]{"Hashrate","Power","Temperature"};
            new AlertDialog.Builder(a).setTitle("Reading").setItems(metrics,(d,i) -> {
                if (a.demo) { chart(a,points,0,i,cpu); return; }
                String[] ranges = {"Recent readings","7 days","30 days","365 days"};
                new AlertDialog.Builder(a).setTitle("Time range").setItems(ranges,(dialog,r) -> {
                    if (r==0) { chart(a,points,0,i,cpu); return; }
                    int days = new int[]{0,7,30,365}[r];
                    SharedPreferences prefs = store(a,a.hosts.get(index));
                    JSONArray series = new JSONArray();
                    long today = System.currentTimeMillis()/DAY;
                    for (long day=today-days+1; day<=today; day++) {
                        String row = prefs.getString(Long.toString(day),null);
                        try { series.put(row == null ? JSONObject.NULL : new JSONObject(row).put("date",LocalDate.ofEpochDay(day).toString())); }
                        catch (JSONException invalid) { series.put(JSONObject.NULL); }
                    }
                    chart(a,series,days,i,cpu);
                }).show();
            }).show();
        });
    }
    static String rate(double gh,boolean cpu) {
        return cpu ? String.format(Locale.US,"%,.1f H/s",gh*1e9) : Journal.trim(gh)+" GH/s";
    }
    private static void chart(MainActivity a,JSONArray points,int days,int metric,boolean cpu) {
        String key = METRICS[metric];
        ScrollView scroll = new ScrollView(a);
        LinearLayout panel = a.column();
        scroll.addView(panel);
        panel.setPadding(a.dp(18),a.dp(10),a.dp(18),a.dp(10));
        panel.setBackgroundColor(a.surface);
        a.text(panel,days==0 ? "Recent readings" : "Daily means  ·  Last "+days+" days (UTC)",16,a.ink,true);
        int count = 0;
        for (int i=0; i<points.length(); i++) {
            JSONObject p = points.optJSONObject(i);
            if (p!=null && p.has(key)) count++;
        }
        if (count>1) panel.addView(new Spark(a,points,key),-1,a.dp(100));
        if (count==0) a.text(panel,"No readings for this period",15,a.quiet,false);
        for (int i=points.length()-1; i>=0; i--) {
            JSONObject p = points.optJSONObject(i);
            if (p==null || !p.has(key)) continue;
            String when = days>0 ? p.optString("date") : java.text.DateFormat.getTimeInstance().format(new java.util.Date(p.optLong("observed")));
            double value = p.optDouble(key);
            a.pair(panel,when,metric==0 ? rate(value,cpu) : Journal.trim(value)+(metric==1?" W":" °C"));
        }
        new AlertDialog.Builder(a).setTitle(new String[]{"Hashrate","Power","Temperature"}[metric])
            .setView(scroll).setPositiveButton("Close",null).show();
    }
}
