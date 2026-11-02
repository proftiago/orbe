package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;

// Mapa muscular (como o do Bevel): o corpo de frente e de costas, com cada
// grupo pintado pelo frescor (cansado = laranja/vermelho), pelas séries ou
// pelo volume do último mês. Tocar num músculo mostra o número dele.
class Corpo {
    static final String[] MODOS = {I18n.t("Frescor"), I18n.t("Séries"), I18n.t("Volume")};
    final Health h;
    final int d;
    int modo;
    LinearLayout caixa;

    Corpo(Health h) { this.h = h; d = h.d; }

    // valores por grupo (na ordem de Forca.GRUPOS) para o modo atual
    double[] valores() {
        if (modo == 0) {
            List<Forca.Sessao> l = h.fonte != null ? Forca.sessoes(h, h.fonte, 4) : Musculacao.paraForca(h, 4);
            return Forca.frescor(l);
        }
        double[] v = new double[Forca.GRUPOS.length];
        LocalDate desde = LocalDate.now(Dia.FUSO).minusDays(29);
        JSONArray s = Musculacao.sessoes(h);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            if (Dia.dia(Instant.ofEpochMilli(se.optLong("id"))).isBefore(desde)) continue;
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++) {
                JSONObject e = ex.optJSONObject(j);
                int g = Arrays.asList(Forca.GRUPOS).indexOf(Exercicios.grupoDe(e.optString("nome")));
                JSONArray ss = e.optJSONArray("series");
                if (g < 0 || ss == null) continue;
                if (modo == 1) v[g] += ss.length();
                else for (int q = 0; q < ss.length(); q++) v[g] += ss.optJSONObject(q).optDouble("kg", 0) * ss.optJSONObject(q).optInt("reps", 0);
            }
        }
        return v;
    }

    View cartao() {
        caixa = h.cartao();
        pintar();
        return caixa;
    }

    void pintar() {
        caixa.removeAllViews();
        TextView t = h.texto(I18n.t("Mapa muscular"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        caixa.addView(t);
        caixa.addView(h.texto(modo == 0 ? I18n.t("Quanto cada grupo já se recuperou dos últimos treinos") : modo == 1 ? I18n.t("Séries por grupo nos últimos 30 dias") : I18n.t("Volume (kg × repetições) nos últimos 30 dias"), 12, Tema.texto3));
        LinearLayout chips = new LinearLayout(h);
        chips.setPadding(0, 10 * d, 0, 0);
        for (int i = 0; i < MODOS.length; i++) {
            final int m = i;
            TextView ch = h.texto(MODOS[i], 12, i == modo ? Tema.textoBotao : Tema.texto2);
            ch.setTypeface(h.medio);
            ch.setGravity(Gravity.CENTER);
            ch.setPadding(0, 6 * d, 0, 6 * d);
            ch.setBackground(h.fundoCor(i == modo ? Tema.botao : Tema.trilho, 14));
            ch.setOnClickListener(v -> { modo = m; pintar(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 6 * d;
            chips.addView(ch, p);
        }
        caixa.addView(chips);
        double[] v = valores();
        double max = 0;
        for (double x : v) max = Math.max(max, x);
        Figura f = new Figura(h, v, modo, max);
        TextView info = h.texto(I18n.t("Toque num músculo para ver o número."), 12, Tema.texto3);
        info.setGravity(Gravity.CENTER);
        f.aoTocar = g -> info.setText(Forca.GRUPOS[g] + ": " + texto(v[g]));
        LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(-1, 250 * d);
        fp.topMargin = 12 * d;
        caixa.addView(f, fp);
        caixa.addView(info, h.margem(4));
        // legenda
        LinearLayout leg = new LinearLayout(h);
        leg.setGravity(Gravity.CENTER);
        leg.setPadding(0, 8 * d, 0, 0);
        if (modo == 0) {
            h.itemLegenda(leg, cor(0, 100, 0), I18n.t("recuperado"));
            h.itemLegenda(leg, cor(0, 55, 0), I18n.t("cansado"));
            h.itemLegenda(leg, cor(0, 15, 0), I18n.t("esgotado"));
        } else {
            h.itemLegenda(leg, Tema.trilho, I18n.t("nada"));
            h.itemLegenda(leg, cor(modo, 0.35, 1), I18n.t("menos"));
            h.itemLegenda(leg, cor(modo, 1, 1), I18n.t("mais"));
        }
        caixa.addView(leg);
        if (modo > 0 && max == 0) {
            TextView vz = h.texto(I18n.t("Registre treinos em Força (com séries) para o mapa se colorir."), 12, Tema.texto3);
            vz.setGravity(Gravity.CENTER);
            vz.setPadding(0, 8 * d, 0, 0);
            caixa.addView(vz);
        }
    }

    String texto(double x) {
        if (modo == 0) return Math.round(x) + "% recuperado";
        if (modo == 1) return Math.round(x) + (Math.round(x) == 1 ? I18n.t(" série") : I18n.t(" séries"));
        return String.format(Dados.BR, "%,d kg", Math.round(x));
    }

    // Cor de um grupo: frescor (cinza-azulado quando recuperado → amarelo → laranja → vermelho) ou intensidade
    static int cor(int modo, double v, double max) {
        if (modo == 0) {
            if (v >= 90) return Tema.escuro ? 0xFF3A4152 : 0xFFD9DEEA;
            if (v >= 60) return 0xFFF5C344;
            if (v >= 30) return 0xFFFF8A3D;
            return 0xFFFF5A5F;
        }
        if (max <= 0 || v <= 0) return Tema.escuro ? 0xFF2C2F38 : 0xFFE4E7EE;
        int base = modo == 1 ? Tema.AZUL : Tema.ESFORCO;
        int a = (int) (0x40 + 0xBF * Math.min(1, v / max));
        return Tema.comAlfa(base, a);
    }

    interface Toque { void grupo(int g); }

    // Desenho anatômico (frente e costas): silhueta suave por baixo e cada músculo como
    // uma forma curva por cima; os vãos entre eles desenham as linhas do corpo. As formas
    // são definidas para o lado esquerdo (unidades 100 × 220) e espelhadas para o direito.
    static class Figura extends View {
        final double[] v;
        final int modo;
        final double max;
        Toque aoTocar;
        int escolhido = -1;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

        // {grupo, lado (0 frente / 1 costas), espelhar (1 = desenha dos dois lados), pontos x,y…}
        static final float[][] MUSC = {
            // ---- frente ----
            {2, 0, 1, 37, 37, 30, 38, 24, 42, 21, 49, 22, 56, 27, 58, 32, 52, 35, 45},                // deltoide
            {0, 0, 1, 49.4f, 40, 42, 39, 37, 41, 34, 47, 35, 54, 39, 58, 45, 59, 49.4f, 57},          // peitoral
            {3, 0, 1, 26, 59, 31, 60, 32, 68, 30, 78, 27, 83, 23, 82, 22, 74, 23, 65},                 // bíceps
            {3, 0, 1, 23, 86, 28, 86, 28, 93, 25, 103, 22, 111, 18, 111, 18, 101, 20, 92},             // antebraço
            {6, 0, 1, 41.5f, 61, 49.3f, 61, 49.3f, 69, 41.5f, 69},                                     // abdômen (gomo 1)
            {6, 0, 1, 41.5f, 71, 49.3f, 71, 49.3f, 79, 41.5f, 79},                                     // gomo 2
            {6, 0, 1, 42, 81, 49.3f, 81, 49.3f, 92, 44, 91},                                           // gomo 3
            {6, 0, 1, 36, 61, 40, 62, 40, 78, 41, 90, 38, 92, 36, 84, 35, 72},                         // oblíquo
            {4, 0, 1, 37, 104, 43, 106, 48.5f, 112, 48, 132, 46, 150, 42, 157, 38, 152, 35, 138, 34, 118}, // quadríceps
            {4, 0, 1, 38, 166, 43, 164, 46, 168, 46.5f, 182, 45, 198, 42, 203, 39, 198, 37, 184},      // canela/panturrilha
            // ---- costas ----
            {1, 1, 0, 50, 29, 56, 33, 63, 37, 60, 42, 54, 50, 50, 58, 46, 50, 40, 42, 37, 37, 44, 33},  // trapézio
            {2, 1, 1, 37, 37, 30, 38, 24, 42, 21, 49, 22, 56, 27, 58, 32, 52, 35, 45},                 // deltoide
            {1, 1, 1, 37, 44, 41, 46, 47, 56, 49.3f, 62, 49.3f, 80, 45, 86, 40, 84, 36, 72, 35, 56},   // dorsal
            {6, 1, 1, 44, 86, 49.3f, 84, 49.3f, 97, 45, 97, 42, 93},                                   // lombar
            {3, 1, 1, 25, 58, 31, 59, 32, 67, 31, 78, 27, 83, 23, 81, 22, 72, 23, 63},                 // tríceps
            {3, 1, 1, 23, 86, 28, 86, 28, 93, 25, 103, 22, 111, 18, 111, 18, 101, 20, 92},             // antebraço
            {5, 1, 1, 49.3f, 99, 49.3f, 121, 44, 125, 38, 122, 35, 114, 36, 104, 42, 99},              // glúteo
            {4, 1, 1, 36, 126, 42, 127, 48.5f, 129, 48, 146, 45, 159, 40, 159, 36, 148, 35, 136},      // posterior da coxa
            {4, 1, 1, 37, 165, 42, 162, 47, 166, 47.5f, 178, 45, 192, 42, 202, 39, 196, 36.5f, 180},   // panturrilha
        };
        // silhueta: metade esquerda, do pescoço até o pé (espelhada para fechar o contorno)
        static final float[] SIL = {46, 25, 44, 31, 36, 34, 26, 37, 20, 43, 18, 54, 18, 66, 16, 84, 14, 100, 12, 112, 10, 120, 13, 126,
            18, 124, 20, 113, 23, 100, 26, 88, 29, 79, 32, 65, 34, 70, 35, 86, 35, 96, 33, 106, 32, 126, 34, 146, 36, 160, 35, 172, 36, 190,
            38, 204, 35, 211, 37, 215, 47, 215, 47, 205, 48, 190, 49, 172, 48.5f, 160, 49.5f, 140, 49.8f, 112, 50, 108};

        Figura(Context c, double[] v, int modo, double max) { super(c); this.v = v; this.modo = modo; this.max = max; }

        float escala, ox0, ox1, oy;

        void medir() {
            float w = getWidth(), hh = getHeight();
            escala = Math.min((hh - 16 * getResources().getDisplayMetrics().density) / 220f, w / 2 / 112f);
            ox0 = w / 4 - 50 * escala;
            ox1 = 3 * w / 4 - 50 * escala;
            oy = 2 * getResources().getDisplayMetrics().density;
        }

        // curva fechada e suave pelos pontos (Catmull-Rom convertida em Bézier)
        android.graphics.Path suave(float[] xy, float ox, boolean espelho) {
            int n = xy.length / 2;
            float[] x = new float[n], y = new float[n];
            for (int i = 0; i < n; i++) {
                float px = espelho ? 100 - xy[2 * i] : xy[2 * i];
                x[i] = ox + px * escala;
                y[i] = oy + xy[2 * i + 1] * escala;
            }
            android.graphics.Path pa = new android.graphics.Path();
            pa.moveTo(x[0], y[0]);
            for (int i = 0; i < n; i++) {
                int i0 = (i - 1 + n) % n, i1 = i, i2 = (i + 1) % n, i3 = (i + 2) % n;
                float c1x = x[i1] + (x[i2] - x[i0]) / 6, c1y = y[i1] + (y[i2] - y[i0]) / 6;
                float c2x = x[i2] - (x[i3] - x[i1]) / 6, c2y = y[i2] - (y[i3] - y[i1]) / 6;
                pa.cubicTo(c1x, c1y, c2x, c2y, x[i2], y[i2]);
            }
            pa.close();
            return pa;
        }

        android.graphics.Path silhueta(float ox) {
            int n = SIL.length / 2;
            float[] todos = new float[n * 4];
            for (int i = 0; i < n; i++) { todos[2 * i] = SIL[2 * i]; todos[2 * i + 1] = SIL[2 * i + 1]; }
            for (int i = 0; i < n; i++) {                  // volta pelo lado direito, de baixo para cima
                todos[2 * (n + i)] = 100 - SIL[2 * (n - 1 - i)];
                todos[2 * (n + i) + 1] = SIL[2 * (n - 1 - i) + 1];
            }
            return suave(todos, ox, false);
        }

        // lista de {grupo, path} já posicionados
        java.util.List<Object[]> formas() {
            java.util.List<Object[]> l = new java.util.ArrayList<>();
            for (float[] m : MUSC) {
                float ox = m[1] == 0 ? ox0 : ox1;
                float[] pts = java.util.Arrays.copyOfRange(m, 3, m.length);
                l.add(new Object[]{(int) m[0], suave(pts, ox, false)});
                if (m[2] == 1) l.add(new Object[]{(int) m[0], suave(pts, ox, true)});
            }
            return l;
        }

        @Override
        protected void onDraw(Canvas c) {
            medir();
            float d = getResources().getDisplayMetrics().density;
            int base = Tema.escuro ? 0xFF262932 : 0xFFE6E9F0;
            int contorno = Tema.escuro ? 0xFF15161B : 0xFFFFFFFF;
            for (float ox : new float[]{ox0, ox1}) {
                p.setStyle(Paint.Style.FILL);
                p.setColor(base);
                c.drawPath(silhueta(ox), p);
                c.drawOval(ox + 40.5f * escala, oy + 2 * escala, ox + 59.5f * escala, oy + 25 * escala, p);   // cabeça
            }
            for (Object[] f : formas()) {
                int g = (Integer) f[0];
                android.graphics.Path pa = (android.graphics.Path) f[1];
                p.setStyle(Paint.Style.FILL);
                p.setColor(cor(modo, v[g], max));
                c.drawPath(pa, p);
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(Math.max(1.2f, 0.9f * escala));
                p.setColor(g == escolhido ? Tema.texto : contorno);
                if (g == escolhido) p.setStrokeWidth(1.8f * d);
                c.drawPath(pa, p);
            }
            p.setStyle(Paint.Style.FILL);
            p.setTextAlign(Paint.Align.CENTER);
            p.setTextSize(11 * d);
            p.setTypeface(Tema.fMedio);
            p.setColor(Tema.texto3);
            c.drawText(I18n.t("Frente"), ox0 + 50 * escala, getHeight() - 2 * d, p);
            c.drawText(I18n.t("Costas"), ox1 + 50 * escala, getHeight() - 2 * d, p);
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (e.getAction() != MotionEvent.ACTION_DOWN) return e.getAction() == MotionEvent.ACTION_UP;
            medir();
            android.graphics.Region clip = new android.graphics.Region(0, 0, getWidth(), getHeight());
            for (Object[] f : formas()) {
                android.graphics.Region r = new android.graphics.Region();
                r.setPath((android.graphics.Path) f[1], clip);
                if (r.contains((int) e.getX(), (int) e.getY())) {
                    escolhido = (Integer) f[0];
                    performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                    if (aoTocar != null) aoTocar.grupo(escolhido);
                    invalidate();
                    return true;
                }
            }
            return true;
        }
    }
}
