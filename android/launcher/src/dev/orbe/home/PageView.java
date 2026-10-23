package dev.orbe.home;

import android.graphics.Rect;

/** Uma página da tela de início: grade 4×6 preenchida em ordem. */
final class PageView extends ItemGroup {
    int cellW, cellH;
    int[][] pos = new int[0][];

    PageView(Home h) { super(h); }

    @Override Rect[] computeRects(int w, int h) {
        cellW = (w - getPaddingLeft() - getPaddingRight()) / Model.COLS;
        cellH = (h - getPaddingTop() - getPaddingBottom()) / Model.ROWS;
        pos = Model.pack(items, null);
        Rect[] out = new Rect[items.size()];
        int left = iconLeft(), top = iconTop();
        for (int i = 0; i < items.size(); i++) {
            if (pos[i] == null) continue;
            Item it = items.get(i);
            int x = getPaddingLeft() + pos[i][0] * cellW, y = getPaddingTop() + pos[i][1] * cellH;
            int iw = Math.min(it.w, Model.COLS), ih = Math.min(it.h, Model.ROWS);
            if (it.widgetLike() || (it.type == Item.GHOST && it.big()))
                // Widgets: bordas alinhadas com as bordas dos ícones das colunas/linhas que ocupam
                out[i] = new Rect(x + left, y + top, x + (iw - 1) * cellW + left + home.iconPx, y + ih * cellH - top);
            else if (it.big()) out[i] = new Rect(x, y, x + iw * cellW, y + ih * cellH);   // o ícone grande se alinha sozinho
            else out[i] = new Rect(x, y, x + cellW, y + cellH);
        }
        return out;
    }

    /** Onde fica o ícone dentro da célula (o conjunto ícone + nome vai centralizado nela). */
    int iconLeft() { return Math.max(0, (cellW - home.iconPx) / 2); }

    int iconTop() { return Math.max(0, (cellH - home.iconPx - labelBlock()) / 2); }

    static int labelBlock() {
        if (!Prefs.labels()) return 0;
        android.text.TextPaint tp = new android.text.TextPaint();
        tp.setTextSize(android.util.TypedValue.applyDimension(android.util.TypedValue.COMPLEX_UNIT_SP, 12,
            android.content.res.Resources.getSystem().getDisplayMetrics()));
        android.graphics.Paint.FontMetrics fm = tp.getFontMetrics();
        return Ui.dp(6) + (int) Math.ceil(fm.descent - fm.ascent);
    }

    /** Célula (coluna, linha) sob o ponto. */
    int[] cellAt(float x, float y) {
        if (cellW == 0 || cellH == 0) return new int[]{0, 0};
        int c = Ui.clamp((int) ((x - getPaddingLeft()) / cellW), 0, Model.COLS - 1);
        int r = Ui.clamp((int) ((y - getPaddingTop()) / cellH), 0, Model.ROWS - 1);
        return new int[]{c, r};
    }

    /** Quantos itens (sem contar o buraco) vêm antes da célula, na ordem de leitura. */
    int countBefore(int c, int r, Item ghost) {
        int n = 0, cell = r * Model.COLS + c;
        for (int i = 0; i < items.size() && i < pos.length; i++) {
            if (items.get(i) == ghost || pos[i] == null) continue;
            if (pos[i][1] * Model.COLS + pos[i][0] < cell) n++;
        }
        return n;
    }

    boolean full(Item ghost) {
        int used = 0;
        for (Item i : items) if (i != ghost) used += Math.min(i.w, Model.COLS) * Math.min(i.h, Model.ROWS);
        return used >= Model.COLS * Model.ROWS;
    }
}
