package net.chreekat.chartta.haskell;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.os.Build;
import android.os.SystemClock;
import android.view.Choreographer;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import katdroid.HaskellListener;

/**
 * Shows a drawing that Haskell made and tells it of the fingers: see
 * Phone/Overlay.hs. Lengths are in dp and times in seconds since the phone
 * started, its sleep left out but for the clock.
 */
public final class Overlay extends View {
    private static final class Teller extends HaskellListener {
        Teller(Context from) {
            super(from);
        }

        void say(int number, double... what) {
            tell(number, what);
        }
    }

    private final Teller teller;
    private final float density;
    private final Runnable clock = new Runnable() {
        @Override
        public void run() {
            postDelayed(this, 1000);
            teller.say(3, SystemClock.elapsedRealtimeNanos() / 1e9);
        }
    };
    private Drawing drawing;

    public Overlay(Context context) {
        super(context);
        teller = new Teller(context);
        density = getResources().getDisplayMetrics().density;
    }

    /** Shows this instead. */
    public void draw(Drawing drawing) {
        this.drawing = drawing;
        invalidate();
    }

    public void nextFrame() {
        Choreographer.getInstance().postFrameCallback(new Choreographer.FrameCallback() {
            @Override
            public void doFrame(long nanoseconds) {
                teller.say(2, nanoseconds / 1e9);
            }
        });
    }

    /** The clock ticks only while this can be seen, and not once its activity is gone. */
    @Override
    protected void onWindowVisibilityChanged(int visibility) {
        super.onWindowVisibilityChanged(visibility);
        removeCallbacks(clock);
        if (visibility == VISIBLE) clock.run();
    }

    /** Before Android 11 it doesn't say where the keyboard is, but can make the window smaller. */
    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        if (Build.VERSION.SDK_INT < 30) {
            ((Activity) getContext()).getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE);
            return;
        }
        // The frame around this keeps the insets for itself.
        getRootView().setOnApplyWindowInsetsListener(new OnApplyWindowInsetsListener() {
            @Override
            public WindowInsets onApplyWindowInsets(View root, WindowInsets insets) {
                int keyboard = insets.getInsets(WindowInsets.Type.ime()).bottom;
                int bars = insets.getInsets(WindowInsets.Type.systemBars()).bottom;
                teller.say(4, Math.max(0, keyboard - bars) / density);
                return root.onApplyWindowInsets(insets);
            }
        });
    }

    @Override
    protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
        teller.say(0, width / density, height / density);
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        int fingers = event.getPointerCount();
        double[] told = new double[3 + 3 * fingers];
        told[0] = event.getActionMasked();
        told[1] = event.getPointerId(event.getActionIndex());
        told[2] = event.getEventTime() / 1e3;
        for (int i = 0; i < fingers; i++) {
            told[3 + 3 * i] = event.getPointerId(i);
            told[4 + 3 * i] = event.getX(i) / density;
            told[5 + 3 * i] = event.getY(i) / density;
        }
        teller.say(1, told);
        return true;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        if (drawing != null) drawing.paint(canvas);
    }
}
