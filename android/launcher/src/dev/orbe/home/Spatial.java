package dev.orbe.home;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.view.View;

/** Cena espacial (iOS 26): o papel de parede vira duas camadas. Ao inclinar o celular, o fundo (céu)
 *  vai para um lado e o primeiro plano (montanha, prédio, pessoa) para o outro, como se fosse 3D. */
final class Spatial extends View {
    /** Camadas em resolução de tela: fundo (com o céu "esticado" por baixo do primeiro plano) e primeiro plano. */
    static Bitmap back, front;
    static Spatial view;
    private static final float ZOOM = 1.07f;              // sobra nas bordas para poder mexer
    private static final float BACK = 0.012f, FRONT = 0.03f; // quanto cada camada anda (fração da largura)
    private static float tx, ty, cx, cy;                    // inclinação: alvo e atual (suavizada)
    private final Paint p = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
    private final Matrix m = new Matrix();

    Spatial(Home h) {
        super(h);
        view = this;
    }

    static boolean on() { return Prefs.spatial() && back != null && front != null; }

    /** Chamado pelo sensor de gravidade (−1…1). */
    static void target(float x, float y) {
        tx = x;
        ty = y;
        if (view != null && on()) view.postInvalidateOnAnimation();
    }

    /** Matriz que leva a camada da frente para a tela (o relógio de Hoje usa a mesma para ficar alinhado). */
    static void frontMatrix(Matrix out, int w, int hgt) {
        layer(out, w, hgt, FRONT, 1);
    }

    private static void layer(Matrix out, int w, int hgt, float amount, int dir) {
        Bitmap b = back;
        float k = w / (float) b.getWidth() * ZOOM;
        float dx = (w - b.getWidth() * k) / 2f + dir * cx * amount * w;
        float dy = (hgt - b.getHeight() * k) / 2f + dir * cy * amount * w;
        out.setScale(k, k);
        out.postTranslate(dx, dy);
    }

    @Override protected void onDraw(Canvas c) {
        if (!on()) return;
        // Suaviza até o alvo; continua desenhando enquanto não chegou
        cx += (tx - cx) * 0.18f;
        cy += (ty - cy) * 0.18f;
        boolean moving = Math.abs(tx - cx) > 0.002f || Math.abs(ty - cy) > 0.002f;
        layer(m, getWidth(), getHeight(), BACK, -1);
        c.drawBitmap(back, m, p);
        layer(m, getWidth(), getHeight(), FRONT, 1);
        c.drawBitmap(front, m, p);
        Home h = (Home) getContext();
        if (h.today != null) h.today.time.invalidate();
        if (moving) postInvalidateOnAnimation();
    }

    // ---------- Montar as camadas ----------

    /** A partir do papel de parede em tamanho de tela e do primeiro plano reduzido (Depth). */
    static void build(Bitmap full, Bitmap smallFront) {
        if (full == null || smallFront == null) { back = front = null; return; }
        int w = full.getWidth(), h = full.getHeight();
        // Máscara do primeiro plano em tamanho cheio (aumentar com filtro já suaviza a borda)
        Bitmap mask = Bitmap.createScaledBitmap(smallFront, w, h, true);
        Bitmap f = full.copy(Bitmap.Config.ARGB_8888, true);
        Canvas fc = new Canvas(f);
        Paint in = new Paint(Paint.FILTER_BITMAP_FLAG);
        in.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.DST_IN));
        fc.drawBitmap(mask, 0, 0, in);
        // Fundo: por baixo do contorno do primeiro plano, repete a cor do céu logo acima
        // (assim, quando a montanha se mexe, não aparece uma "segunda montanha" atrás)
        Bitmap b = full.copy(Bitmap.Config.ARGB_8888, true);
        int[] col = new int[h], mcol = new int[h];
        int band = Math.round(h * 0.07f);
        int[] top = new int[w], skyC = new int[w];
        for (int x = 0; x < w; x++) {
            mask.getPixels(mcol, 0, 1, x, 0, 1, h);
            top[x] = -1;
            // Topo do primeiro plano: o primeiro trecho sólido (ignora pixels soltos da borda suavizada)
            for (int y = 0, run = 0; y < h; y++) {
                run = (mcol[y] >>> 24) > 128 ? run + 1 : 0;
                if (run >= 10) { top[x] = y - 9; break; }
            }
            skyC[x] = top[x] > 0 ? b.getPixel(x, Math.max(0, top[x] - 4)) : 0;
        }
        // A cor do céu de cada coluna, suavizada na horizontal (senão aparecem riscos verticais)
        int r = Math.max(8, w / 30);
        int[] smooth = new int[w];
        for (int x = 0; x < w; x++) {
            long sr = 0, sg = 0, sb = 0;
            int n = 0;
            for (int k = Math.max(0, x - r); k <= Math.min(w - 1, x + r); k++) {
                if (top[k] <= 0) continue;
                int c = skyC[k];
                sr += (c >> 16) & 255; sg += (c >> 8) & 255; sb += c & 255;
                n++;
            }
            smooth[x] = n == 0 ? 0 : 0xFF000000 | (int) (sr / n) << 16 | (int) (sg / n) << 8 | (int) (sb / n);
        }
        for (int x = 0; x < w; x++) {
            if (top[x] <= 0 || smooth[x] == 0) continue;
            b.getPixels(col, 0, 1, x, 0, 1, h);
            int from = Math.max(0, top[x] - 6), to = Math.min(h, top[x] + band);
            for (int y = from; y < to; y++) {
                // Os primeiros pixels misturam com o céu original, para não marcar a emenda
                float t = Math.min(1f, (y - from) / 6f);
                col[y] = mix(col[y], smooth[x], t);
            }
            b.setPixels(col, 0, 1, x, 0, 1, h);
        }
        mask.recycle();
        back = b;
        front = f;
    }

    private static int mix(int a, int b, float t) {
        int ar = (a >> 16) & 255, ag = (a >> 8) & 255, ab = a & 255;
        int br = (b >> 16) & 255, bg = (b >> 8) & 255, bb = b & 255;
        return 0xFF000000 | Math.round(ar + (br - ar) * t) << 16 | Math.round(ag + (bg - ag) * t) << 8 | Math.round(ab + (bb - ab) * t);
    }
}
