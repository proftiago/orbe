package dev.orbe.home;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;

/** Enquadrar o papel de parede: arrasta e faz pinça; a foto sempre cobre a tela inteira. */
final class WallEdit extends View {
    final Bitmap src;
    private final Matrix m = new Matrix();
    private final Paint p = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
    private final ScaleGestureDetector sg;
    private float lastX, lastY, minScale = 1f, scale = 1f;
    private boolean ready;

    WallEdit(Home h, Bitmap b) {
        super(h);
        src = b;
        sg = new ScaleGestureDetector(h, new ScaleGestureDetector.SimpleOnScaleGestureListener() {
            @Override public boolean onScale(ScaleGestureDetector d) {
                float f = Math.max(minScale / scale, Math.min(6f * minScale / scale, d.getScaleFactor()));
                scale *= f;
                m.postScale(f, f, d.getFocusX(), d.getFocusY());
                clamp();
                invalidate();
                return true;
            }
        });
    }

    @Override protected void onSizeChanged(int w, int h, int ow, int oh) {
        // Começa cobrindo a tela, centralizado (como o Android mostra)
        minScale = Math.max(w / (float) src.getWidth(), h / (float) src.getHeight());
        scale = minScale;
        m.setScale(scale, scale);
        m.postTranslate((w - src.getWidth() * scale) / 2f, (h - src.getHeight() * scale) / 2f);
        ready = true;
    }

    /** Não deixa aparecer borda: a foto continua cobrindo a tela. */
    private void clamp() {
        RectF r = new RectF(0, 0, src.getWidth(), src.getHeight());
        m.mapRect(r);
        float dx = 0, dy = 0;
        if (r.left > 0) dx = -r.left; else if (r.right < getWidth()) dx = getWidth() - r.right;
        if (r.top > 0) dy = -r.top; else if (r.bottom < getHeight()) dy = getHeight() - r.bottom;
        m.postTranslate(dx, dy);
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        sg.onTouchEvent(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                lastX = e.getX();
                lastY = e.getY();
                break;
            case MotionEvent.ACTION_POINTER_UP:
            case MotionEvent.ACTION_POINTER_DOWN: {
                // Troca de dedo: recomeça do dedo que ficou, para não dar pulo
                int keep = e.getActionMasked() == MotionEvent.ACTION_POINTER_UP && e.getActionIndex() == 0 ? 1 : 0;
                lastX = e.getX(keep);
                lastY = e.getY(keep);
                break;
            }
            case MotionEvent.ACTION_MOVE:
                if (!sg.isInProgress() && e.getPointerCount() == 1) {
                    m.postTranslate(e.getX() - lastX, e.getY() - lastY);
                    clamp();
                    invalidate();
                }
                lastX = e.getX();
                lastY = e.getY();
                break;
        }
        return true;
    }

    @Override protected void onDraw(Canvas c) {
        if (ready) c.drawBitmap(src, m, p);
    }

    /** O pedaço da foto que está na tela, no tamanho da tela (em pixels reais da foto, até o tamanho da tela). */
    Bitmap result(int outW, int outH) {
        Matrix inv = new Matrix();
        m.invert(inv);
        RectF r = new RectF(0, 0, getWidth(), getHeight());
        inv.mapRect(r);
        int x = Math.max(0, Math.round(r.left)), y = Math.max(0, Math.round(r.top));
        int w = Math.min(src.getWidth() - x, Math.round(r.width())), hh = Math.min(src.getHeight() - y, Math.round(r.height()));
        Bitmap crop = Bitmap.createBitmap(src, x, y, Math.max(1, w), Math.max(1, hh));
        return Bitmap.createScaledBitmap(crop, outW, outH, true);
    }
}
