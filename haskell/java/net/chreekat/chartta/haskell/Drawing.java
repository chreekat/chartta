package net.chreekat.chartta.haskell;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.util.DisplayMetrics;

/** Plays back what encode in Chartta/Drawing.hs gives. Lengths are in dp. */
public final class Drawing {
    private final DisplayMetrics display;
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint letters = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG | Paint.LINEAR_TEXT_FLAG);
    private final Path path = new Path();
    private final double[] numbers;
    private final String[] texts;

    public Drawing(Context context, double[] numbers, String[] texts) {
        display = context.getResources().getDisplayMetrics();
        line.setStyle(Paint.Style.STROKE);
        letters.setTypeface(typeface(context));
        this.numbers = numbers;
        this.texts = texts;
    }

    private static Typeface typeface;

    private static Typeface typeface(Context context) {
        if (typeface == null) typeface = Typeface.createFromAsset(context.getAssets(), "CharttaMono-Bold.ttf");
        return typeface;
    }

    /** As a picture of this size, sharp on this display. */
    public Bitmap picture(double width, double height) {
        Bitmap picture = Bitmap.createBitmap(
                display,
                (int) Math.ceil(width * display.density),
                (int) Math.ceil(height * display.density),
                Bitmap.Config.ARGB_8888);
        paint(new Canvas(picture));
        return picture;
    }

    public void paint(Canvas canvas) {
        canvas.scale(display.density, display.density);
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
                    i = follow(i + 2);
                    canvas.drawPath(path, line);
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
                case 5:
                    fill.setColor(color(i));
                    i = follow(i + 1);
                    canvas.drawPath(path, fill);
                    break;
                default:
                    throw new IllegalArgumentException("no such shape");
            }
        }
    }

    /** Has the path go through the points whose number is at i, and says what comes after them. */
    private int follow(int i) {
        int points = (int) numbers[i++];
        path.rewind();
        path.moveTo(at(i), at(i + 1));
        for (int point = 1; point < points; point++) path.lineTo(at(i + 2 * point), at(i + 2 * point + 1));
        return i + 2 * points;
    }

    private float at(int i) {
        return (float) numbers[i];
    }

    private int color(int i) {
        return (int) (long) numbers[i];
    }
}
