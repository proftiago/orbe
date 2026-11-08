package dev.orbe.health;

import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.util.Locale;

// Tela cheia que entra pela direita, com o título centralizado em maiúsculas, e as peças
// repetidas das telas de detalhe: linha de indicador e cartão de explicação.
class Tela {
    static final int AZUL_LINK = 0xFF7D9BFF, BOM = 0xFF16DF97, RUIM = 0xFFFFA726;

    final Health h;
    final int d;
    final ScrollView rol;
    final LinearLayout c;
    final Runnable anterior;
    Runnable aoFechar;

    Tela(Health h, String titulo) {
        this.h = h;
        d = h.d;
        anterior = h.telaAberta;
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setClickable(true);
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        rol.addView(c);
        c.addView(topo(h, titulo, this::fechar));
        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    void fechar() {
        h.telaAberta = anterior;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
        if (aoFechar != null) aoFechar.run();
    }

    static View topo(Health h, String titulo, Runnable voltar) {
        FrameLayout f = new FrameLayout(h);
        TextView t = h.texto(titulo.toUpperCase(I18n.local), 20, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setLetterSpacing(0.08f);
        t.setGravity(Gravity.CENTER);
        t.setMaxLines(1);
        // títulos longos encolhem para caber entre o botão de voltar e a borda
        t.setAutoSizeTextTypeUniformWithConfiguration(13, 20, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
        t.setPadding(46 * h.d, 0, 46 * h.d, 0);
        f.addView(t, new FrameLayout.LayoutParams(-1, 52 * h.d));
        android.widget.ImageView b = h.botaoIcone(R.drawable.ic_voltar);
        b.setBackground(null);
        b.setContentDescription(I18n.t("Voltar"));
        b.setOnClickListener(v -> voltar.run());
        f.addView(b, new FrameLayout.LayoutParams(44 * h.d, 44 * h.d, Gravity.CENTER_VERTICAL));
        return f;
    }

    // NOME ............ valor ▲  (seta: 1 sobe, -1 desce, 0 nenhuma; boa = verde, ruim = laranja)
    static View indicador(Health h, String nome, String valor, int seta, boolean setaBoa) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 12 * h.d, 0, 12 * h.d);
        l.addView(nomeForte(h, nome), new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(valor, 17, Tema.texto);
        v.setTypeface(Tema.fNumeroM);
        l.addView(v);
        TextView s = h.texto(seta > 0 ? "▲" : seta < 0 ? "▼" : " ", 9, setaBoa ? BOM : RUIM);
        s.setPadding(6 * h.d, 0, 0, 0);
        s.setGravity(Gravity.CENTER);
        l.addView(s, new LinearLayout.LayoutParams(18 * h.d, -2));
        return l;
    }

    static TextView nomeForte(Health h, String nome) {
        TextView n = h.texto(I18n.t(nome).toUpperCase(I18n.local), 12, Tema.texto2);
        n.setTypeface(Tema.fSemi);
        n.setLetterSpacing(0.07f);
        return n;
    }

    // Texto curto de orientação, com contorno azul e um link para perguntar ao Coach
    static View explicacao(Health h, String texto, String link, Runnable ao) {
        LinearLayout k = new LinearLayout(h);
        k.setOrientation(LinearLayout.VERTICAL);
        k.setPadding(16 * h.d, 14 * h.d, 16 * h.d, 14 * h.d);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setCornerRadius(14 * h.d);
        g.setColor(Tema.cartao);
        g.setStroke(Math.max(1, h.d), 0x665F7FE0);
        k.setBackground(g);
        TextView x = h.texto(texto, 14, Tema.texto);
        x.setLineSpacing(0, 1.25f);
        k.addView(x);
        if (link != null) {
            TextView a = h.texto(I18n.t(link).toUpperCase(I18n.local) + "  →", 11, AZUL_LINK);
            a.setTypeface(Tema.fSemi);
            a.setLetterSpacing(0.08f);
            a.setPadding(0, 10 * h.d, 0, 0);
            k.addView(a);
            k.setOnClickListener(v -> ao.run());
        }
        return k;
    }

    // Linha tocável do "Meu dia"
    static View linhaDia(Health h, int icone, String titulo, String sub, Runnable ao) {
        LinearLayout l = h.cartao();
        l.setOrientation(LinearLayout.HORIZONTAL);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(14 * h.d, 12 * h.d, 14 * h.d, 12 * h.d);
        android.widget.ImageView e = new android.widget.ImageView(h);
        e.setImageResource(icone);
        e.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto2));
        LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(24 * h.d, 24 * h.d);
        ep.leftMargin = 4 * h.d;
        ep.rightMargin = 6 * h.d;
        l.addView(e, ep);
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(8 * h.d, 0, 8 * h.d, 0);
        TextView t = h.texto(titulo, 15, Tema.texto);
        t.setTypeface(Tema.fMedio);
        tx.addView(t);
        if (sub != null && !sub.isEmpty()) tx.addView(h.texto(sub, 12, Tema.texto3));
        l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        l.addView(h.texto("›", 18, Tema.texto3));
        l.setOnClickListener(v -> ao.run());
        return l;
    }

    // Título da IA sem o emoji do começo
    static String semEmoji(String s) { return s == null ? null : s.replaceFirst("^[^\\p{L}\\p{N}]+", ""); }

    static String dec(double v) { return String.format(Locale.ROOT, "%.1f", v); }
}
