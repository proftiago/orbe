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
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.Collections;

/** Pilha de widgets (como a "Pilha Inteligente" do iPhone): deslize para cima/baixo para trocar. */
final class StackView extends FrameLayout {
    final Home home;
    final Item item;
    final boolean showLabel;
    Runnable onLong, onRemove, onTap;
    private TextView check;
    private Handle handle;          // alça de mudar o tamanho
    private boolean resizing;
    private int selState;
    private final FrameLayout box;
    private final LinearLayout dots;
    private final TextView label, badge;
    private final ArrayList<View> pages = new ArrayList<>();
    private final ArrayList<String> names = new ArrayList<>();
    private ObjectAnimator jiggle;
    private final int slop;
    private float downX, downY;
    private int mode;               // 0 nada, 1 trocando (vertical), 2 deixou para o pager
    private boolean fired, badgeDown;
    private final Runnable longRun, hideDots, rotateRun;
    private long lastTouch, lastAuto = System.currentTimeMillis();

    StackView(Home h, Item it, boolean showLabel) {
        super(h);
        home = h;
        item = it;
        this.showLabel = showLabel;
        setClipChildren(false);
        slop = ViewConfiguration.get(h).getScaledTouchSlop();
        box = new FrameLayout(h);
        Ui.roundClip(box, 22);
        addView(box);
        for (int id : it.ids) {
            AppWidgetProviderInfo info = h.awm.getAppWidgetInfo(id);
            View v;
            String name = "";
            if (info != null) {
                AppWidgetHostView hv = h.host.createView(h, id, info);
                hv.setPadding(0, 0, 0, 0);
                v = hv;
                AppInfo a = h.model.byPackage(info.provider.getPackageName());
                name = a != null ? a.label : info.loadLabel(h.getPackageManager());
            } else {
                TextView t = Ui.text(h, Tr.t("Widget indisponível"), 13, 0xB3FFFFFF, 500);
                t.setGravity(Gravity.CENTER);
                t.setBackground(Ui.glass(22));
                v = t;
            }
            pages.add(v);
            names.add(name);
            box.addView(v, new LayoutParams(-1, -1));
        }
        dots = new LinearLayout(h);
        dots.setOrientation(LinearLayout.VERTICAL);
        dots.setGravity(Gravity.CENTER);
        for (int i = 0; i < pages.size(); i++) {
            View d = new View(h);
            d.setBackground(Ui.rounded(Ui.WHITE, 3));
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(Ui.dp(5), Ui.dp(5));
            l.topMargin = l.bottomMargin = Ui.dp(2.5f);
            dots.addView(d, l);
        }
        dots.setAlpha(0f);
        addView(dots);
        label = Ui.text(h, "", 12, Ui.WHITE, 500);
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
        longRun = () -> { fired = true; if (onLong != null) onLong.run(); };
        hideDots = () -> dots.animate().alpha(0f).setDuration(300).start();
        // Rotação Inteligente: a cada 20 min mostra o próximo, se você não mexeu na pilha nos últimos 10 min
        rotateRun = new Runnable() {
            @Override public void run() {
                long now = System.currentTimeMillis();
                if (item.rotate && pages.size() > 1 && !home.editing && now - lastTouch > 10 * 60_000L && now - lastAuto > 20 * 60_000L) {
                    lastAuto = now;
                    show((item.cur + 1) % pages.size(), 1);
                    flashDots();
                    home.model.save();
                }
                postDelayed(this, 60_000L);
            }
        };
        item.cur = Ui.clamp(item.cur, 0, Math.max(0, pages.size() - 1));
        show(item.cur, 0);
    }

    private int labelH() { return showLabel ? Ui.dp(22) : 0; }

