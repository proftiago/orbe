package dev.orbe.home;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.view.View;

import java.util.HashMap;
import java.util.List;

/** Miniatura de uma página (Editar Páginas): ícones, pastas e widgets nos lugares certos. */
final class PageThumb extends View {
    private final Home home;
    private final List<Item> items;
    private final HashMap<Item, Bitmap> folders = new HashMap<>();
    private final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG), box = new Paint(Paint.ANTI_ALIAS_FLAG),
        img = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);

    PageThumb(Home h, List<Item> items) {
        super(h);
        home = h;
        this.items = items;
        bg.setColor(0x33FFFFFF);
        box.setColor(0x59FFFFFF);
        for (Item i : items) if (i.type == Item.FOLDER) folders.put(i, Icons.folder(h.model, i, h.iconPx));
    }

    @Override protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight(), r = Ui.dp(16);
        c.drawRoundRect(new RectF(0, 0, w, h), r, r, bg);
        float pad = w * 0.07f;
        float cw = (w - 2 * pad) / Model.COLS, ch = (h - 2 * pad) / Model.ROWS;
        int[][] pos = Model.pack(items, null);
        for (int k = 0; k < items.size(); k++) {
            if (pos[k] == null) continue;
            Item it = items.get(k);
            float x = pad + pos[k][0] * cw, y = pad + pos[k][1] * ch;
            int iw = Math.min(it.w, Model.COLS), ih = Math.min(it.h, Model.ROWS);
            float m = Math.min(cw, ch) * 0.14f;
            RectF dst = new RectF(x + m, y + m, x + iw * cw - m, y + ih * ch - m);
            if (it.widgetLike()) {
                c.drawRoundRect(dst, Ui.dp(6), Ui.dp(6), box);
                continue;
            }
            float s = Math.min(dst.width(), dst.height());
            RectF sq = new RectF(dst.centerX() - s / 2, dst.centerY() - s / 2, dst.centerX() + s / 2, dst.centerY() + s / 2);
            Bitmap b = null;
            if (it.type == Item.FOLDER) b = folders.get(it);
            else { AppInfo a = home.model.app(it.key); if (a != null) b = a.icon; }
            if (b != null) c.drawBitmap(b, new Rect(0, 0, b.getWidth(), b.getHeight()), sq, img);
        }
    }
}
