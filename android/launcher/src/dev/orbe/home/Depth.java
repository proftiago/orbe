package dev.orbe.home;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.View;

import java.util.ArrayDeque;

/** Relógio com profundidade (como a tela de bloqueio do iPhone): o que está na frente do céu
 *  no papel de parede (montanha, prédio, pessoa) é desenhado por cima dos números. */
final class Depth {
    /** Primeiro plano do papel de parede (o céu fica transparente). Mesmo tamanho do papel de parede reduzido. */
    static Bitmap foreground;

    /** Separa o céu: começa pela linha de cima e vai "pintando" os vizinhos parecidos (aceita degradês suaves). */
    static Bitmap compute(Bitmap wall) {
        if (wall == null) return null;
        int w = wall.getWidth(), h = wall.getHeight();
        int[] px = new int[w * h];
        wall.getPixels(px, 0, w, 0, 0, w, h);
        boolean[] sky = new boolean[w * h];
        ArrayDeque<Integer> q = new ArrayDeque<>();
        long r = 0, g = 0, b = 0;
        for (int x = 0; x < w; x++) { int c = px[x]; r += Color.red(c); g += Color.green(c); b += Color.blue(c); }
        int top = Color.rgb((int) (r / w), (int) (g / w), (int) (b / w));
        for (int x = 0; x < w; x++) if (dist(px[x], top) < 60) { sky[x] = true; q.add(x); }
        int[] dx = {1, -1, 0, 0}, dy = {0, 0, 1, -1};
        while (!q.isEmpty()) {
            int i = q.poll(), x = i % w, y = i / w;
            for (int k = 0; k < 4; k++) {
                int nx = x + dx[k], ny = y + dy[k];
                if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                int j = ny * w + nx;
                if (sky[j]) continue;
                // vizinho parecido com o pixel atual (degradê). O céu pode ir do roxo ao laranja,
                // por isso o limite em relação à cor do topo é largo.
                if (dist(px[j], px[i]) < 12 && dist(px[j], top) < 600) { sky[j] = true; q.add(j); }
            }
        }
        // Manchas pequenas de "primeiro plano" no meio do céu (pontinhos, brilho do sol) viram céu
        int[] lab = new int[w * h];
        int minSize = Math.max(40, w * h / 400);
        ArrayDeque<Integer> cq = new ArrayDeque<>();
        java.util.ArrayList<Integer> comp = new java.util.ArrayList<>();
        for (int s0 = 0; s0 < w * h; s0++) {
            if (sky[s0] || lab[s0] != 0) continue;
            comp.clear();
            lab[s0] = 1;
            cq.add(s0);
            while (!cq.isEmpty()) {
                int i = cq.poll(), x = i % w, y = i / w;
                comp.add(i);
                for (int k = 0; k < 4; k++) {
                    int nx = x + dx[k], ny = y + dy[k];
                    if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
                    int j = ny * w + nx;
                    if (!sky[j] && lab[j] == 0) { lab[j] = 1; cq.add(j); }
                }
            }
            if (comp.size() < minSize) for (int i : comp) sky[i] = true;
        }
        int fg = 0;
        for (int i = 0; i < px.length; i++) { if (sky[i]) px[i] = 0; else fg++; }
        // Sem céu de verdade (foto sem céu, ou tudo é "primeiro plano"): não usa o efeito
        if (fg > px.length * 0.9 || fg < px.length * 0.04) return null;
        Bitmap out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        out.setPixels(px, 0, w, 0, 0, w, h);
        return out;
    }

    private static int dist(int a, int b) {
        return Math.abs(Color.red(a) - Color.red(b)) + Math.abs(Color.green(a) - Color.green(b)) + Math.abs(Color.blue(a) - Color.blue(b));
    }

    /** O relógio: os números e, por cima, o pedaço do primeiro plano que fica atrás deles na tela. */
    static final class Clock extends View {
        private final Home home;
        private String text = "";
        private final Paint tp = new Paint(Paint.ANTI_ALIAS_FLAG), ip = new Paint(Paint.FILTER_BITMAP_FLAG);
        private final android.graphics.Matrix sm = new android.graphics.Matrix();
        private final int[] loc = new int[2];
        private final Rect lastSrc = new Rect();
        private Bitmap lastF;
        private boolean covers;          // o primeiro plano tamparia os números: não desenha
        /** Relógio adaptável (iOS 26): os números esticam para baixo até encostar no primeiro plano. */
        private float stretch = 1f;
        private final Rect cap = new Rect();

        Clock(Home h) {
            super(h);
            home = h;
            tp.setColor(Ui.WHITE);
            tp.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
            tp.setShadowLayer(Ui.dp(6), 0, Ui.dp(1), 0x59000000);
            tp.setLetterSpacing(-0.02f);
        }

        void setText(String s) {
            if (s.equals(text)) return;
            text = s;
            invalidate();
        }

        boolean deep() { return Prefs.depth() && foreground != null; }

