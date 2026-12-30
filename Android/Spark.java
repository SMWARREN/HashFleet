package app.hashfleet.preview;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.View;
import org.json.JSONArray;
import org.json.JSONObject;

/** Windowed readings use elapsed time; the archive's ordered daily buckets keep equally spaced dates. */
final class Spark extends View {
    private final double[] values, positions;
    private final boolean[] connected;
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private double low = Double.POSITIVE_INFINITY, high = Double.NEGATIVE_INFINITY;

    Spark(MainActivity activity, JSONArray points, String key) {
        this(activity, points, key, 0, 0);
    }

    Spark(MainActivity activity, JSONArray points, String key, long start, long end) {
        super(activity);
        int length = points.length();
        values = new double[length];
        positions = new double[length];
        connected = new boolean[length];
        long previousTime = 0;
        int count = 0;
        for (int i = 0; i < length; i++) {
            JSONObject point = points.optJSONObject(i);
            values[i] = HistorySeries.value(point, key);
            long time = point == null ? 0 : point.optLong("observed", 0);
            positions[i] = end > start ? (time - start) / (double) (end - start)
                : length == 1 ? 0.5 : (double) i / (length - 1);
            connected[i] = i > 0 && Double.isFinite(values[i - 1])
                && (time == 0 || (time >= previousTime && time - previousTime <= 120_000L));
            previousTime = time;
            if (!Double.isFinite(values[i])) continue;
            low = Math.min(low, values[i]);
            high = Math.max(high, values[i]);
            count++;
        }
        stroke.setColor(activity.accent);
        stroke.setStrokeWidth(activity.dp(2));
        stroke.setStrokeCap(Paint.Cap.ROUND);
        setContentDescription(count + " " + key + " readings");
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float pad = stroke.getStrokeWidth();
        float width = Math.max(0, getWidth() - 2 * pad), height = Math.max(0, getHeight() - 2 * pad);
        float lastX = 0, lastY = 0;
        for (int i = 0; i < values.length; i++) {
            if (!Double.isFinite(values[i])) continue;
            float x = pad + (float) positions[i] * width;
            float y = high == low ? getHeight() / 2f : pad + (float) ((high - values[i]) / (high - low)) * height;
            if (connected[i]) canvas.drawLine(lastX, lastY, x, y, stroke);
            canvas.drawCircle(x, y, pad, stroke); // Isolated observations are visible, including zero.
            lastX = x;
            lastY = y;
        }
    }
}
