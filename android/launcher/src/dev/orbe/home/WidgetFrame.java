package dev.orbe.home;

import android.animation.ObjectAnimator;
import android.animation.ValueAnimator;
import android.appwidget.AppWidgetHostView;
import android.appwidget.AppWidgetProviderInfo;
import android.os.Bundle;
import android.text.TextUtils;
import android.util.SizeF;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.widget.FrameLayout;
import android.widget.TextView;

import java.util.Collections;

/** Widget com cantos arredondados e o nome do app embaixo (como no iPhone). */
final class WidgetFrame extends FrameLayout {
    final Home home;
    final Item item;
    final View content;
    final TextView label, badge;
    final boolean showLabel;
    Runnable onLong, onRemove, onTap;
    private TextView check;
    private Handle handle;          // alça de mudar o tamanho
    private boolean resizing;
    private int selState;
    private ObjectAnimator jiggle;
    private final Runnable longRun;
    private float downX, downY;
    private boolean fired, badgeDown;
    private final int slop;

    WidgetFrame(Home h, Item it, boolean showLabel) {
        super(h);
        home = h;
        item = it;
        this.showLabel = showLabel;
        setClipChildren(false);
        slop = ViewConfiguration.get(h).getScaledTouchSlop();
        AppWidgetProviderInfo info = it.type == Item.ORBE ? null : h.awm.getAppWidgetInfo(it.widgetId);
        String name = "";
        if (it.type == Item.ORBE) {
            content = OrbeWidgets.create(h, it);
            name = OrbeWidgets.title(it.name);
        } else if (info != null) {
            AppWidgetHostView hv = h.host.createView(h, it.widgetId, info);
            hv.setPadding(0, 0, 0, 0);
            content = hv;
            try {
                name = String.valueOf(h.getPackageManager().getApplicationLabel(
                    h.getPackageManager().getApplicationInfo(info.provider.getPackageName(), 0)));
            } catch (Exception e) {
                name = info.loadLabel(h.getPackageManager());
            }
        } else {
            TextView t = Ui.text(h, Tr.t("Widget indisponível"), 13, 0xB3FFFFFF, 500);
            t.setGravity(Gravity.CENTER);
            t.setBackground(Ui.glass(24));
            content = t;
        }
        Ui.roundClip(content, 22);
        addView(content);
        label = Ui.text(h, name, 12, Ui.WHITE, 500);
        label.setSingleLine();
        label.setEllipsize(TextUtils.TruncateAt.END);
        label.setGravity(Gravity.CENTER);
        Ui.shadow(label);
        if (showLabel) addView(label);
        badge = Ui.text(h, "−", 20, 0xFF1C1C1E, 600);
        badge.setGravity(Gravity.CENTER);
        badge.setBackground(Ui.rounded(0xF2D1D1D6, 13));
        badge.setVisibility(GONE);
        badge.setElevation(Ui.dp(4));
        addView(badge);
        check = Ui.check(h);
        addView(check);
        handle = new Handle(h);
        handle.setVisibility(GONE);
        addView(handle);
        longRun = () -> {
            fired = true;
            if (onLong != null) onLong.run();
        };
    }

    int labelH() { return showLabel ? Ui.dp(22) : 0; }

