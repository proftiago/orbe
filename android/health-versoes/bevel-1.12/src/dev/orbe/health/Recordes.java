package dev.orbe.health;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.TreeMap;

// Recordes pessoais com medalhas e o ranking dos 5 melhores, como no Bevel:
// cardio (distância, duração, ritmo, esforço) a partir de todos os treinos
// guardados, e força por exercício (1RM estimado, carga máxima, melhor série,
// mais repetições). Recorde novo (últimos 3 dias, ainda não visto) ganha selo.
class Recordes {
    static final String[] MEDALHAS = {"🥇", "🥈", "🥉"};

    // Uma marca: valor para ordenar, texto, quando (ms) e de onde veio
    static final class Marca {
        double v;
        String texto, origem;
        long quando;
        Marca(double v, String texto, long quando, String origem) { this.v = v; this.texto = texto; this.quando = quando; this.origem = origem; }
    }

    // {nome da métrica, lista ordenada (melhor primeiro)}
    static final class Ranking {
        final String id, nome;
        final List<Marca> top = new ArrayList<>();
        Ranking(String id, String nome) { this.id = id; this.nome = nome; }
    }

    static List<Ranking> cardio(Context c) {
        Ranking dist = new Ranking("c_dist", I18n.t("Maior distância")), dur = new Ranking("c_dur", I18n.t("Treino mais longo")),
            ritmo = new Ranking("c_ritmo", I18n.t("Ritmo mais rápido")), esf = new Ranking("c_esf", I18n.t("Maior esforço"));
        for (Object[] t : Cardio.treinos(c)) {
            JSONObject o = (JSONObject) t[1];
            if (o.optBoolean("forca")) continue;
            long q = (Long) t[0];
            String nome = o.optString("nome", "Treino");
            if (o.optDouble("dist", 0) >= 100) dist.top.add(new Marca(o.optDouble("dist"), Cardio.km(o.optDouble("dist")), q, nome));
            dur.top.add(new Marca(o.optLong("min"), Health.horas(o.optLong("min")), q, nome));
            double r = Cardio.ritmo(o);
            if (!Double.isNaN(r)) ritmo.top.add(new Marca(-r, Cardio.ritmoTexto(r), q, nome));
            if (o.optInt("esf") > 0) esf.top.add(new Marca(o.optInt("esf"), o.optInt("esf") + "%", q, nome));
        }
        List<Ranking> l = new ArrayList<>();
        for (Ranking k : new Ranking[]{dist, dur, ritmo, esf}) { ordenar(k); if (!k.top.isEmpty()) l.add(k); }
        return l;
    }

