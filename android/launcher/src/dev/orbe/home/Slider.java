package dev.orbe.home;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;

/** Barra grossa no estilo da barra de volume: a parte preenchida vai até o dedo. */
final class Slider extends View {
    interface Listener { void changed(int value, boolean done); }

    private final int min, max;
    private int value;
    private Listener listener;
    private int[] stops = {};     // valores onde a barra "gruda" (ex.: os 3 pontos do vidro)
    private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG),
        glyph = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();

    Slider(Context c, int min, int max, int value) {
        super(c);
        this.min = min;
        this.max = max;
        this.value = Ui.clamp(value, min, max);
    }

    void setListener(Listener l) { listener = l; }

    void setStops(int... v) { stops = v; invalidate(); }

    @Override protected void onMeasure(int w, int h) {
        setMeasuredDimension(MeasureSpec.getSize(w), Ui.dp(52));
    }

    @Override protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight(), rad = h / 2f;
        track.setColor(Ui.FILL);
        fill.setColor(Ui.TEXT);
        glyph.setColor(Ui.SHEET | 0xFF000000);
        r.set(0, 0, w, h);
        c.drawRoundRect(r, rad, rad, track);
        float f = (value - min) / (float) (max - min);
        r.set(0, 0, h + f * (w - h), h);
        c.drawRoundRect(r, rad, rad, fill);
        // Pontinhos das paradas, por cima (somem quando a parte preenchida passa por eles)
        float end = h + f * (w - h);
        for (int st : stops) {
            float x = rad + (st - min) / (float) (max - min) * (w - h);
            if (x > end - rad) { glyph.setColor(Ui.TEXT2); c.drawCircle(x, rad, Ui.dp(2.5f), glyph); }
        }
        glyph.setColor(Ui.SHEET | 0xFF000000);
        // Ícone dentro da ponta esquerda: um quadradinho que cresce com o valor
        float s = Ui.dp(12) + f * Ui.dp(10), cx = rad, cy = rad;
        r.set(cx - s / 2, cy - s / 2, cx + s / 2, cy + s / 2);
        c.drawRoundRect(r, s * 0.3f, s * 0.3f, glyph);
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        int a = e.getActionMasked();
        if (a == MotionEvent.ACTION_DOWN) getParent().requestDisallowInterceptTouchEvent(true);
        if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_MOVE || a == MotionEvent.ACTION_UP) {
            float h = getHeight();
            float f = (e.getX() - h / 2f) / Math.max(1f, getWidth() - h);
            int v = Ui.clamp(Math.round(min + f * (max - min)), min, max);
            boolean stop = v == min || v == max;
            for (int st : stops) if (Math.abs(v - st) <= (max - min) / 25) { v = st; stop = true; }
            if (v != value) {
                if (stop) performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
                value = v;
                invalidate();
                if (listener != null) listener.changed(value, false);
            }
            if (a == MotionEvent.ACTION_UP && listener != null) listener.changed(value, true);
            return true;
        }
        return a == MotionEvent.ACTION_CANCEL;
    }
}
