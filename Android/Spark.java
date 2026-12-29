package app.hashfleet.preview;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.view.View;
import org.json.JSONArray;
import org.json.JSONObject;

/** Small hashrate or power line. Null and missing points break the line instead of becoming zero. */
final class Spark extends View {
    private final JSONArray points;
    private final String key;
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);

    Spark(MainActivity activity, JSONArray points, String key) {
        super(activity);
        this.points = points;
        this.key = key;
        stroke.setColor(activity.accent);
        stroke.setStrokeWidth(activity.dp(2));
        stroke.setStyle(Paint.Style.STROKE);
        setContentDescription(points.length() + " " + key + " readings");
    }

    @Override protected void onDraw(Canvas canvas) {
        double high = 0, low = Double.MAX_VALUE;
        int count = 0;
        for (int i = 0; i < points.length(); i++) {
            JSONObject point = points.optJSONObject(i);
            if (point == null || !point.has(key) || point.isNull(key)) continue;
            double value = point.optDouble(key, Double.NaN);
            if (!Double.isFinite(value) || value < 0) continue;
            high = Math.max(high, value);
            low = Math.min(low, value);
            count++;
        }
        if (count < 2) return;
        Path path = new Path();
        boolean start = true;
        int width = getWidth(), height = getHeight();
        float pad = height * 0.12f;
        for (int i = 0; i < points.length(); i++) {
            JSONObject point = points.optJSONObject(i);
            double value = point == null ? Double.NaN : point.optDouble(key, Double.NaN);
            if (!Double.isFinite(value) || value < 0) { start = true; continue; }
            float x = points.length() == 1 ? width / 2f : (float) i * width / (points.length() - 1);
            float y = high == low ? height / 2f : pad + (float) ((high - value) / (high - low)) * (height - pad * 2);
            if (start) path.moveTo(x, y); else path.lineTo(x, y);
            start = false;
        }
        canvas.drawPath(path, stroke);
    }
}
