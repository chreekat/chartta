package net.chreekat.chartta.haskell;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.view.Choreographer;
import android.view.MotionEvent;
import android.view.View;
import katdroid.HaskellListener;

/**
 * Shows a drawing that Haskell made and tells it of the fingers: see
 * Phone/Overlay.hs. Lengths are in dp and times in seconds since the phone
 * started, but for sleep.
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
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint letters = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG | Paint.LINEAR_TEXT_FLAG);
    private final Path path = new Path();
    private final Runnable clock = new Runnable() {
        @Override
        public void run() {
            postDelayed(this, 1000);
            teller.say(3, System.nanoTime() / 1e9);
        }
    };
    private double[] numbers = {};
    private String[] texts = {};

    public Overlay(Context context) {
        super(context);
        teller = new Teller(context);
        density = getResources().getDisplayMetrics().density;
        line.setStyle(Paint.Style.STROKE);
        letters.setTypeface(Typeface.createFromAsset(context.getAssets(), "CharttaMono-Bold.ttf"));
    }

    /** Shows this instead: what encode in Chartta/Drawing.hs gives. */
    public void draw(double[] numbers, String[] texts) {
        this.numbers = numbers;
        this.texts = texts;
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

    /** Ticks only while it can be seen, as also when its activity is gone. */
    @Override
    protected void onWindowVisibilityChanged(int visibility) {
        super.onWindowVisibilityChanged(visibility);
        removeCallbacks(clock);
        if (visibility == VISIBLE) clock.run();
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
        canvas.scale(density, density);
        int text = 0;
        int i = 0;
        while (i < numbers.length) {
            switch ((int) numbers[i++]) {
                case 0: {
                    float left = at(i), baseline = at(i + 1), size = at(i + 2);
                    int ink = color(i + 3), paper = color(i + 4);
                    letters.setTextSize(size);
                    if (paper != 0) {
                        fill.setColor(paper);
                        canvas.drawRect(left, at(i + 5), left + letters.measureText(texts[text]), at(i + 6), fill);
                    }
                    letters.setColor(ink);
                    canvas.drawText(texts[text++], left, baseline, letters);
                    i += 7;
                    break;
                }
                case 1: {
                    float left = at(i), top = at(i + 1), right = at(i + 2), bottom = at(i + 3);
                    float radius = at(i + 4), width = at(i + 7), half = width / 2;
                    if (color(i + 5) != 0) {
                        fill.setColor(color(i + 5));
                        canvas.drawRoundRect(left, top, right, bottom, radius, radius, fill);
                    }
                    if (color(i + 6) != 0) {
                        line.setColor(color(i + 6));
                        line.setStrokeWidth(width);
                        float around = Math.max(0, radius - half);
                        canvas.drawRoundRect(left + half, top + half, right - half, bottom - half, around, around, line);
                    }
                    i += 8;
                    break;
                }
                case 2: {
                    line.setColor(color(i));
                    line.setStrokeWidth(at(i + 1));
                    int points = (int) numbers[i + 2];
                    i += 3;
                    path.rewind();
                    path.moveTo(at(i), at(i + 1));
                    for (int point = 1; point < points; point++) path.lineTo(at(i + 2 * point), at(i + 2 * point + 1));
                    canvas.drawPath(path, line);
                    i += 2 * points;
                    break;
                }
                case 3:
                    canvas.save();
                    canvas.clipRect(at(i), at(i + 1), at(i + 2), at(i + 3));
                    i += 4;
                    break;
                case 4:
                    canvas.restore();
                    break;
                default:
                    throw new IllegalArgumentException("no such shape");
            }
        }
    }

    private float at(int i) {
        return (float) numbers[i];
    }

    private int color(int i) {
        return (int) (long) numbers[i];
    }
}
