package dev.orbe.ratio;

import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;
import android.widget.OverScroller;

/** As três telas lado a lado (Root · Tiles · Tree), trocadas deslizando para os lados. */
final class Panels extends ViewGroup {
    final Ratio r;
    private final OverScroller scroller;
    private VelocityTracker vt;
    private final int slop, minFling;
    private float downX, downY, lastX;
    private boolean dragging, first = true;
    int page = 1;

    Panels(Ratio r) {
        super(r);
        this.r = r;
        scroller = new OverScroller(r, new DecelerateInterpolator(2.2f));
        ViewConfiguration vc = ViewConfiguration.get(r);
        slop = vc.getScaledTouchSlop();
        minFling = vc.getScaledMinimumFlingVelocity();
    }

    @Override protected void onMeasure(int ws, int hs) {
        int w = MeasureSpec.getSize(ws), h = MeasureSpec.getSize(hs);
        for (int i = 0; i < getChildCount(); i++)
            getChildAt(i).measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY));
        setMeasuredDimension(w, h);
    }

    @Override protected void onLayout(boolean changed, int l, int t, int rr, int b) {
        int w = rr - l;
        for (int i = 0; i < getChildCount(); i++) getChildAt(i).layout(i * w, 0, (i + 1) * w, b - t);
        if ((first || changed) && scroller.isFinished() && w > 0) {
            scrollTo(page * w, 0);
            first = false;
        }
    }

    void snapTo(int p, boolean anim) {
        page = Ui.clamp(p, 0, getChildCount() - 1);
        int w = getWidth();
        if (w == 0) { requestLayout(); r.onPanel(page); return; }
        int dx = page * w - getScrollX();
        scroller.forceFinished(true);
        if (!anim || dx == 0) scrollTo(page * w, 0);
        else scroller.startScroll(getScrollX(), 0, dx, 0, Math.min(480, 200 + Math.abs(dx) * 240 / w));
        postInvalidateOnAnimation();
        r.onPanel(page);
    }

    @Override public void computeScroll() {
        if (scroller.computeScrollOffset()) {
            scrollTo(scroller.getCurrX(), 0);
            postInvalidateOnAnimation();
        }
    }

    @Override protected void onScrollChanged(int l, int t, int ol, int ot) {
        super.onScrollChanged(l, t, ol, ot);
        if (getWidth() > 0) r.onPanelScroll(l / (float) getWidth());
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                downY = e.getY();
                dragging = !scroller.isFinished();
                if (dragging) scroller.abortAnimation();
                break;
            case MotionEvent.ACTION_MOVE:
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (!dragging && Math.abs(dx) > slop * 1.5f && Math.abs(dx) > Math.abs(dy) * 1.3f) {
                    dragging = true;
                    lastX = e.getX();
                }
                break;
        }
        return dragging;
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        if (vt == null) vt = VelocityTracker.obtain();
        vt.addMovement(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                return true;
            case MotionEvent.ACTION_MOVE:
                if (!dragging && Math.abs(e.getX() - downX) > slop) { dragging = true; lastX = e.getX(); }
                if (dragging) {
                    float dx = lastX - e.getX();
                    lastX = e.getX();
                    float nx = getScrollX() + dx;
                    if (nx < 0 || nx > (getChildCount() - 1) * getWidth()) dx *= 0.3f;
                    scrollBy(Math.round(dx), 0);
                }
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                if (dragging) {
                    vt.computeCurrentVelocity(1000);
                    float v = vt.getXVelocity(), pos = getScrollX() / (float) getWidth();
                    int target = Math.round(pos);
                    if (Math.abs(v) > minFling * 6) target = v < 0 ? (int) Math.floor(pos) + 1 : (int) Math.ceil(pos) - 1;
                    snapTo(target, true);
                }
                dragging = false;
                vt.recycle();
                vt = null;
                break;
        }
        return true;
    }
}
