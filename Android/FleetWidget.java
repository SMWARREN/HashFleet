package app.hashfleet.preview;

import android.app.PendingIntent;
import android.appwidget.*;
import android.content.*;
import android.content.pm.*;
import android.graphics.drawable.Icon;
import android.widget.RemoteViews;
import java.util.*;
import org.json.*;

public final class FleetWidget extends AppWidgetProvider {
    static void publish(MainActivity a) {
        String total = "Open fleet";
        try {
            JSONObject summary=Fleet.totals(a.readings());
            if (a.readings().length()>0) total=summary.getString("rate")+" · "+summary.getString("power");
        } catch (Exception ignored) { total="Unavailable"; }
        String stamp=a.demo?"Simulated readings":"Last check: "+java.text.DateFormat.getDateTimeInstance(3,3).format(new Date());
        a.prefs.edit().putString("summary",total).putString("stamp",stamp).apply();
        AppWidgetManager manager=AppWidgetManager.getInstance(a);
        update(a,manager,manager.getAppWidgetIds(new ComponentName(a,FleetWidget.class)));
    }
    @Override public void onUpdate(Context c, AppWidgetManager manager, int[] ids) { update(c,manager,ids); }
    static void update(Context c, AppWidgetManager manager,int[] ids) {
        SharedPreferences prefs=c.getSharedPreferences("local",0);
        RemoteViews views=new RemoteViews(c.getPackageName(),R.layout.fleet_widget);
        views.setTextViewText(R.id.total,prefs.getString("summary","Open fleet"));
        views.setTextViewText(R.id.stamp,prefs.getString("stamp","Tap to refresh"));
        views.setOnClickPendingIntent(R.id.widget,PendingIntent.getActivity(c,0,new Intent(c,MainActivity.class),PendingIntent.FLAG_IMMUTABLE));
        for(int id:ids) manager.updateAppWidget(id,views);
    }
    static void shortcuts(MainActivity a) {
        ShortcutManager manager=a.getSystemService(ShortcutManager.class);
        if(manager==null || manager.isRateLimitingActive() || !manager.getDynamicShortcuts().isEmpty()) return;
        List<ShortcutInfo> entries=new ArrayList<>();
        for(String page:new String[]{"Activity","Energy & efficiency","App settings"}) {
            if(entries.size()>=manager.getMaxShortcutCountPerActivity()) break;
            entries.add(new ShortcutInfo.Builder(a,page).setShortLabel(page)
                .setIcon(Icon.createWithResource(a,R.drawable.icon))
                .setIntent(new Intent(a,MainActivity.class).setAction(Intent.ACTION_VIEW).putExtra("shortcut",page)).build());
        }
        manager.setDynamicShortcuts(entries);
    }
}
