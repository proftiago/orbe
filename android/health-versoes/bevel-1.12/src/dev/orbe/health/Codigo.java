package dev.orbe.health;

import android.graphics.Bitmap;

import java.util.HashMap;
import java.util.Map;

// Leitor de código de barras EAN-13 / UPC-A (os de produto de mercado) a
// partir de uma foto, sem biblioteca: varre várias linhas (e colunas, se a
// foto estiver de lado), mede a largura das barras e compara com os padrões.
// O resultado mais votado que passa no dígito verificador ganha.
final class Codigo {
    // larguras (espaço, barra, espaço, barra) dos dígitos do lado esquerdo, paridade ímpar (L)
    static final int[][] L = {{3, 2, 1, 1}, {2, 2, 2, 1}, {2, 1, 2, 2}, {1, 4, 1, 1}, {1, 1, 3, 2},
        {1, 2, 3, 1}, {1, 1, 1, 4}, {1, 3, 1, 2}, {1, 2, 1, 3}, {3, 1, 1, 2}};
    static final String[] PRIMEIRO = {"LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLG", "LGLGLG", "LGLGGL", "LGGLGL"};

    static String ler(Bitmap foto) {
        // reduz para ~1400 px de largura (detalhe suficiente, rápido)
        float esc = Math.min(1f, 1400f / Math.max(foto.getWidth(), foto.getHeight()));
        Bitmap b = esc < 1 ? Bitmap.createScaledBitmap(foto, Math.round(foto.getWidth() * esc), Math.round(foto.getHeight() * esc), true) : foto;
        int w = b.getWidth(), h = b.getHeight();
        int[] px = new int[w * h];
        b.getPixels(px, 0, w, 0, 0, w, h);
        int[] lum = new int[w * h];
        for (int i = 0; i < px.length; i++) {
            int c = px[i];
            lum[i] = (((c >> 16) & 0xFF) * 299 + ((c >> 8) & 0xFF) * 587 + (c & 0xFF) * 114) / 1000;
        }
        Map<String, Integer> votos = new HashMap<>();
        // linhas horizontais (foto em pé) e colunas (código de lado)
        for (int k = 0; k < 2; k++) {
            int n = k == 0 ? h : w, len = k == 0 ? w : h;
            for (int t = 15; t <= 85; t += 2) {
                int pos = n * t / 100;
                int[] linha = new int[len];
                for (int i = 0; i < len; i++) linha[i] = k == 0 ? lum[pos * w + i] : lum[i * w + pos];
                for (int rev = 0; rev < 2; rev++) {
                    String r = decodificar(linha);
                    if (r != null) votos.merge(r, 1, Integer::sum);
                    inverter(linha);
                }
            }
        }
        String melhor = null;
        int max = 0;
        for (Map.Entry<String, Integer> e : votos.entrySet()) if (e.getValue() > max) { max = e.getValue(); melhor = e.getKey(); }
        return melhor;
    }

    static void inverter(int[] a) {
        for (int i = 0, j = a.length - 1; i < j; i++, j--) { int t = a[i]; a[i] = a[j]; a[j] = t; }
    }

    static String decodificar(int[] linha) {
        int n = linha.length;
        // limiar: meio entre o 5º e o 95º percentil da linha (aguenta sombra e brilho)
        int[] hist = new int[256];
        for (int v : linha) hist[v]++;
        int acc = 0, p5 = 0, p95 = 255;
        for (int i = 0; i < 256; i++) { acc += hist[i]; if (acc >= n * 0.05) { p5 = i; break; } }
        acc = 0;
        for (int i = 255; i >= 0; i--) { acc += hist[i]; if (acc >= n * 0.05) { p95 = i; break; } }
        if (p95 - p5 < 40) return null;                      // sem contraste
        int lim = (p5 + p95) / 2;
        // corridas alternadas; a primeira é clara (fundo)
        int[] runs = new int[n];
        int nr = 0, atual = linha[0] < lim ? 1 : 0, tam = 0;
        if (atual == 1) runs[nr++] = 0;
        for (int v : linha) {
            int c = v < lim ? 1 : 0;
            if (c == atual) tam++;
            else { runs[nr++] = tam; tam = 1; atual = c; }
        }
        runs[nr++] = tam;
        // índices pares = claro, ímpares = escuro
        for (int i = 1; i + 59 < nr; i += 2) {
            double m = (runs[i] + runs[i + 1] + runs[i + 2]) / 3.0;
            if (m < 1 || !perto(runs[i], m) || !perto(runs[i + 1], m) || !perto(runs[i + 2], m)) continue;
            if (runs[i - 1] < m * 4) continue;               // zona clara antes do código
            String r = digitos(runs, i + 3);
            if (r != null) return r;
        }
        return null;
    }

    static boolean perto(int v, double m) { return v >= m * 0.5 && v <= m * 1.6; }

    // a partir do primeiro espaço depois da guarda inicial
    static String digitos(int[] runs, int p) {
        StringBuilder par = new StringBuilder(), d = new StringBuilder();
        for (int k = 0; k < 6; k++, p += 4) {
            int[] r = melhor(runs, p);
            if (r == null) return null;
            d.append(r[0]);
            par.append(r[1] == 0 ? 'L' : 'G');
        }
        p += 5;                                              // guarda do meio (espaço, barra, espaço, barra, espaço)
        for (int k = 0; k < 6; k++, p += 4) {
            int[] r = melhor(runs, p);
            if (r == null || r[1] != 0) return null;         // lado direito tem as larguras de L (começando por barra)
            d.append(r[0]);
        }
        int primeiro = -1;
        for (int i = 0; i < 10; i++) if (PRIMEIRO[i].contentEquals(par)) primeiro = i;
        if (primeiro < 0) return null;
        String codigo = primeiro + d.toString();
        return verifica(codigo) ? codigo : null;
    }

    // {dígito, 0 = L / 1 = G} com menor erro relativo, ou null se nada se parece
    static int[] melhor(int[] runs, int p) {
        double soma = runs[p] + runs[p + 1] + runs[p + 2] + runs[p + 3];
        if (soma <= 0) return null;
        double best = 9;
        int bd = -1, bp = 0;
        for (int dig = 0; dig < 10; dig++) {
            for (int g = 0; g < 2; g++) {
                double e = 0;
                for (int j = 0; j < 4; j++) {
                    int esperado = g == 0 ? L[dig][j] : L[dig][3 - j];   // G = L ao contrário
                    e += Math.abs(runs[p + j] / soma * 7 - esperado);
                }
                if (e < best) { best = e; bd = dig; bp = g; }
            }
        }
        return best < 1.6 ? new int[]{bd, bp} : null;
    }

    static boolean verifica(String c) {
        if (c.length() != 13) return false;
        int s = 0;
        for (int i = 0; i < 12; i++) s += (c.charAt(i) - '0') * (i % 2 == 0 ? 1 : 3);
        return (10 - s % 10) % 10 == c.charAt(12) - '0';
    }
}