    @Override protected void onMeasure(int ws, int hs) {
        int w = MeasureSpec.getSize(ws), h = MeasureSpec.getSize(hs);
        content.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h - labelH(), MeasureSpec.EXACTLY));
        if (showLabel) label.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(Ui.dp(18), MeasureSpec.EXACTLY));
        int b = Ui.dp(26);
        badge.measure(MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY));
        handle.measure(MeasureSpec.makeMeasureSpec(Ui.dp(30), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(Ui.dp(30), MeasureSpec.EXACTLY));
        check.measure(MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY));
        setMeasuredDimension(w, h);
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = r - l, h = b - t;
        content.layout(0, 0, w, h - labelH());
        if (showLabel) label.layout(0, h - labelH() + Ui.dp(5), w, h - labelH() + Ui.dp(23));
        int s = Ui.dp(26), o = -Ui.dp(7);
        badge.layout(o, o, o + s, o + s);
        check.layout(w - s - o, o, w - o, o + s);
        int hs = Ui.dp(30);
        handle.layout(w - hs + Ui.dp(6), h - labelH() - hs + Ui.dp(6), w + Ui.dp(6), h - labelH() + Ui.dp(6));
    }

    @Override protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        if (content instanceof AppWidgetHostView && w > 0) {
            float d = getResources().getDisplayMetrics().density;
            try {
                ((AppWidgetHostView) content).updateAppWidgetSize(new Bundle(),
                    Collections.singletonList(new SizeF(w / d, (h - labelH()) / d)));
            } catch (Exception ignored) {
            }
        }
    }

    private boolean onBadge(MotionEvent e) {
        return badge.getVisibility() == VISIBLE && e.getX() < Ui.dp(34) && e.getY() < Ui.dp(34);
    }

    /** Toque longo próprio: o widget fica com os toques normais, mas o launcher percebe o toque longo. */
    private void track(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                removeCallbacks(longRun);
                fired = false;
                downX = e.getX();
                downY = e.getY();
                postDelayed(longRun, ViewConfiguration.getLongPressTimeout());
                break;
            case MotionEvent.ACTION_MOVE:
                if (Math.hypot(e.getX() - downX, e.getY() - downY) > slop) removeCallbacks(longRun);
                break;
            case MotionEvent.ACTION_UP:
                removeCallbacks(longRun);
                if (home.editing && !fired && Math.hypot(e.getX() - downX, e.getY() - downY) < slop && onTap != null) onTap.run();
                break;
            case MotionEvent.ACTION_CANCEL:
                removeCallbacks(longRun);
                break;
        }
    }

    @Override public boolean dispatchTouchEvent(MotionEvent e) {
        // Arrastando a alça do canto: muda o tamanho (com prévia)
        int am0 = e.getActionMasked();
        if (handle.getVisibility() == VISIBLE && am0 == MotionEvent.ACTION_DOWN
                && e.getX() > getWidth() - Ui.dp(44) && e.getY() > getHeight() - labelH() - Ui.dp(44)
                && e.getY() < getHeight() - labelH() + Ui.dp(14)) {
            resizing = true;
            getParent().requestDisallowInterceptTouchEvent(true);
            home.resizeStart(item);
            return true;
        }
        if (resizing) {
            if (am0 == MotionEvent.ACTION_MOVE) home.resizeMove(e.getRawX(), e.getRawY());
            else if (am0 == MotionEvent.ACTION_UP || am0 == MotionEvent.ACTION_CANCEL) { resizing = false; home.resizeEnd(); }
            return true;
        }
        // O widget de dentro pode "segurar" o gesto (pilha): o toque longo é cancelado aqui mesmo assim
        int am = e.getActionMasked();
        if (am == MotionEvent.ACTION_UP || am == MotionEvent.ACTION_CANCEL
                || (am == MotionEvent.ACTION_MOVE && Math.hypot(e.getX() - downX, e.getY() - downY) > slop)) removeCallbacks(longRun);
        if (badge.getVisibility() == VISIBLE) {
            int a = e.getActionMasked();
            if (a == MotionEvent.ACTION_DOWN) badgeDown = onBadge(e);
            if (badgeDown) {
                if (a == MotionEvent.ACTION_UP) {
                    badgeDown = false;
                    if (onBadge(e) && onRemove != null) onRemove.run();
                } else if (a == MotionEvent.ACTION_CANCEL) badgeDown = false;
                return true;
            }
        }
        return super.dispatchTouchEvent(e);
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        if (home.editing) return true;
        track(e);
        return fired;
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        track(e);
        return true;
    }

    void setSelectState(int st) {
        selState = st;
        check.setVisibility(st == 0 ? GONE : VISIBLE);
        if (st > 0) Ui.styleCheck(check, st);
        setAlpha(st == 1 ? 0.8f : 1f);
        setEditing(home.editing);
    }

    void setEditing(boolean e) {
        if (selState > 0) e = false;
        badge.setVisibility(e && onRemove != null ? VISIBLE : GONE);
        handle.setVisibility(e && getParent() instanceof PageView ? VISIBLE : GONE);
        if (e) {
            if (jiggle == null) {
                jiggle = ObjectAnimator.ofFloat(this, ROTATION, -0.8f, 0.8f);
                jiggle.setDuration(140 + (long) (Math.random() * 40));
                jiggle.setRepeatCount(ValueAnimator.INFINITE);
                jiggle.setRepeatMode(ValueAnimator.REVERSE);
                jiggle.start();
            }
        } else {
            if (jiggle != null) jiggle.cancel();
            jiggle = null;
            setRotation(0);
        }
    }
}
