package dev.orbe.home;

import android.animation.ObjectAnimator;
import android.animation.ValueAnimator;
import android.graphics.Bitmap;
import android.graphics.PorterDuff;
import android.graphics.Rect;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Ícone de app ou pasta, com nome embaixo. No modo de edição treme e mostra o "−". */
final class IconView extends FrameLayout {
    final Home home;
    final Item item;
    final ImageView img;
    final TextView label;
    final TextView badge;
    final TextView check;            // seleção de vários
    final TextView dot;              // bolinha de notificações
    private int selState;
    final LinearLayout col;
    Runnable onTap, onLong, onRemove;
    private ObjectAnimator jiggle;
    private boolean badgeDown;
    final boolean big;              // app ou pasta ocupando 2×2
    int px;                         // largura do ícone agora
    int pxH;                        // altura (pasta grande pode ser retangular)
    private final FrameLayout wrap;
    private FrameLayout grid;       // pasta grande: os apps à mostra

    IconView(Home h, Item it, boolean showLabel) {
        super(h);
        home = h;
        item = it;
        setClipChildren(false);
        setClipToPadding(false);
        col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setClipChildren(false);
        big = it.big() && (it.type == Item.APP || it.type == Item.FOLDER);
        px = h.iconPx;
        pxH = h.iconPx;
        wrap = new FrameLayout(h);
        wrap.setClipChildren(false);
        img = new ImageView(h);
        wrap.addView(img, new LayoutParams(-1, -1));
        if (big && it.type == Item.FOLDER) {
            grid = new FrameLayout(h);
            wrap.addView(grid, new LayoutParams(-1, -1));
        }
        badge = Ui.text(h, "−", 20, 0xFF1C1C1E, 600);
        badge.setGravity(Gravity.CENTER);
        badge.setBackground(Ui.rounded(0xF2D1D1D6, 13));
        badge.setTranslationX(-Ui.dp(8));
        badge.setTranslationY(-Ui.dp(8));
        badge.setVisibility(GONE);
        badge.setElevation(Ui.dp(2));
        wrap.addView(badge, new LayoutParams(Ui.dp(26), Ui.dp(26)));
        check = Ui.check(h);
        check.setTranslationX(Ui.dp(8));
        check.setTranslationY(-Ui.dp(8));
        wrap.addView(check, new LayoutParams(Ui.dp(26), Ui.dp(26), Gravity.TOP | Gravity.END));
        dot = Ui.text(h, "", 12, Ui.WHITE, 700);
        dot.setGravity(Gravity.CENTER);
        dot.setMinWidth(Ui.dp(22));
        dot.setPadding(Ui.dp(6), 0, Ui.dp(6), 0);
        dot.setBackground(Ui.rounded(0xFFFF3B30, 11));
        dot.setTranslationX(Ui.dp(7));
        dot.setTranslationY(-Ui.dp(7));
        dot.setElevation(Ui.dp(3));
        dot.setVisibility(GONE);
        wrap.addView(dot, new LayoutParams(LayoutParams.WRAP_CONTENT, Ui.dp(22), Gravity.TOP | Gravity.END));
        col.addView(wrap, new LinearLayout.LayoutParams(h.iconPx, h.iconPx));
        label = Ui.text(h, "", 12, Ui.WHITE, 500);
        label.setSingleLine();
        label.setEllipsize(TextUtils.TruncateAt.END);
        label.setGravity(Gravity.CENTER);
        label.setMaxWidth(h.iconPx + Ui.dp(22));
        Ui.shadow(label);
        if (showLabel && Prefs.labels()) {
            LinearLayout.LayoutParams ll = new LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT);
            ll.topMargin = Ui.dp(6);
            col.addView(label, ll);
        }
        addView(col, new LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER));
        setOnClickListener(v -> { if (onTap != null) onTap.run(); });
        setOnLongClickListener(v -> {
            if (onLong == null) return false;
            onLong.run();
            return true;
        });
        bind();
    }

    void bind() {
        updateBadge();
        if (item.type == Item.FOLDER) {
            label.setText(item.name);
            if (grid != null) bindBigFolder();
            else img.setImageBitmap(Icons.folder(home.model, item, home.iconPx));
        } else {
            AppInfo a = home.model.app(item.key);
            img.setImageBitmap(a == null ? null : big ? home.model.bigIcon(a, px) : a.icon);
            label.setText(a != null ? a.label : "");
        }
    }

    /** Pasta grande: vidro com até 8 apps que abrem direto e, no último canto, o resto em miniatura. */
    private void bindBigFolder() {
        // Pasta grande: vidro escuro no modo escuro, vidro claro no claro (com um toque da cor do papel de parede)
        int base = Ui.light ? Icons.mix(Icons.wall, 0xFFFFFFFF, 0.7f) : Icons.mix(Icons.wall, 0xFF000000, 0.85f);
        img.setImageDrawable(Ui.rounded(Ui.glassy((base & 0x00FFFFFF) | (Ui.light ? 0x99000000 : 0x8C000000)), px * 0.22f / Ui.d));
        grid.removeAllViews();
        java.util.ArrayList<AppInfo> apps = new java.util.ArrayList<>();
        for (String k : item.apps) { AppInfo a = home.model.app(k); if (a != null) apps.add(a); }
        int pad = Math.round(px * 0.09f), gap = Math.round(px * 0.06f);
        int cw = (px - 2 * pad - 2 * gap) / 3, chh = (pxH - 2 * pad - 2 * gap) / 3, cell = Math.min(cw, chh);
        int offX = (cw - cell) / 2, offY = (chh - cell) / 2;
        boolean cluster = apps.size() > 9;
        int shown = cluster ? 8 : Math.min(9, apps.size());
        for (int i = 0; i < shown; i++) {
            AppInfo a = apps.get(i);
            ImageView iv = new ImageView(home);
            iv.setImageBitmap(a.icon);
            LayoutParams l = new LayoutParams(cell, cell);
            l.leftMargin = pad + (i % 3) * (cw + gap) + offX;
            l.topMargin = pad + (i / 3) * (chh + gap) + offY;
            iv.setOnClickListener(v -> { if (!home.editing) home.launch(a, iv); else if (onTap != null) onTap.run(); });
            iv.setOnLongClickListener(v -> { if (onLong != null) onLong.run(); return onLong != null; });
            grid.addView(iv, l);
        }
        if (cluster) {
            FrameLayout c = new FrameLayout(home);
            int tg = Math.max(1, cell / 12), tiny = (cell - tg) / 2;
            for (int i = 0; i < 4 && 8 + i < apps.size(); i++) {
                ImageView iv = new ImageView(home);
                iv.setImageBitmap(apps.get(8 + i).icon);
                LayoutParams l = new LayoutParams(tiny, tiny);
                l.leftMargin = (i % 2) * (tiny + tg);
                l.topMargin = (i / 2) * (tiny + tg);
                c.addView(iv, l);
            }
            LayoutParams l = new LayoutParams(cell, cell);
            l.leftMargin = pad + 2 * (cw + gap) + offX;
            l.topMargin = pad + 2 * (chh + gap) + offY;
            c.setOnClickListener(v -> { if (onTap != null) onTap.run(); });
            c.setOnLongClickListener(v -> { if (onLong != null) onLong.run(); return onLong != null; });
            grid.addView(c, l);
        }
    }

    /** Grande: vai da borda esquerda do ícone da 1ª coluna até a borda direita do ícone da última,
     *  e a borda de cima fica na mesma altura dos ícones da linha (como no iPhone). */
    @Override protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        if (!big || w == 0) return;
        int cw, ch, left, top;
        if (getParent() instanceof PageView) {
            PageView pv = (PageView) getParent();
            cw = pv.cellW;
            ch = pv.cellH;
            left = pv.iconLeft();
            top = pv.iconTop();
        } else {
            cw = w / Math.max(1, item.w);
            ch = h / Math.max(1, item.h);
            left = Math.max(0, (cw - home.iconPx) / 2);
            top = 0;
        }
        int lab = label.getParent() != null ? PageView.labelBlock() : 0;
        // Largura: da borda esquerda do 1º ícone até a direita do último; altura: do topo do 1º até a base do último
        int s = Math.max(home.iconPx, (Math.max(1, item.w) - 1) * cw + home.iconPx);
        int sh = Math.max(home.iconPx, (Math.max(1, item.h) - 1) * ch + home.iconPx);
        sh = Math.min(sh, h - top - lab);
        if (item.type == Item.APP) { s = Math.min(s, sh); sh = s; }      // ícone de app continua quadrado
        int fs = s, fh = sh, fl = left, ft = top;
        if (fs == px && fh == pxH && col.getTag() != null) return;
        px = fs;
        pxH = fh;
        col.setTag(true);
        post(() -> {
            LayoutParams cl = (LayoutParams) col.getLayoutParams();
            cl.gravity = Gravity.TOP | Gravity.START;
            cl.leftMargin = fl;
            cl.topMargin = ft;
            col.setLayoutParams(cl);
            ((LinearLayout.LayoutParams) wrap.getLayoutParams()).width = px;
            ((LinearLayout.LayoutParams) wrap.getLayoutParams()).height = pxH;
            label.setMaxWidth(px);
            wrap.requestLayout();
            bind();
        });
    }

    int iconSize() { return px; }

    Bitmap iconBitmap() {
        if (grid != null) return null;
        if (img.getDrawable() instanceof android.graphics.drawable.BitmapDrawable)
            return ((android.graphics.drawable.BitmapDrawable) img.getDrawable()).getBitmap();
        return null;
    }

    @Override public void setPressed(boolean p) {
        super.setPressed(p);
        if (p) img.setColorFilter(0x59000000, PorterDuff.Mode.SRC_ATOP);
        else img.clearColorFilter();
    }

    /** "−" no canto: área de toque generosa, porque ele fica meio para fora do ícone. */
    @Override public boolean dispatchTouchEvent(MotionEvent e) {
        if (badge.getVisibility() == VISIBLE) {
            Rect r = new Rect();
            badge.getHitRect(r);
            offsetDescendantRectToMyCoords((View) badge.getParent(), r);
            r.offset((int) badge.getTranslationX(), (int) badge.getTranslationY());
            r.inset(-Ui.dp(10), -Ui.dp(10));
            boolean in = r.contains((int) e.getX(), (int) e.getY());
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    badgeDown = in;
                    if (in) return true;
                    break;
                case MotionEvent.ACTION_UP:
                    if (badgeDown) {
                        badgeDown = false;
                        if (in && onRemove != null) onRemove.run();
                        return true;
                    }
                    break;
                case MotionEvent.ACTION_MOVE:
                    if (badgeDown) return true;
                    break;
                case MotionEvent.ACTION_CANCEL:
                    badgeDown = false;
                    break;
            }
        }
        return super.dispatchTouchEvent(e);
    }

    /** Número de notificações do app (na pasta, a soma dos apps dela). */
    void updateBadge() {
        int n = 0;
        if (Prefs.badges()) {
            if (item.type == Item.APP) { AppInfo a = home.model.app(item.key); if (a != null) n = Badges.count(a.pkg()); }
            else if (item.type == Item.FOLDER)
                for (String k : item.apps) { AppInfo a = home.model.app(k); if (a != null) n += Badges.count(a.pkg()); }
        }
        boolean show = n > 0 && selState == 0;
        dot.setVisibility(show ? VISIBLE : GONE);
        if (show) dot.setText(n > 99 ? "99+" : String.valueOf(n));
    }

    /** 0 = sem seleção, 1 = pode marcar, 2 = marcado. */
    void setSelectState(int st) {
        selState = st;
        check.setVisibility(st == 0 ? GONE : VISIBLE);
        if (st > 0) Ui.styleCheck(check, st);
        img.setAlpha(st == 1 ? 0.75f : 1f);
        updateBadge();
        setEditing(home.editing);
    }

    void setEditing(boolean e) {
        if (selState > 0) e = false;          // selecionando: sem tremer e sem "−"
        badge.setVisibility(e && onRemove != null ? VISIBLE : GONE);
        if (e) {
            if (jiggle == null) {
                jiggle = ObjectAnimator.ofFloat(this, ROTATION, -1.5f, 1.5f);
                jiggle.setDuration(115 + (long) (Math.random() * 40));
                jiggle.setRepeatCount(ValueAnimator.INFINITE);
                jiggle.setRepeatMode(ValueAnimator.REVERSE);
                jiggle.setStartDelay((long) (Math.random() * 120));
                jiggle.start();
            }
        } else {
            if (jiggle != null) jiggle.cancel();
            jiggle = null;
            setRotation(0);
        }
    }

    void setFolderHover(boolean on) {
        img.animate().scaleX(on ? 1.18f : 1f).scaleY(on ? 1.18f : 1f).setDuration(160).start();
        img.setAlpha(on ? 0.85f : 1f);
    }

    /** Centro do ícone em coordenadas deste view. */
    float iconCenterY() { return col.getTop() + pxH / 2f; }
}
