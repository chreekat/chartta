package net.chreekat.chartta.haskell;

import android.animation.ObjectAnimator;
import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.text.InputFilter;
import android.text.InputType;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.KeyEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.TextView;
import katdroid.HaskellListener;

/**
 * Where text is typed for a prompt that Haskell drew: see Phone/Field.hs. It
 * lies in the same frame as the drawing. Lengths are in dp.
 */
public final class Field extends EditText {
    private static final class Teller extends HaskellListener implements TextView.OnEditorActionListener {
        Teller(Context from) {
            super(from);
        }

        /** The keyboard stays until the prompt goes. */
        @Override
        public boolean onEditorAction(TextView field, int action, KeyEvent key) {
            if (key == null || key.getAction() == KeyEvent.ACTION_DOWN) tell(30, field.getText().toString());
            return true;
        }
    }

    private final float density;
    private final InputMethodManager keyboard;

    public Field(Context context) {
        super(context);
        density = getResources().getDisplayMetrics().density;
        keyboard = context.getSystemService(InputMethodManager.class);
        setVisibility(GONE);
        setTypeface(Drawing.typeface(context));
        setIncludeFontPadding(false);
        setPadding(0, 0, 0, 0);
        setBackground(null);
        setGravity(Gravity.CENTER_VERTICAL);
        setSingleLine(true);
        setImeOptions(EditorInfo.IME_ACTION_DONE | EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_FLAG_NO_FULLSCREEN);
        setOnEditorActionListener(new Teller(context));
    }

    /** Begins anew with this text, of at most so many characters, all uppercase. */
    public void ask(String text, int most, boolean digits) {
        setInputType(InputType.TYPE_CLASS_TEXT
                | InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS
                | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        // Only as to the keyboard: letters that are there already stay.
        if (digits) setRawInputType(InputType.TYPE_CLASS_NUMBER);
        setFilters(new InputFilter[] {new InputFilter.AllCaps(), new InputFilter.LengthFilter(most)});
        setText(text);
        setSelection(getText().length());
        setVisibility(VISIBLE);
        requestFocus();
        keyboard.restartInput(this);
        // Once this is laid out, as Android shows no keyboard for a view without a place.
        post(new Runnable() {
            @Override
            public void run() {
                keyboard.showSoftInput(Field.this, 0);
            }
        });
    }

    /** With letters of this size and color. */
    public void place(double left, double top, double width, double height, double size, int color) {
        setTextSize(TypedValue.COMPLEX_UNIT_PX, (float) size * density);
        setTextColor(color);
        if (Build.VERSION.SDK_INT >= 29) {
            GradientDrawable cursor = new GradientDrawable();
            cursor.setColor(color);
            cursor.setSize(Math.round(2 * density), 0);
            setTextCursorDrawable(cursor);
        }
        FrameLayout.LayoutParams at = new FrameLayout.LayoutParams(pixels(width), pixels(height));
        at.gravity = Gravity.TOP | Gravity.LEFT;
        at.leftMargin = pixels(left);
        at.topMargin = pixels(top);
        setLayoutParams(at);
    }

    public void away() {
        keyboard.hideSoftInputFromWindow(getWindowToken(), 0);
        clearFocus();
        setVisibility(GONE);
    }

    /** What was entered won't do. */
    public void refuse() {
        performHapticFeedback(HapticFeedbackConstants.LONG_PRESS);
        float far = 8 * density;
        ObjectAnimator.ofFloat(this, "translationX", 0, far, -0.8f * far, 0.6f * far, -0.4f * far, 0.2f * far, 0)
                .setDuration(400)
                .start();
    }

    private int pixels(double length) {
        return (int) Math.round(length * density);
    }
}
