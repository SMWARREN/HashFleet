package app.hashfleet.preview;

import android.app.AlertDialog;
import android.text.InputType;
import android.widget.*;
import java.io.IOException;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import org.json.*;

final class Insights {
    private static String format(String pattern, double value) { return String.format(Locale.US,pattern,value); }
    private static double total(MainActivity a,String field) {
        double sum=0; boolean any=false;
        JSONArray rows=a.readings();
        for(int i=0;i<rows.length();i++) {
            if(rows.optJSONObject(i).optBoolean("cpu")) continue;
            double n=rows.optJSONObject(i).optDouble(field,Double.NaN);
            if(Double.isFinite(n)&&n>=0) { sum+=n; any=true; }
        }
        return any ? sum : Double.NaN;
    }
    private static void numeric(MainActivity a, String label, String key, double min, double max) {
        EditText field=new EditText(a);
        field.setInputType(InputType.TYPE_CLASS_NUMBER|InputType.TYPE_NUMBER_FLAG_DECIMAL);
        field.setSingleLine(true);
        field.setText(a.prefs.getString(key,""));
        AlertDialog dialog=new AlertDialog.Builder(a).setTitle(label).setView(field).setNegativeButton("Cancel",null)
            .setPositiveButton("Save",null).show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            try {
                double value=Double.parseDouble(field.getText().toString().trim().replace(',','.'));
                if(!(value>=min && value<=max)) throw new NumberFormatException();
                a.prefs.edit().putString(key,Double.toString(value)).putString(key+".source","Manual input").apply();
                dialog.dismiss(); a.render();
            } catch(NumberFormatException ex) { field.setError("Enter a number between "+min+" and "+max); }
        });
    }
    static void energy(MainActivity a) throws JSONException, IOException {
        Pages.title(a,"Energy & efficiency",a.demo ? "Sample power · Editable estimate" : "Based on reported power only");
        LinearLayout card=a.card();
        JSONObject stats=Fleet.totals(a.readings());
        a.pair(card,"Power",stats.getString("power"));
        a.pair(card,"Efficiency",stats.getString("efficiency"));
        a.text(card,stats.getString("coverage"),13,a.quiet,false);
        double watts=total(a,"watts");
        String key=a.demo ? "demo.price" : "price";
        String price=a.prefs.getString(key,a.demo?"0.15":"");
        String currency=a.prefs.getString(key+".currency","USD");
        a.action(a.body,price.isEmpty()?"Set electricity rate":price+" "+currency+" per kWh",true,() -> numeric(a,"Price per kWh",key,0,100000));
        String[] currencies={"USD","EUR","GBP","CAD","AUD","NZD","JPY","INR","BRL","CHF","ZAR","SEK"};
        a.action(a.body,"Billing currency: "+currency,false,() -> new AlertDialog.Builder(a).setTitle("Units only · No conversion")
            .setItems(currencies,(d,i)->{a.prefs.edit().putString(key+".currency",currencies[i]).apply(); a.render();}).show());
        if(Double.isFinite(watts)) {
            LinearLayout forecast=a.card();
            double kwh=watts*24/1000;
            a.pair(forecast,"Daily energy",format("%.3f kWh",kwh));
            if(!price.isEmpty()) for(int days:new int[]{1,30,365})
                a.pair(forecast,days==1?"Daily cost":days+" days",format("%.2f ",kwh*days*Double.parseDouble(price))+currency);
            a.text(forecast,"Projection at constant power, not a utility bill. Missing miners are excluded.",14,a.quiet,false);
        }
        EnergyHistory.show(a, price, currency);
    }
    static void network(MainActivity a) throws IOException, JSONException {
        String[] coins={"BTC","BCH","XEC","DGB"};
        String coin=a.prefs.getString("coin","BTC");
        String key=(a.demo?"sample.":"manual.")+coin;
        Pages.title(a,"Network insights",a.demo?"Offline samples · No public requests":"Solo odds for SHA-256 miners");
        a.action(a.body,"Coin: "+coin,false,() -> new AlertDialog.Builder(a).setTitle("Display only")
            .setItems(coins,(d,i)->{ a.prefs.edit().putString("coin",coins[i]).apply(); a.render(); }).show());
        String difficulty=a.prefs.getString(key,a.demo ? (coin.equals("BTC")?"120000000000000":coin.equals("BCH")?"400000000000":"30000000000") : "");
        double rate=total(a,"rate");
        LinearLayout data=a.card();
        a.pair(data,"Fleet",Fleet.totals(a.readings()).getString("rate"));
        a.pair(data,"Difficulty",difficulty.isEmpty()?"Not set":format("%,.2f",Double.parseDouble(difficulty)));
        a.text(data,a.prefs.getString(key+".source",a.demo?"Simulated difficulty":"Manual input"),14,a.quiet,false);
        a.action(a.body,"Enter difficulty",false,() -> numeric(a,"Network difficulty",key,0.000001,1e25));
        if(!a.demo) a.action(a.body,"Fetch public difficulty",false,() -> fetch(a,coin,key));
        if(!difficulty.isEmpty() && Double.isFinite(rate) && rate > 0) {
            String input=new JSONArray().put(rate).put(Double.parseDouble(difficulty)).toString();
            JSONArray odds=new JSONArray(Fleet.swift(5,input.getBytes(StandardCharsets.UTF_8)));
            LinearLayout panel=a.card();
            a.text(panel,"Chance of at least one block",17,a.ink,true);
            int i=0;
            for(int days:new int[]{1,7,30,365}) {
                double p=odds.getDouble(i++)*100;
                a.pair(panel,days==1?"24 hours":days+" days",p>0 && p<0.0001?format("%.3g%%",p):format("%.4f%%",p));
            }
            a.text(panel,"Assumes constant difficulty and reported hashrate. This is not a payout prediction.",14,a.quiet,false);
        } else a.text(a.card(), rate == 0 ? "0% at the reported zero hashrate." : "Enter difficulty and connect a miner to calculate solo odds.",15,a.quiet,false);
        if (!difficulty.isEmpty()) {
            LinearLayout perMiner = a.card();
            a.text(perMiner, "24-hour chance by miner", 18, a.ink, true).setAccessibilityHeading(true);
            JSONArray readings = a.readings();
            for (int index = 0; index < readings.length(); index++) {
                if (a.isCPU(index)) continue;
                double gh = readings.getJSONObject(index).optDouble("rate", Double.NaN);
                String chance = "Not reported";
                if (Double.isFinite(gh) && gh > 0) {
                    String input = new JSONArray().put(gh).put(Double.parseDouble(difficulty)).toString();
                    double p = new JSONArray(Fleet.swift(5, input.getBytes(StandardCharsets.UTF_8))).getDouble(0) * 100;
                    chance = format(p > 0 && p < 0.0001 ? "%.3g%%" : "%.4f%%", p);
                } else if (gh == 0) chance = "0%";
                a.pair(perMiner, a.nameAt(index), chance);
            }
        }
        Pools.controls(a);
    }
    static void fetch(MainActivity a,String coin,String key) {
        boolean btc=coin.equals("BTC"), dgb=coin.equals("DGB");
        String source=btc?"mempool.space":dgb?"dgb-sha.solopool.org":"api.blockchair.com";
        String path=btc?"/api/v1/mining/hashrate/3d":dgb?"/api/stats":coin.equals("BCH")?"/bitcoin-cash/stats":"/ecash/stats";
        new AlertDialog.Builder(a).setTitle("Contact "+source+"?")
            .setMessage("One public request reveals your public IP. No local addresses, wallet or readings are sent. This replaces the displayed difficulty.")
            .setNegativeButton("Cancel",null).setPositiveButton("Fetch",(d,w)-> {
                if(a.demo || !a.active) return;
                a.toast("Fetching "+coin+" difficulty");
                a.workers.submit(()-> {
                    try {
                        byte[] response=Fleet.get(new URL("https://"+source+path));
                        double value=Double.parseDouble(Fleet.swift(btc?22:dgb?24:23,response));
                        if(!Double.isFinite(value)||value<=0) throw new IOException();
                        a.runOnUiThread(()->{
                            if(!a.active||a.demo||!a.page.equals("Network insights")||!coin.equals(a.prefs.getString("coin","BTC"))) return;
                            a.prefs.edit().putString(key,Double.toString(value)).putString(key+".source",source+" · "+new java.util.Date()).apply();a.render();
                        });
                    } catch(Exception ex) { a.runOnUiThread(()->{ if(a.active) a.toast("Could not verify difficulty. Previous value retained."); }); }
                });
            }).show();
    }
}
