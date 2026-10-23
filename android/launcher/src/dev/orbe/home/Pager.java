package dev.orbe.home;

import android.view.GestureDetector;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;
import android.widget.OverScroller;

/** Páginas lado a lado: [Hoje] [página 1 … N] [Biblioteca de Apps].
 *  Também cuida dos gestos na área vazia: deslizar para baixo/cima, toque duplo e toque longo. */
final class Pager extends ViewGroup {
    final Home home;
    final OverScroller scroller;
    private VelocityTracker vt;
    private final int slop, minFling;
    private float downX, downY, lastX;
    private int mode;             // 0 nada, 1 arrastando páginas, 2 gesto vertical
    int page = 1;
    private final GestureDetector gd;
    private boolean first = true;

    Pager(Home h) {
        super(h);
        home = h;
        scroller = new OverScroller(h, new DecelerateInterpolator(2.2f));
        ViewConfiguration vc = ViewConfiguration.get(h);
        slop = vc.getScaledTouchSlop();
        minFling = vc.getScaledMinimumFlingVelocity();
        setClipChildren(false);
        gd = new GestureDetector(h, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDown(MotionEvent e) { return true; }
            @Override public boolean onSingleTapConfirmed(MotionEvent e) { home.onEmptyTap(); return true; }
            @Override public boolean onDoubleTap(MotionEvent e) { home.onEmptyDoubleTap(); return true; }
            @Override public void onLongPress(MotionEvent e) { if (mode == 0) home.onEmptyLongPress(); }
        });
    }

    int last() { return getChildCount() - 1; }

    boolean isHomePage(int p) { return p >= 1 && p <= getChildCount() - 2; }

    int current() { return getWidth() == 0 ? page : Math.round(getScrollX() / (float) getWidth()); }

    @Override protected void onMeasure(int ws, int hs) {
        int w = MeasureSpec.getSize(ws), h = MeasureSpec.getSize(hs);
        for (int i = 0; i < getChildCount(); i++)
            getChildAt(i).measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY));
        setMeasuredDimension(w, h);
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = r - l;
        for (int i = 0; i < getChildCount(); i++) getChildAt(i).layout(i * w, 0, (i + 1) * w, b - t);
        page = Ui.clamp(page, 0, last());
        if ((first || changed) && scroller.isFinished() && w > 0) {
            scrollTo(page * w, 0);
            first = false;
        }
    }

    void snapTo(int p, boolean anim) {
        page = Ui.clamp(p, 0, last());
        int w = getWidth();
        if (w == 0) { requestLayout(); return; }
        int dx = page * w - getScrollX();
        scroller.forceFinished(true);
        if (!anim || dx == 0) scrollTo(page * w, 0);
        else scroller.startScroll(getScrollX(), 0, dx, 0, Math.min(520, 220 + Math.abs(dx) * 260 / w));
        postInvalidateOnAnimation();
        home.onPageChanged(page);
    }

    @Override public void computeScroll() {
        if (scroller.computeScrollOffset()) {
            scrollTo(scroller.getCurrX(), 0);
            postInvalidateOnAnimation();
        }
    }

    @Override protected void onScrollChanged(int l, int t, int ol, int ot) {
        super.onScrollChanged(l, t, ol, ot);
        if (getWidth() > 0) home.onPagerScroll(l / (float) getWidth());
    }

    private boolean detect(MotionEvent e) {
        float dx = e.getX() - downX, dy = e.getY() - downY;
        if (Math.abs(dx) > slop && Math.abs(dx) > Math.abs(dy) * 1.1f) {
            mode = 1;
            lastX = e.getX();
            return true;
        }
        if (isHomePage(current()) && !home.editing && Math.abs(dy) > slop && Math.abs(dy) > Math.abs(dx) * 1.2f) {
            mode = 2;
            return true;
        }
        return false;
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                downY = e.getY();
                mode = 0;
                if (!scroller.isFinished()) {
                    scroller.abortAnimation();
                    mode = 1;
                }
                break;
            case MotionEvent.ACTION_MOVE:
                if (mode == 0) detect(e);
                break;
        }
        return mode != 0;
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        if (vt == null) vt = VelocityTracker.obtain();
        vt.addMovement(e);
        if (mode == 0) gd.onTouchEvent(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                downY = e.getY();
                if (!scroller.isFinished()) { scroller.abortAnimation(); mode = 1; }
                return true;
            case MotionEvent.ACTION_MOVE:
                if (mode == 0 && detect(e)) {
                    MotionEvent c = MotionEvent.obtain(e);
                    c.setAction(MotionEvent.ACTION_CANCEL);
                    gd.onTouchEvent(c);
                    c.recycle();
                }
                if (mode == 1) {
                    float dx = lastX - e.getX();
                    lastX = e.getX();
                    float nx = getScrollX() + dx;
                    if (nx < 0 || nx > last() * getWidth()) dx *= 0.35f;
                    scrollBy(Math.round(dx), 0);
                }
                break;
            case MotionEvent.ACTION_UP:
                if (mode == 1) {
                    vt.computeCurrentVelocity(1000);
                    float v = vt.getXVelocity();
                    float pos = getScrollX() / (float) getWidth();
                    int target = Math.round(pos);
                    if (Math.abs(v) > minFling * 6) target = v < 0 ? (int) Math.floor(pos) + 1 : (int) Math.ceil(pos) - 1;
                    snapTo(target, true);
                } else if (mode == 2) {
                    float dy = e.getY() - downY;
                    if (dy > Ui.dp(48)) home.onSwipeDown(downY);
                    else if (dy < -Ui.dp(48)) home.onSwipeUp();
                }
                mode = 0;
                recycle();
                break;
            case MotionEvent.ACTION_CANCEL:
                if (mode == 1) snapTo(Math.round(getScrollX() / (float) getWidth()), true);
                mode = 0;
                recycle();
                break;
        }
        return true;
    }

    private void recycle() {
        if (vt != null) { vt.recycle(); vt = null; }
    }

    void setPages(View today, java.util.List<? extends View> pages, View library) {
        removeAllViews();
        addView(today);
        for (View p : pages) addView(p);
        addView(library);
        page = Ui.clamp(page, 0, last());
        requestLayout();
    }
}