        @Override protected void onMeasure(int ws, int hs) {
            tp.setTextSize(Ui.dp(deep() ? 104 : 72));
            Paint.FontMetrics fm = tp.getFontMetrics();
            float s = deep() ? stretch : 1f;
            tp.getTextBounds("0", 0, 1, cap);
            float capH = cap.height();
            // espaço acima dos números + números esticados + um pouco abaixo
            float hgt = (-fm.ascent - capH) + capH * s + fm.descent + Ui.dp(8);
            setMeasuredDimension(MeasureSpec.getSize(ws), (int) Math.ceil(hgt));
        }

        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            float s = deep() ? targetStretch() : 1f;
            if (Math.abs(s - stretch) > 0.02f) {
                stretch = s;
                post(this::requestLayout);
            }
        }

        /** Quanto esticar: do topo dos números até um pouco abaixo do contorno do primeiro plano. */
        private float targetStretch() {
            Bitmap f = foreground;
            if (f == null || text.isEmpty() || home.screenH == 0) return 1f;
            tp.setTextSize(Ui.dp(104));
            Paint.FontMetrics fm = tp.getFontMetrics();
            tp.getTextBounds("0", 0, 1, cap);
            float capH = cap.height();
            // Posição na tela sem a rolagem de Hoje e sem o deslocamento do modo de edição
            getLocationOnScreen(loc);
            View parent = (View) getParent();
            float y0 = loc[1] + home.today.getScrollY() - parent.getTranslationY();
            float digitsTop = y0 + (-fm.ascent - capH);
            // Colunas da tela onde ficam os números (Hoje ocupa a largura toda)
            float tw = tp.measureText(text);
            float left = getLeft() + parent.getLeft() + (getWidth() - tw) / 2f, right = left + tw;
            int fw = f.getWidth(), fh = f.getHeight();
            float zoom = Spatial.on() ? 1.07f : 1f;
            int x0 = Ui.clamp(Math.round(((left - home.screenW / 2f) / zoom + home.screenW / 2f) * fw / home.screenW), 0, fw - 1);
            int x1 = Ui.clamp(Math.round(((right - home.screenW / 2f) / zoom + home.screenW / 2f) * fw / home.screenW), 0, fw - 1);
            int best = fh;
            for (int x = x0; x <= x1; x += 2)
                for (int y = 0; y < best; y++) if ((f.getPixel(x, y) >>> 24) != 0) { best = y; break; }
            if (best >= fh) return 1f;
            float sky = ((best * home.screenH / (float) fh) - home.screenH / 2f) * zoom + home.screenH / 2f;
            // Os números entram um pouco atrás do primeiro plano (o efeito de profundidade aparece)
            float want = (sky + capH * 0.22f - digitsTop) / capH;
            return Math.max(1f, Math.min(1.75f, want));
        }

        @Override protected void onDraw(Canvas c) {
            tp.setTextSize(Ui.dp(deep() ? 104 : 72));
            Paint.FontMetrics fm = tp.getFontMetrics();
            float x = deep() ? (getWidth() - tp.measureText(text)) / 2f : Ui.dp(2);
            if (deep() && stretch > 1.01f) {
                // Estica só na vertical, a partir do topo dos números
                tp.getTextBounds("0", 0, 1, cap);
                float top = -fm.ascent - cap.height();
                c.save();
                c.scale(1f, stretch, 0, top);
                c.drawText(text, x, -fm.ascent, tp);
                c.restore();
            } else c.drawText(text, x, -fm.ascent, tp);
            if (!deep()) return;
            // Pedaço do primeiro plano que fica exatamente atrás deste view na tela
            Bitmap f = foreground;
            getLocationOnScreen(loc);
            float sx = f.getWidth() / (float) home.screenW, sy = f.getHeight() / (float) home.screenH;
            Rect src = new Rect(Math.round(loc[0] * sx), Math.round(loc[1] * sy),
                Math.round((loc[0] + getWidth()) * sx), Math.round((loc[1] + getHeight()) * sy));
            if (src.bottom <= 0 || src.top >= f.getHeight() || src.right <= 0 || src.left >= f.getWidth()) return;
            if (f != lastF || !src.equals(lastSrc)) { lastF = f; lastSrc.set(src); // só a altura normal dos números conta: a parte esticada pode entrar atrás do primeiro plano
                covers = coverage(f, new Rect(src.left, src.top, src.right, src.top + Math.round((src.bottom - src.top) / stretch))) > 0.4f; }
            if (covers) return;
            if (Spatial.on()) {
                // Mesma camada (e mesma posição) que a cena espacial desenha por trás: fica alinhado ao inclinar
                c.save();
                c.translate(-loc[0], -loc[1]);
                Spatial.frontMatrix(sm, home.screenW, home.screenH);
                c.concat(sm);
                c.drawBitmap(Spatial.front, 0, 0, ip);
                c.restore();
                return;
            }
            c.drawBitmap(f, src, new RectF(0, 0, getWidth(), getHeight()), ip);
        }

        /** Quanto do retângulo é primeiro plano (0–1), olhando uma grade de pontos. */
        private static float coverage(Bitmap f, Rect r) {
            int n = 0, on = 0;
            for (int y = Math.max(0, r.top); y < Math.min(f.getHeight(), r.bottom); y += 3)
                for (int x = Math.max(0, r.left); x < Math.min(f.getWidth(), r.right); x += 3) {
                    n++;
                    if ((f.getPixel(x, y) >>> 24) != 0) on++;
                }
            return n == 0 ? 0 : on / (float) n;
        }
    }
}
