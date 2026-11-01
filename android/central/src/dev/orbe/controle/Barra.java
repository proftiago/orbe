package dev.orbe.controle;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.view.MotionEvent;
import android.view.View;

/** Barra vertical grossa (brilho, volume) no estilo do ColorOS: enche de baixo para cima,
 *  o ícone fica embaixo e escurece quando a parte cheia passa por ele. */
final class Barra extends View {
    interface Listener { void changed(float v, boolean done); }

    private float value;                // 0–1
    private Listener listener;
    private final Drawable icon;
    private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG),
        edge = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();
    private final Path clip = new Path();
    private float downY, downV;

    Barra(Context c, Drawable icon, float value) {
        super(c);
        this.icon = icon;
        this.value = value;
        track.setColor(Ui.GLASS);
        fill.setColor(0xF2FFFFFF);
        edge.setStyle(Paint.Style.STROKE);
        edge.setStrokeWidth(Math.max(1, Ui.dp(0.8f)));
        edge.setColor(Ui.GLASS_EDGE);
    }

    void setListener(Listener l) { listener = l; }

    void setValue(float v) { value = Math.max(0f, Math.min(1f, v)); invalidate(); }

    @Override protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight(), rad = Math.min(w / 2f, Ui.dp(26));
        r.set(0, 0, w, h);
        clip.reset();
        clip.addRoundRect(r, rad, rad, Path.Direction.CW);
        c.save();
        c.clipPath(clip);
        c.drawRect(r, track);
        float top = h - value * h;
        c.drawRect(0, top, w, h, fill);
        c.restore();
        c.drawRoundRect(r, rad, rad, edge);
        if (icon != null) {
            int s = Ui.dp(26), x = Math.round((w - s) / 2f), y = Math.round(h - s - Ui.dp(16));
            icon.setBounds(x, y, x + s, y + s);
            // Ícone escuro sobre a parte branca, claro sobre o vidro
            icon.setTint(top < y + s / 2f ? 0xFF1C1C1E : Ui.WHITE);
            icon.draw(c);
        }
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                getParent().requestDisallowInterceptTouchEvent(true);
                downY = e.getY();
                downV = value;
                return true;
            case MotionEvent.ACTION_MOVE:
            case MotionEvent.ACTION_UP: {
                // Arrasta relativo (como no ColorOS): não pula para onde o dedo tocou
                float v = Math.max(0f, Math.min(1f, downV + (downY - e.getY()) / getHeight()));
                boolean edgeHit = (v == 0f || v == 1f) && v != value;
                value = v;
                invalidate();
                if (edgeHit) Ui.haptic(this);
                if (listener != null) listener.changed(v, e.getActionMasked() == MotionEvent.ACTION_UP);
                return true;
            }
            case MotionEvent.ACTION_CANCEL:
                if (listener != null) listener.changed(value, true);
                return true;
        }
        return false;
    }
}
