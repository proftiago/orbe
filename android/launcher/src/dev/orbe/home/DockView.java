package dev.orbe.home;

import android.graphics.Rect;

/** Os ícones do dock, centralizados com o mesmo espaço entre eles (sem nomes). */
final class DockView extends ItemGroup {
    DockView(Home h) { super(h); }

    @Override Rect[] computeRects(int w, int h) {
        int n = items.size();
        Rect[] out = new Rect[n];
        if (n == 0) return out;
        int cell = home.iconPx + Ui.dp(14);
        // Sempre como se houvesse 4 lugares: com menos apps eles ficam juntos no meio
        int slots = Math.max(n, Model.DOCK);
        float gap = (w - slots * (float) cell) / (slots + 1);
        float total = n * cell + (n - 1) * gap;
        float x0 = (w - total) / 2f;
        int top = (h - cell) / 2;
        for (int i = 0; i < n; i++) {
            int x = Math.round(x0 + i * (cell + gap));
            out[i] = new Rect(x, top, x + cell, top + cell);
        }
        return out;
    }

    /** Posição de inserção para um ponto x (coordenadas do dock). */
    int indexAt(float x, int count) {
        if (count <= 0) return 0;
        Rect[] r = rects;
        int idx = 0;
        for (int i = 0; i < items.size() && i < r.length; i++) {
            if (items.get(i).type == Item.GHOST || r[i] == null) continue;
            if (x > r[i].centerX()) idx++;
        }
        return Math.min(idx, count);
    }
}
