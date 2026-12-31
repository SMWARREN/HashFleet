package app.hashfleet.preview;

import android.app.AlertDialog;
import android.content.Intent;
import android.net.Uri;
import android.widget.*;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.io.IOException;
import java.util.Date;
import org.json.*;

/** Never display arbitrary device JSON, headers, usernames, wireless identifiers or passwords. */
final class MinerTools {
    static void render(MainActivity a, int index) throws JSONException, IOException {
        JSONObject item=a.readings().getJSONObject(index);
        Pages.title(a,"Miner diagnostics",a.nameAt(index)+(a.demo?" · Sample":" · Local network"));
        sections(a,item);
        if(a.demo) {
            LinearLayout sample=a.card();
            heading(a,sample,"Sample data");
            a.text(sample,"Sample connections only. No network reads or device controls in demo mode.",15,a.quiet,false);
            return;
        }
        String host=a.hosts.get(index);
        a.action(a.body,"Check compatibility",true,()->read(a,index,host,"Compatibility",null));
        a.route("Cooling & pool settings",R.drawable.route_controls,()->read(a,index,host,"Configuration","/api/system/info"));
        a.route("Review automatic cooling",R.drawable.route_controls,()->Review.start(a,false));
        a.route("Review a pool slot",R.drawable.route_controls,()->Review.start(a,true));
        a.text(a.body,"Endpoint explorer",20,a.ink,true).setPadding(0,a.dp(20),0,0);
        a.text(a.body,"Read one endpoint. Only recognized fields are shown.",14,a.quiet,false);
        JSONArray catalog=new JSONArray(Fleet.swift(8,new byte[0]));
        for(int i=0;i<catalog.length();i++) {
            JSONObject endpoint=catalog.getJSONObject(i);
            String path=endpoint.getString("path"),title=endpoint.getString("title");
            a.route(title,R.drawable.route_activity,()->read(a,index,host,title,path));
        }
        a.action(a.body,"Open device settings in browser",false,()->{
            new AlertDialog.Builder(a).setTitle("Open "+host+"?")
                .setMessage("Leave Hash Fleet for the miner’s HTTP interface. Changes there can interrupt mining. Check the device before changing settings.")
                .setNegativeButton("Cancel",null).setPositiveButton("Open",(d,w)->{
                    if(!valid(a,index,host)) return;
                    try { URL root=new URL(Fleet.endpoint(host),"/");
                        a.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(root.toString())));
                    } catch(IOException | android.content.ActivityNotFoundException ex) { a.toast("No browser available"); }
                }).show();
        });
    }

    private static void sections(MainActivity a, JSONObject item) throws JSONException {
        JSONArray sections=item.optJSONArray("sections");
        if(sections==null || sections.length()<5) {
            readings(a,"System & firmware",new String[]{"Firmware","ASIC model","Uptime","Mining paused"},
                item,item.optJSONObject("metrics"));
        }
        if(sections==null || sections.length()==0) {
            LinearLayout card=a.card();
            heading(a,card,"Electrical & clocks");
            a.text(card,"Not reported",15,a.quiet,false);
            JSONObject metrics=item.optJSONObject("metrics");
            readings(a,"Thermal & cooling",new String[]{"ASIC","Regulator","Fan"},item,metrics);
            readings(a,"Hashrate & performance",new String[]{"Frequency","Best share","Blocks"},item,metrics);
            return;
        }
        // Mirror the desktop's category picker on a phone. Keep a single-scroll
        // option, but don't bury the review actions below five expanded groups.
        LinearLayout[] cards = new LinearLayout[sections.length()];
        String[] names = new String[cards.length + 1];
        names[cards.length] = "All readings";
        Button picker = new Button(a);
        picker.setAllCaps(false);
        picker.setMinHeight(a.dp(48));
        a.body.addView(picker, -1, -2);
        for(int i=0;i<sections.length();i++) {
            JSONObject section=sections.getJSONObject(i);
            names[i] = section.optString("title", "Readings");
            LinearLayout card=a.card();
            cards[i] = card;
            heading(a,card,section.optString("title","Readings"));
            JSONArray rows=section.optJSONArray("rows");
            if(rows==null||rows.length()==0) a.text(card,"Not reported",15,a.quiet,false);
            else for(int r=0;r<rows.length();r++) {
                JSONObject row=rows.getJSONObject(r);
                a.pair(card,row.optString("label","Reading"),row.optString("value","Not reported"));
            }
            if("System & firmware".equals(section.optString("title"))) {
                a.pair(card,"ASIC model",reading("ASIC model",item,null));
                a.pair(card,"Mining paused",reading("Mining paused",item,item.optJSONObject("metrics")));
            }
            if("Hashrate & performance".equals(section.optString("title"))) {
                a.pair(card,"Best share",reading("Best share",item,null));
                a.pair(card,"Blocks",reading("Blocks",item,null));
            }
            JSONArray notes=section.optJSONArray("notes");
            if(notes==null) continue;
            for(int n=0;n<notes.length();n++) {
                String note=notes.optString(n,"");
                if(!note.isEmpty()) a.text(card,note,13,a.quiet,false);
            }
        }
        showCategory(picker, cards, names, 0);
        picker.setOnClickListener(view -> new AlertDialog.Builder(a).setTitle("Readings")
            .setSingleChoiceItems(names, (Integer) picker.getTag(), (dialog, selected) -> {
                showCategory(picker, cards, names, selected);
                dialog.dismiss();
            }).setNegativeButton("Cancel", null).show());
    }

    private static void showCategory(Button picker, LinearLayout[] cards, String[] names, int selected) {
        picker.setTag(selected);
        picker.setText("Readings: " + names[selected]);
        for (int i = 0; i < cards.length; i++) {
            boolean visible = selected == cards.length || selected == i;
            cards[i].setVisibility(visible ? android.view.View.VISIBLE : android.view.View.GONE);
        }
    }

    private static void readings(MainActivity a, String title, String[] labels, JSONObject item, JSONObject metrics) throws JSONException {
        LinearLayout card=a.card();
        heading(a,card,title);
        for(String label:labels) {
            String caption;
            switch(label) {
                case "ASIC": caption="Primary chip temp"; break;
                case "Regulator": caption="VR / regulator temp"; break;
                case "Fan": caption="Primary fan speed"; break;
                default: caption=label;
            }
            a.pair(card,caption,reading(label,item,metrics));
        }
    }
    private static void heading(MainActivity a, LinearLayout card, String title) {
        a.text(card,title,17,a.ink,true).setAccessibilityHeading(true);
    }
    private static String reading(String label, JSONObject item, JSONObject metrics) throws JSONException {
        switch(label) {
            case "Firmware": return item.optString("firmware","Not reported");
            case "ASIC model": return item.optString("model","Not reported");
            case "Best share": return item.optString("best","Not reported");
            case "Blocks": return item.optString("blocks","Not reported");
            default:
                return metrics==null ? "Not reported" : metrics.optString(label,"Not reported");
        }
    }

    private static boolean valid(MainActivity a,int index,String host) {
        return a.active && !a.demo && !a.isFinishing() && a.page.equals("Miner tools")
            && index==a.selected && index<a.hosts.size() && host.equals(a.hosts.get(index));
    }
    private static void read(MainActivity a,int index,String host,String title,String path) {
        if(!valid(a,index,host)||a.checking) return;
        a.checking=true;
        a.toast("Reading "+title);
        a.workers.submit(()->{
            String summary;
            try {
                URL base=Fleet.endpoint(host);
                if(path==null) {
                    Fleet.swift(1,Fleet.get(base));
                    summary="System information recognized.\n";
                    try { summary+=Fleet.swift(7,Fleet.get(new URL(base,"/api/system/asic"))); }
                    catch(IOException e) { summary+="ASIC configuration unavailable or not recognized."; }
                } else summary=decode(path,Fleet.get(new URL(base,path)),title.equals("Configuration"));
            } catch(Exception e) { summary="No verified response. The device may be offline or this endpoint may not be supported."; }
            String result=summary;
            a.runOnUiThread(()->{
                a.checking=false;
                if(valid(a,index,host)) showReadings(a,index,host,title,result);
            });
        });
    }
    // Render the filtered summary only. Transport and field allowlists remain in read/decode.
    private static void showReadings(MainActivity a,int index,String host,String title,String summary) {
        android.app.Dialog dialog=new android.app.Dialog(a);
        dialog.requestWindowFeature(android.view.Window.FEATURE_NO_TITLE);
        dialog.setTitle(title);
        LinearLayout panel=a.column();
        panel.setPadding(a.dp(18),a.dp(16),a.dp(18),a.dp(16));
        a.text(panel,title,22,a.ink,true).setAccessibilityHeading(true);
        boolean settings = title.equals("Configuration");
        a.text(panel,settings ? "Review changes before applying them to this miner." : "Read only",14,a.accent,true);
        ScrollView scroll=new ScrollView(a);
        LinearLayout values=a.column();
        values.setPadding(0,a.dp(10),0,a.dp(12));
        scroll.addView(values);
        panel.addView(scroll,new LinearLayout.LayoutParams(-1,-2,1));
        for(String line:summary.split("\n")) {
            int separator=line.indexOf(": ");
            if(separator>0) a.pair(values,line.substring(0,separator),line.substring(separator+2));
            else if(!line.isEmpty()) a.text(values,line,15,a.ink,false);
        }
        if (settings) {
            a.action(panel,"Review automatic cooling",true,()->edit(a,index,host,dialog,false));
            a.action(panel,"Review a pool slot",false,()->edit(a,index,host,dialog,true));
        }
        a.action(panel,"Close",!settings,dialog::dismiss);
        dialog.setContentView(panel);
        android.view.Window window=dialog.getWindow();
        window.setBackgroundDrawable(a.rounded(a.surface,a.border));
        window.setLayout(Math.min(a.dp(480),a.getResources().getDisplayMetrics().widthPixels-a.dp(36)),-2);
        dialog.show();
    }
    private static void edit(MainActivity a,int index,String host,android.app.Dialog dialog,boolean pool) {
        dialog.dismiss();
        if (valid(a,index,host)) Review.start(a,pool);
    }
    private static String decode(String path,byte[] bytes,boolean configuration) throws Exception {
        if(path.equals("/api/system/asic")) return Fleet.swift(7,bytes);
        StringBuilder s=new StringBuilder();
        if(path.equals("/api/system/scoreboard")) {
            JSONArray entries=new JSONArray(Fleet.swift(6,bytes));
            for(int i=0;i<entries.length();i++) {
                JSONObject entry=entries.getJSONObject(i);
                s.append(i+1).append(". Difficulty ").append(entry.getDouble("difficulty")).append("\n")
                    .append(new Date(1000L*entry.getLong("time"))).append("\n\n");
            }
            return entries.length()==0 ? "No ranked shares yet." : s.toString();
        }
        JSONObject data=new JSONObject(new String(bytes,StandardCharsets.UTF_8));
        if(path.equals("/api/system/info")) {
            JSONObject reading=new JSONObject(Fleet.swift(1,bytes));
            if(configuration) {
                for(String key:new String[]{"autofanspeed","temptarget","minFanSpeed","manualFanSpeed","stratumPort","fallbackStratumPort","primaryPoolIndex","isUsingFallbackStratum"}) {
                    Object v=data.opt(key);
                    if(v instanceof Number||v instanceof Boolean) s.append(key).append(": ").append(v).append("\n");
                }
            } else {
                JSONObject m=reading.getJSONObject("metrics");
                for(String key:new String[]{"Hashrate","Power","ASIC","Fan","Frequency","Accepted","Rejected"})
                    s.append(key).append(": ").append(m.getString(key)).append("\n");
            }
        } else if(path.equals("/api/theme")) {
            for(String key:new String[]{"colorScheme","theme","primaryColor","accentColor"}) {
                String v=data.optString(key,"");
                if(v.matches("(?i)dark|light|system|#[0-9a-f]{6,8}")) s.append(key).append(": ").append(v).append("\n");
            }
        } else {
            for(String key:new String[]{"timestamps","hashrate","hashRate","power","temp","statistics","values"}) {
                JSONArray list=data.optJSONArray(key);
                if(list!=null) s.append(key).append(": ").append(list.length()).append(" entries\n");
            }
        }
        return s.length()==0 ? "No supported fields reported." : s.toString();
    }
}