    @Override protected void onMeasure(int ws, int hs) {
        int w = MeasureSpec.getSize(ws), h = MeasureSpec.getSize(hs);
        box.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h - labelH(), MeasureSpec.EXACTLY));
        dots.measure(MeasureSpec.makeMeasureSpec(Ui.dp(10), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h - labelH(), MeasureSpec.EXACTLY));
        if (showLabel) label.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(Ui.dp(18), MeasureSpec.EXACTLY));
        int b = Ui.dp(26);
        badge.measure(MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY));
        handle.measure(MeasureSpec.makeMeasureSpec(Ui.dp(30), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(Ui.dp(30), MeasureSpec.EXACTLY));
        check.measure(MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY));
        setMeasuredDimension(w, h);
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = r - l, h = b - t;
        box.layout(0, 0, w, h - labelH());
        dots.layout(w + Ui.dp(3), 0, w + Ui.dp(13), h - labelH());
        if (showLabel) label.layout(0, h - labelH() + Ui.dp(5), w, h - labelH() + Ui.dp(23));
        int s = Ui.dp(26), o = -Ui.dp(7);
        badge.layout(o, o, o + s, o + s);
        check.layout(w - s - o, o, w - o, o + s);
        int hs = Ui.dp(30);
        handle.layout(w - hs + Ui.dp(6), h - labelH() - hs + Ui.dp(6), w + Ui.dp(6), h - labelH() + Ui.dp(6));
    }

    @Override protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        if (w == 0) return;
        float d = getResources().getDisplayMetrics().density;
        for (View v : pages)
            if (v instanceof AppWidgetHostView) try {
                ((AppWidgetHostView) v).updateAppWidgetSize(new Bundle(),
                    Collections.singletonList(new SizeF(w / d, (h - labelH()) / d)));
            } catch (Exception ignored) {
            }
    }

    /** Mostra o widget i; dir: 1 veio de baixo, -1 de cima, 0 sem animação. */
    private void show(int i, int dir) {
        int old = item.cur;
        item.cur = i;
        for (int k = 0; k < pages.size(); k++) {
            View v = pages.get(k);
            v.animate().cancel();
            if (k == i) {
                v.setVisibility(VISIBLE);
                if (dir != 0) {
                    v.setTranslationY(dir * box.getHeight() * 0.6f);
                    v.setAlpha(0f);
                    v.setScaleX(0.94f);
                    v.setScaleY(0.94f);
                    v.animate().translationY(0).alpha(1f).scaleX(1f).scaleY(1f).setDuration(320)
                        .setInterpolator(new DecelerateInterpolator(2f)).start();
                } else {
                    v.setTranslationY(0);
                    v.setAlpha(1f);
                }
            } else if (k == old && dir != 0) {
                v.animate().translationY(-dir * box.getHeight() * 0.6f).alpha(0f).scaleX(0.94f).scaleY(0.94f)
                    .setDuration(260).withEndAction(() -> v.setVisibility(INVISIBLE)).start();
            } else {
                v.setVisibility(INVISIBLE);
            }
        }
        for (int k = 0; k < dots.getChildCount(); k++) dots.getChildAt(k).setAlpha(k == i ? 1f : 0.35f);
        label.setText(i < names.size() ? names.get(i) : "");
    }

    private void flashDots() {
        removeCallbacks(hideDots);
        dots.animate().cancel();
        if (pages.size() > 1) dots.setAlpha(1f);
        postDelayed(hideDots, 1600);
    }

    private boolean onBadge(MotionEvent e) {
        return badge.getVisibility() == VISIBLE && e.getX() < Ui.dp(34) && e.getY() < Ui.dp(34);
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

    /** Decide quem fica com o gesto: vertical troca o widget, horizontal volta para as páginas. */
    private boolean track(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = e.getX();
                downY = e.getY();
                lastTouch = System.currentTimeMillis();
                mode = 0;
                fired = false;
                removeCallbacks(longRun);
                postDelayed(longRun, ViewConfiguration.getLongPressTimeout());
                if (pages.size() > 1 && !home.editing) getParent().requestDisallowInterceptTouchEvent(true);
                break;
            case MotionEvent.ACTION_MOVE: {
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (Math.hypot(dx, dy) > slop) removeCallbacks(longRun);
                if (mode == 0 && !home.editing && pages.size() > 1) {
                    if (Math.abs(dy) > slop && Math.abs(dy) > Math.abs(dx)) { mode = 1; flashDots(); }
                    else if (Math.abs(dx) > slop) { mode = 2; getParent().requestDisallowInterceptTouchEvent(false); }
                }
                if (mode == 1) {
                    View v = pages.get(item.cur);
                    v.setTranslationY(dy * 0.35f);
                }
                break;
            }
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                removeCallbacks(longRun);
                if (e.getActionMasked() == MotionEvent.ACTION_UP && home.editing && !fired && mode == 0
                        && Math.hypot(e.getX() - downX, e.getY() - downY) < slop && onTap != null) onTap.run();
                if (mode == 1) {
                    float dy = e.getY() - downY;
                    int n = pages.size();
                    if (dy < -Ui.dp(28)) { show((item.cur + 1) % n, 1); home.model.save(); }
                    else if (dy > Ui.dp(28)) { show((item.cur - 1 + n) % n, -1); home.model.save(); }
                    else pages.get(item.cur).animate().translationY(0).setDuration(200).start();
                    flashDots();
                }
                break;
        }
        return mode == 1 || fired;
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        if (home.editing) return true;
        return track(e);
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

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        postDelayed(rotateRun, 60_000L);
    }

    @Override protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        removeCallbacks(rotateRun);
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