    // Força: um conjunto de rankings por exercício
    static TreeMap<String, List<Ranking>> forca(Context c) {
        TreeMap<String, List<Ranking>> m = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        JSONArray s = Musculacao.sessoes(c);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            long q = se.optLong("id");
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex == null) continue;
            for (int j = 0; j < ex.length(); j++) {
                JSONObject e = ex.optJSONObject(j);
                String nome = e.optString("nome");
                JSONArray ss = e.optJSONArray("series");
                if (ss == null || ss.length() == 0) continue;
                double rm = 0, max = 0, melhorSerie = 0, reps = 0;
                String txtSerie = "";
                for (int k = 0; k < ss.length(); k++) {
                    double kg = ss.optJSONObject(k).optDouble("kg", 0);
                    int r = ss.optJSONObject(k).optInt("reps", 0);
                    rm = Math.max(rm, Musculacao.e1rm(kg, r));
                    max = Math.max(max, kg);
                    if (kg * r > melhorSerie) { melhorSerie = kg * r; txtSerie = Health.num(kg) + I18n.t(" kg × ") + r; }
                    reps = Math.max(reps, r);
                }
                List<Ranking> rs = m.computeIfAbsent(nome, x -> {
                    List<Ranking> l = new ArrayList<>();
                    l.add(new Ranking("f_1rm:" + x, I18n.t("1RM estimado")));
                    l.add(new Ranking("f_max:" + x, I18n.t("Carga máxima")));
                    l.add(new Ranking("f_serie:" + x, I18n.t("Melhor série")));
                    l.add(new Ranking("f_reps:" + x, I18n.t("Mais repetições")));
                    return l;
                });
                String quando = se.optString("nome", "Musculação");
                if (rm > 0) rs.get(0).top.add(new Marca(rm, Health.num(Math.round(rm * 10) / 10.0) + I18n.t(" kg"), q, quando));
                if (max > 0) rs.get(1).top.add(new Marca(max, Health.num(max) + I18n.t(" kg"), q, quando));
                if (melhorSerie > 0) rs.get(2).top.add(new Marca(melhorSerie, txtSerie + " (" + Math.round(melhorSerie) + I18n.t(" kg)"), q, quando));
                if (reps > 0) rs.get(3).top.add(new Marca(reps, Math.round(reps) + I18n.t(" reps"), q, quando));
            }
        }
        for (List<Ranking> l : m.values()) {
            for (Ranking k : l) ordenar(k);
            l.removeIf(k -> k.top.isEmpty());
        }
        return m;
    }

    static void ordenar(Ranking k) {
        k.top.sort((a, b) -> a.v != b.v ? Double.compare(b.v, a.v) : Long.compare(a.quando, b.quando));
        while (k.top.size() > 5) k.top.remove(k.top.size() - 1);
    }

    // Recordes atuais (1º lugar), do mais recente para o mais antigo
    static List<Object[]> atuais(Context c) {
        List<Object[]> l = new ArrayList<>();      // {Ranking, Marca, exercício ou null}
        for (Ranking k : cardio(c)) l.add(new Object[]{k, k.top.get(0), null});
        for (java.util.Map.Entry<String, List<Ranking>> e : forca(c).entrySet())
            for (Ranking k : e.getValue()) l.add(new Object[]{k, k.top.get(0), e.getKey()});
        l.sort((a, b) -> Long.compare(((Marca) b[1]).quando, ((Marca) a[1]).quando));
        return l;
    }

    static Set<String> vistos(Context c) {
        return new HashSet<>(c.getSharedPreferences("recordes", Context.MODE_PRIVATE).getStringSet("vistos", new HashSet<>()));
    }

    static String chave(Object[] r) { return ((Ranking) r[0]).id + "@" + ((Marca) r[1]).quando; }

    static boolean novo(Object[] r, Set<String> vistos) {
        long q = ((Marca) r[1]).quando;
        return System.currentTimeMillis() - q < 3L * 86400000 && !vistos.contains(chave(r));
    }

    static void marcarVistos(Context c, List<Object[]> l) {
        Set<String> s = vistos(c);
        for (Object[] r : l) s.add(chave(r));
        c.getSharedPreferences("recordes", Context.MODE_PRIVATE).edit().putStringSet("vistos", s).apply();
    }

    // Notificação de recorde novo (logo que o treino entra no app). Na primeira vez só
    // marca os recordes que já existiam, para não avisar coisas antigas.
    static synchronized void verificarNovos(Context c) {
        android.content.SharedPreferences p = c.getSharedPreferences("recordes", Context.MODE_PRIVATE);
        Set<String> avisados = new HashSet<>(p.getStringSet("avisados", new HashSet<>()));
        List<Object[]> l = atuais(c);
        if (!p.getBoolean("iniciado", false)) {
            for (Object[] r : l) avisados.add(chave(r));
            p.edit().putStringSet("avisados", avisados).putBoolean("iniciado", true).apply();
            return;
        }
        List<Object[]> novos = new ArrayList<>();
        for (Object[] r : l) {
            if (avisados.contains(chave(r))) continue;
            avisados.add(chave(r));
            if (System.currentTimeMillis() - ((Marca) r[1]).quando < 2L * 86400000) novos.add(r);
        }
        p.edit().putStringSet("avisados", avisados).apply();
        if (novos.isEmpty()) return;
        StringBuilder b = new StringBuilder();
        for (Object[] r : novos) b.append(b.length() > 0 ? "\n" : "").append("🥇 ").append(((Marca) r[1]).texto).append(" · ")
            .append(r[2] != null ? r[2] + " · " : "").append(((Ranking) r[0]).nome);
        String titulo = novos.size() == 1 ? I18n.t("🏅 Novo recorde!") : "🏅 " + novos.size() + I18n.t(" recordes novos!");
        Manha.avisar(c, 12, titulo, b.toString(), 4, false);
    }

    // Os recordes que este treino bateu (para o detalhe da atividade)
    static List<String> doTreino(Context c, long id) {
        List<String> r = new ArrayList<>();
        for (Ranking k : cardio(c)) for (int i = 0; i < k.top.size(); i++)
            if (k.top.get(i).quando == id) r.add(MEDALHAS[Math.min(2, i)].substring(0) + " " + (i == 0 ? k.nome : (i + 1) + "º · " + k.nome));
        return r;
    }

    static String data(long ms) {
        LocalDate d = Dia.dia(Instant.ofEpochMilli(ms));
        return d.getDayOfMonth() + "/" + d.getMonthValue() + "/" + (d.getYear() % 100);
    }

    // ================= cartão da aba Fitness =================

    static View cartao(Health h) {
        int d = h.d;
        LinearLayout k = h.cartao();
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(I18n.t("Recordes"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        topo.addView(h.texto("›", 20, Tema.texto3));
        k.addView(topo);
        List<Object[]> l = atuais(h);
        Set<String> vistos = vistos(h);
        if (l.isEmpty()) {
            k.addView(h.texto(I18n.t("Seus melhores treinos aparecem aqui com medalhas."), 13, Tema.texto3));
        } else {
            for (int i = 0; i < Math.min(3, l.size()); i++) {
                Object[] r = l.get(i);
                k.addView(linha(h, r, novo(r, vistos)), h.margem(10));
            }
        }
        k.setOnClickListener(v -> { if (h.telaAberta == null) new Recordes(h).abrir(); });
        return k;
    }

    static View linha(Health h, Object[] r, boolean novo) {
        int d = h.d;
        Ranking k = (Ranking) r[0];
        Marca m = (Marca) r[1];
        LinearLayout lin = new LinearLayout(h);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        TextView md = h.texto("🥇", 20, Tema.texto);
        md.setGravity(Gravity.CENTER);
        md.setBackground(h.fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x26), 18));
        lin.addView(md, new LinearLayout.LayoutParams(36 * d, 36 * d));
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(10 * d, 0, 0, 0);
        TextView n = h.texto(m.texto, 15, Tema.texto);
        n.setTypeface(h.medio);
        tx.addView(n);
        tx.addView(h.texto((r[2] != null ? r[2] + " · " : "") + k.nome + " · " + data(m.quando), 12, Tema.texto3));
        lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (novo) {
            TextView nv = h.texto(I18n.t("Novo"), 11, Tema.tinta(Tema.ENERGIA));
            nv.setTypeface(Tema.fSemi);
            nv.setPadding(8 * d, 3 * d, 8 * d, 3 * d);
            nv.setBackground(h.fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x2E), 10));
            lin.addView(nv);
        }
        return lin;
    }

    // ================= tela =================

    final Health h;
    final int d;
    ScrollView rol;
    LinearLayout corpo;
    boolean modoForca;
    String exercicio;
    TextView chCardio, chForca;

    Recordes(Health h) { this.h = h; d = h.d; }

    void abrir() {
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        rol.addView(c);
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setContentDescription(I18n.t("Voltar"));
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView t = h.texto(I18n.t("Recordes"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);
        LinearLayout chips = new LinearLayout(h);
        chips.setPadding(0, 14 * d, 0, 0);
        chCardio = chip(I18n.t("Cardio"));
        chForca = chip(I18n.t("Força"));
        chCardio.setOnClickListener(v -> { modoForca = false; preencher(); });
        chForca.setOnClickListener(v -> { modoForca = true; preencher(); });
        chips.addView(chCardio, new LinearLayout.LayoutParams(0, -2, 1));
        LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(0, -2, 1);
        fp.leftMargin = 6 * d;
        chips.addView(chForca, fp);
        c.addView(chips);
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        c.addView(corpo);
        preencher();
        marcarVistos(h, atuais(h));

        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    void fechar() {
        h.telaAberta = null;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
        h.recarregarFitness();
    }

    TextView chip(String s) {
        TextView t = h.texto(s, 13, Tema.texto2);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 8 * d, 0, 8 * d);
        return t;
    }

    void pintar(TextView t, boolean sel) {
        t.setTextColor(sel ? Tema.textoBotao : Tema.texto2);
        t.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
    }

    void preencher() {
        pintar(chCardio, !modoForca);
        pintar(chForca, modoForca);
        corpo.removeAllViews();
        if (!modoForca) {
            List<Ranking> l = cardio(h);
            if (l.isEmpty()) vazio(I18n.t("Nenhum treino de cardio guardado ainda."));
            for (Ranking k : l) corpo.addView(bloco(k), h.margem(12));
            return;
        }
        TreeMap<String, List<Ranking>> m = forca(h);
        if (m.isEmpty()) { vazio(I18n.t("Registre um treino em Força (com séries e cargas) e os recordes de cada exercício aparecem aqui.")); return; }
        if (exercicio == null || !m.containsKey(exercicio)) exercicio = m.firstKey();
        HorizontalScrollView hs = new HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout row = new LinearLayout(h);
        hs.addView(row);
        for (String ex : m.keySet()) {
            TextView ch = h.texto(ex, 12, Tema.texto2);
            ch.setTypeface(h.medio);
            ch.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
            pintar(ch, ex.equals(exercicio));
            ch.setOnClickListener(v -> { exercicio = ex; preencher(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
            p.rightMargin = 6 * d;
            row.addView(ch, p);
        }
        corpo.addView(hs, h.margem(12));
        for (Ranking k : m.get(exercicio)) corpo.addView(bloco(k), h.margem(12));
    }

    void vazio(String s) {
        TextView t = h.texto(s, 14, Tema.texto3);
        t.setPadding(4 * d, 18 * d, 4 * d, 0);
        corpo.addView(t);
    }

    // Bloco de uma métrica: a marca atual em destaque e o ranking dos 5 melhores
    View bloco(Ranking k) {
        LinearLayout c = h.cartao();
        c.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView nm = h.texto(k.nome, 13, Tema.texto3);
        c.addView(nm);
        Marca m1 = k.top.get(0);
        TextView v = h.texto(m1.texto, 26, Tema.texto);
        v.setTypeface(Tema.fSemi);
        c.addView(v);
        TextView md = h.texto("🥇", 34, Tema.texto);
        md.setGravity(Gravity.CENTER);
        md.setBackground(h.fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x22), 40));
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(80 * d, 80 * d);
        mp.topMargin = 10 * d;
        mp.bottomMargin = 6 * d;
        c.addView(md, mp);
        for (int i = 0; i < k.top.size(); i++) {
            Marca m = k.top.get(i);
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.setPadding(10 * d, 9 * d, 12 * d, 9 * d);
            if (i == 0) lin.setBackground(h.fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x14), 12));
            TextView pos = h.texto(i < 3 ? MEDALHAS[i] : String.valueOf(i + 1), i < 3 ? 18 : 13, Tema.texto3);
            pos.setGravity(Gravity.CENTER);
            lin.addView(pos, new LinearLayout.LayoutParams(30 * d, -2));
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            tx.setPadding(8 * d, 0, 0, 0);
            tx.addView(h.texto(data(m.quando) + " · " + m.origem, 12, Tema.texto3));
            TextView val = h.texto(m.texto, 14, i == 0 ? Tema.tinta(Tema.ESFORCO) : Tema.texto);
            val.setTypeface(h.medio);
            tx.addView(val);
            lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            final long id = m.quando;
            if (k.id.startsWith("c_")) {
                lin.addView(h.texto("›", 16, Tema.texto3));
                lin.setOnClickListener(x -> new Atividade(h).abrir(id));
            }
            c.addView(lin, new LinearLayout.LayoutParams(-1, -2));
        }
        return c;
    }
}
