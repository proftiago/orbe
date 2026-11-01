package dev.orbe.health;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RadialGradient;
import android.graphics.Rect;
import android.graphics.Shader;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.view.WindowManager;

// Fundo do app: manchas de cor suaves (as cores das notas) sobre o fundo do
// tema, para o vidro ter o que desfocar. Guarda também uma versão borrada, que
// os cartões recortam na posição em que estão na tela (vidro fosco barato).
final class Fundo {
    static Bitmap base, borrado;
    static int w, h;
    static boolean escuroFeito;

    static void preparar(Context c) {
        if (base != null && escuroFeito == Tema.escuro) return;
        boolean cores = Ajustes.manchas(c);
        Rect r = c.getSystemService(WindowManager.class).getCurrentWindowMetrics().getBounds();
        w = Math.max(1, r.width());
        h = Math.max(1, r.height());
        int bw = Math.max(8, w / 6), bh = Math.max(8, h / 6);       // pequeno: só manchas suaves
        base = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888);
        Canvas cv = new Canvas(base);
        cv.drawColor(Tema.fundo);
        int a = cores ? (Tema.escuro ? 0x66 : 0x55) : (Tema.escuro ? 0x14 : 0x10);   // sem cores: só um véu discreto
        mancha(cv, bw * 0.10f, bh * 0.10f, bw * 0.70f, Tema.comAlfa(Tema.RECUPERACAO, a));
        mancha(cv, bw * 0.95f, bh * 0.28f, bw * 0.75f, Tema.comAlfa(Tema.SONO, a + 0x10));
        mancha(cv, bw * 0.05f, bh * 0.62f, bw * 0.65f, Tema.comAlfa(Tema.ESFORCO, a - 0x10));
        mancha(cv, bw * 0.90f, bh * 0.92f, bw * 0.70f, Tema.comAlfa(Tema.AZUL, a));
        mancha(cv, bw * 0.45f, bh * 0.45f, bw * 0.45f, Tema.comAlfa(Tema.ENERGIA, a / 2));
        borrado = base.copy(Bitmap.Config.ARGB_8888, true);
        desfocar(borrado, Math.max(2, bw / 22));
        escuroFeito = Tema.escuro;
    }

    static void mancha(Canvas c, float x, float y, float r, int cor) {
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        p.setShader(new RadialGradient(x, y, r, cor, cor & 0x00FFFFFF, Shader.TileMode.CLAMP));
        c.drawCircle(x, y, r, p);
    }

    // Fundo esticado para a tela toda (as telas do app ocupam a janela inteira)
    static Drawable drawable(Context c) {
        preparar(c);
        BitmapDrawable d = new BitmapDrawable(c.getResources(), base);
        d.setFilterBitmap(true);
        return d;
    }

    // Desfoque de caixa em 3 passadas (quase gaussiano) num bitmap pequeno
    static void desfocar(Bitmap b, int raio) {
        int bw = b.getWidth(), bh = b.getHeight();
        int[] px = new int[bw * bh], tmp = new int[bw * bh];
        b.getPixels(px, 0, bw, 0, 0, bw, bh);
        for (int i = 0; i < 3; i++) {
            caixa(px, tmp, bw, bh, raio, true);
            caixa(tmp, px, bw, bh, raio, false);
        }
        b.setPixels(px, 0, bw, 0, 0, bw, bh);
    }

    static void caixa(int[] de, int[] para, int bw, int bh, int r, boolean horizontal) {
        int n = horizontal ? bw : bh, linhas = horizontal ? bh : bw;
        for (int l = 0; l < linhas; l++) {
            long sa = 0, sr = 0, sg = 0, sb = 0;
            for (int k = -r; k <= r; k++) {
                int c = de[idx(l, Math.max(0, Math.min(n - 1, k)), bw, horizontal)];
                sa += c >>> 24; sr += (c >> 16) & 0xFF; sg += (c >> 8) & 0xFF; sb += c & 0xFF;
            }
            int t = 2 * r + 1;
            for (int k = 0; k < n; k++) {
                para[idx(l, k, bw, horizontal)] = (int) (sa / t) << 24 | (int) (sr / t) << 16 | (int) (sg / t) << 8 | (int) (sb / t);
                int sai = de[idx(l, Math.max(0, k - r), bw, horizontal)], entra = de[idx(l, Math.min(n - 1, k + r + 1), bw, horizontal)];
                sa += (entra >>> 24) - (sai >>> 24);
                sr += ((entra >> 16) & 0xFF) - ((sai >> 16) & 0xFF);
                sg += ((entra >> 8) & 0xFF) - ((sai >> 8) & 0xFF);
                sb += (entra & 0xFF) - (sai & 0xFF);
            }
        }
    }

    static int idx(int linha, int k, int bw, boolean horizontal) {
        return horizontal ? linha * bw + k : k * bw + linha;
    }
}
