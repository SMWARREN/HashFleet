package app.hashfleet.preview;

/** A check may only publish in the same uninterrupted background interval it started in. */
final class CheckWindow {
    private int visible;
    private Object interval = new Object();

    synchronized void activityStarted() {
        visible++;
        interval = null;
    }

    synchronized void activityStopped() {
        if (--visible == 0) interval = new Object();
    }

    synchronized Object current() {
        return interval;
    }
}
