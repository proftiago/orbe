package dev.orbe.health;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.ArrayAdapter;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.util.List;
import java.util.Locale;
import java.util.Map;

// Plano de treino com meta (várias semanas), montado pela IA a partir do
// objetivo, dos dias livres e das limitações. Os treinos entram no calendário
// da aba Fitness; o app confere o que foi feito e a IA pode reajustar o resto.
// Arquivo: files/plano_treino.json
//   {objetivo, semanas_total, dias_semana, limitacoes, criado, titulo, resumo, meta,
//    semanas:[{numero, foco, treinos:[{data, nome, tipo, duracao_min, descricao}]}]}
class Plano {
    static JSONObject ler(Context c) {
        try {
            File f = new File(c.getFilesDir(), "plano_treino.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return null;
    }

    static void salvar(Context c, JSONObject p) {
        try {
            File f = new File(c.getFilesDir(), "plano_treino.json");
            if (p == null) f.delete();
            else Files.write(f.toPath(), p.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    // Treinos do plano naquele dia
    static JSONArray doDia(Context c, LocalDate dd) {
        JSONArray r = new JSONArray();
        JSONObject p = ler(c);
        if (p == null) return r;
        JSONArray sem = p.optJSONArray("semanas");
        if (sem == null) return r;
        String k = dd.toString();
        for (int i = 0; i < sem.length(); i++) {
            JSONArray t = sem.optJSONObject(i).optJSONArray("treinos");
            if (t != null) for (int j = 0; j < t.length(); j++) if (k.equals(t.optJSONObject(j).optString("data"))) r.put(t.optJSONObject(j));
        }
        return r;
    }

    static LocalDate inicio(JSONObject p) {
        LocalDate m = null;
        JSONArray sem = p.optJSONArray("semanas");
        if (sem != null) for (int i = 0; i < sem.length(); i++) {
            JSONArray t = sem.optJSONObject(i).optJSONArray("treinos");
            if (t != null) for (int j = 0; j < t.length(); j++) {
                try {
                    LocalDate d = LocalDate.parse(t.optJSONObject(j).optString("data"));
                    if (m == null || d.isBefore(m)) m = d;
                } catch (Exception ignored) {
                }
            }
        }
        return m == null ? LocalDate.now(Dia.FUSO) : m;
    }

    // Feito = houve treino do mesmo tipo no dia (ou no dia seguinte, se trocou)
    static Boolean feito(Map<LocalDate, List<Object[]>> treinos, JSONObject t) {
        LocalDate hoje = LocalDate.now(Dia.FUSO), d;
        try { d = LocalDate.parse(t.optString("data")); } catch (Exception e) { return null; }
        boolean forca = "forca".equals(t.optString("tipo"));
        for (int k = 0; k <= 1; k++) {
            List<Object[]> l = treinos.get(d.plusDays(k));
            if (l != null) for (Object[] x : l) if ((Boolean) x[3] == forca) return true;
        }
        if (!d.isBefore(hoje)) return null;              // ainda vai acontecer
        if (d.equals(hoje.minusDays(1))) return null;    // ainda dá para fazer hoje
        return false;
    }

    // {feitos, perdidos, futuros}
    static int[] adesao(Context c, JSONObject p) {
        int[] r = new int[3];
        Map<LocalDate, List<Object[]>> tr = Fitness.treinosPorDia(c);
        JSONArray sem = p.optJSONArray("semanas");
        if (sem != null) for (int i = 0; i < sem.length(); i++) {
            JSONArray t = sem.optJSONObject(i).optJSONArray("treinos");
            if (t != null) for (int j = 0; j < t.length(); j++) {
                Boolean f = feito(tr, t.optJSONObject(j));
                r[f == null ? 2 : f ? 0 : 1]++;
            }
        }
        return r;
    }

    static int semanaAtual(JSONObject p) {
        long dias = java.time.temporal.ChronoUnit.DAYS.between(inicio(p), LocalDate.now(Dia.FUSO));
        return (int) Math.max(1, Math.min(p.optInt("semanas_total", 1), dias / 7 + 1));
    }

    // Para a IA (chat, resumos): o plano em poucas linhas
    static JSONObject paraIA(Context c) {
        JSONObject p = ler(c);
        if (p == null) return null;
        try {
            int[] a = adesao(c, p);
            JSONObject r = new JSONObject().put("objetivo", p.optString("objetivo")).put("titulo", p.optString("titulo"))
                .put("semana_atual", semanaAtual(p)).put("semanas_total", p.optInt("semanas_total"))
                .put("treinos_feitos", a[0]).put("treinos_perdidos", a[1]).put("treinos_por_vir", a[2]);
            JSONArray prox = new JSONArray();
            LocalDate hoje = LocalDate.now(Dia.FUSO);
            for (int i = 0; i < 7; i++) {
                JSONArray t = doDia(c, hoje.plusDays(i));
                for (int j = 0; j < t.length(); j++) prox.put(new JSONObject().put("data", hoje.plusDays(i).toString())
                    .put("nome", t.optJSONObject(j).optString("nome")).put("duracao_min", t.optJSONObject(j).optInt("duracao_min")));
            }
            r.put("proximos_7_dias", prox);
            return r;
        } catch (Exception e) {
            return null;
        }
    }

    // ================= telas =================

    final Health h;
    final int d;
    ScrollView rol;

    Plano(Health h) { this.h = h; d = h.d; }

    // Cartão da aba Fitness
    static View cartao(Health h, Runnable refazer) {
        int d = h.d;
        LinearLayout k = h.cartao();
        JSONObject p = ler(h);
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(p == null ? "Plano de treino" : p.optString("titulo", "Plano de treino"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        if (p != null) topo.addView(h.texto("›", 20, Tema.texto3));
        k.addView(topo);
        if (p == null) {
            k.addView(h.texto(I18n.t("Diga sua meta (correr 5 km, ganhar força, voltar a treinar…) e a IA monta as semanas no seu calendário."), 13, Tema.texto3));
            TextView b = h.texto(I18n.t("Criar plano"), 13, Tema.textoBotao);
            b.setTypeface(h.medio);
            b.setPadding(16 * d, 9 * d, 16 * d, 9 * d);
            b.setBackground(h.fundoCor(Tema.botao, 16));
            LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-2, -2);
            bp.topMargin = 12 * d;
            k.addView(b, bp);
            b.setOnClickListener(v -> new Plano(h).criar(refazer));
            return k;
        }
        int sem = semanaAtual(p), tot = p.optInt("semanas_total", 1);
        int[] a = adesao(h, p);
        k.addView(h.texto("Semana " + sem + " de " + tot + " · " + p.optString("objetivo"), 13, Tema.texto3));
        // barra de progresso: feitos (verde), perdidos (cinza-vermelho), por vir (trilho)
        LinearLayout barra = new LinearLayout(h);
        int total = Math.max(1, a[0] + a[1] + a[2]);
        int[] cores = {Tema.RECUPERACAO, Tema.comAlfa(Tema.VERMELHO, 0x66), Tema.trilho};
        for (int i = 0; i < 3; i++) {
            if (a[i] == 0) continue;
            View s = new View(h);
            s.setBackgroundColor(cores[i]);
            barra.addView(s, new LinearLayout.LayoutParams(0, -1, a[i]));
        }
        barra.setClipToOutline(true);
        barra.setBackground(h.fundoCor(Tema.trilho, 4));
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 8 * d);
        bp.topMargin = 12 * d;
        k.addView(barra, bp);
        k.addView(h.texto(a[0] + I18n.t(" feitos · ") + a[1] + I18n.t(" perdidos · ") + a[2] + I18n.t(" por vir"), 12, Tema.texto3), h.margem(6));
        // próximo treino
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        for (int i = 0; i < 14; i++) {
            JSONArray t2 = doDia(h, hoje.plusDays(i));
            if (t2.length() == 0) continue;
            JSONObject x = t2.optJSONObject(0);
            String quando = i == 0 ? I18n.t("Hoje") : i == 1 ? I18n.t("Amanhã") : hoje.plusDays(i).getDayOfMonth() + "/" + hoje.plusDays(i).getMonthValue();
            TextView pr = h.texto("Próximo: " + quando + " · " + x.optString("nome") + " · " + x.optInt("duracao_min") + " min", 13, Tema.texto2);
            pr.setPadding(0, 8 * d, 0, 0);
            k.addView(pr);
            break;
        }
        k.setOnClickListener(v -> { if (h.telaAberta == null) new Plano(h).abrir(refazer); });
        return k;
    }

    void criar(Runnable refazer) {
        LinearLayout f = new LinearLayout(h);
        f.setOrientation(LinearLayout.VERTICAL);
        f.setPadding(22 * d, 8 * d, 22 * d, 0);
        EditText obj = campo(I18n.t("Meta. Ex.: correr 5 km em 35 min"), false);
        f.addView(obj);
        f.addView(h.texto(I18n.t("Duração"), 12, Tema.texto3), h.margem(12));
        Spinner sem = seletor(new String[]{I18n.t("4 semanas"), I18n.t("6 semanas"), I18n.t("8 semanas"), I18n.t("12 semanas")}, 1);
        f.addView(sem);
        f.addView(h.texto(I18n.t("Treinos por semana"), 12, Tema.texto3), h.margem(10));
        Spinner dias = seletor(new String[]{"2", "3", "4", "5", "6"}, 1);
        f.addView(dias);
        EditText lim = campo(I18n.t("Limitações ou lesões (opcional)"), false);
        f.addView(lim, h.margem(10));
        EditText pref = campo(I18n.t("Preferências: dias, horários, local, equipamento (opcional)"), false);
        f.addView(pref, h.margem(4));
        ScrollView sv = new ScrollView(h);
        sv.addView(f);
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Novo plano de treino")).setView(sv)
            .setPositiveButton(I18n.t("Montar"), (x, y) -> {
                String o = obj.getText().toString().trim();
                if (o.isEmpty()) { Toast.makeText(h, I18n.t("Escreva a meta."), Toast.LENGTH_SHORT).show(); return; }
                int[] ns = {4, 6, 8, 12};
                JSONObject pedido = new JSONObject();
                try {
                    pedido.put("objetivo", o).put("semanas_total", ns[sem.getSelectedItemPosition()])
                        .put("dias_semana", dias.getSelectedItemPosition() + 2)
                        .put("limitacoes", lim.getText().toString().trim()).put("preferencias", pref.getText().toString().trim());
                } catch (Exception ignored) {
                }
                gerar(pedido, null, refazer);
            }).setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    EditText campo(String dica, boolean uma) {
        EditText e = new EditText(h);
        e.setHint(dica);
        e.setTextSize(15);
        e.setTypeface(Tema.fNormal);
        e.setSingleLine(uma);
        return e;
    }

    Spinner seletor(String[] op, int sel) {
        Spinner s = new Spinner(h);
        ArrayAdapter<String> a = new ArrayAdapter<>(h, android.R.layout.simple_spinner_dropdown_item, op);
        s.setAdapter(a);
        s.setSelection(sel);
        return s;
    }

    // Pede o plano à IA (novo ou reajuste) e salva
    void gerar(JSONObject pedido, JSONObject atual, Runnable refazer) {
        if (h.ia == null || h.ia.chave() == null) {
            Toast.makeText(h, I18n.t("A IA está desligada ou sem chave (veja em Ajustes)."), Toast.LENGTH_LONG).show();
            return;
        }
        if (h.dia == null) { Toast.makeText(h, I18n.t("Espere os dados carregarem."), Toast.LENGTH_SHORT).show(); return; }
        Toast.makeText(h, I18n.t("Montando o plano… (leva uns 30 s)"), Toast.LENGTH_LONG).show();
        JSONObject r = h.dia.resumo();
        Diario.complementar(h, r);
        try { r.put("historico_30_dias", h.historicoCompacto()); } catch (Exception ignored) { }
        h.rede.execute(() -> {
            String erro = null;
            try {
                JSONObject p = h.ia.planoTreino(pedido, atual, r);
                p.put("objetivo", pedido.optString("objetivo")).put("semanas_total", p.optJSONArray("semanas") == null ? pedido.optInt("semanas_total") : p.getJSONArray("semanas").length())
                    .put("dias_semana", pedido.optInt("dias_semana")).put("limitacoes", pedido.optString("limitacoes"))
                    .put("preferencias", pedido.optString("preferencias")).put("criado", LocalDate.now(Dia.FUSO).toString());
                salvar(h, p);
            } catch (Exception e) {
                erro = e.getMessage();
            }
            String fe = erro;
            h.principal.post(() -> {
                if (fe != null) Toast.makeText(h, I18n.t("Não consegui montar o plano (") + fe + ").", Toast.LENGTH_LONG).show();
                else Toast.makeText(h, I18n.t("Plano pronto! Os treinos já estão no calendário."), Toast.LENGTH_LONG).show();
                if (refazer != null) refazer.run();
                if (rol != null && rol.isAttachedToWindow()) { fechar(); new Plano(h).abrir(refazer); }
            });
        });
    }

    void abrir(Runnable refazer) {
        JSONObject p = ler(h);
        if (p == null) return;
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
        TextView t = h.texto(I18n.t("Plano de treino"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);

        LinearLayout k = h.cartao();
        TextView ti = h.texto(p.optString("titulo"), 22, Tema.texto);
        ti.setTypeface(Tema.fSemi);
        k.addView(ti);
        k.addView(h.texto("Meta: " + p.optString("meta", p.optString("objetivo")), 13, Tema.texto2), h.margem(4));
        TextView rs = h.texto(p.optString("resumo"), 14, Tema.texto);
        rs.setLineSpacing(0, 1.15f);
        k.addView(rs, h.margem(10));
        int[] a = adesao(h, p);
        k.addView(h.texto("Semana " + semanaAtual(p) + " de " + p.optInt("semanas_total") + " · " + a[0] + " feitos · " + a[1] + " perdidos · " + a[2] + " por vir", 12, Tema.texto3), h.margem(10));
        LinearLayout bts = new LinearLayout(h);
        TextView aj = botao(I18n.t("Ajustar com a IA"), true);
        aj.setOnClickListener(v -> ajustar(p, refazer));
        bts.addView(aj);
        TextView enc = botao(I18n.t("Encerrar"), false);
        LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(-2, -2);
        ep.leftMargin = 8 * d;
        bts.addView(enc, ep);
        enc.setOnClickListener(v -> new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Encerrar o plano?"))
            .setMessage(I18n.t("Os treinos do plano saem do calendário. Os treinos que você já fez continuam salvos."))
            .setPositiveButton(I18n.t("Encerrar"), (x, y) -> { salvar(h, null); fechar(); if (refazer != null) refazer.run(); })
            .setNegativeButton(I18n.t("Cancelar"), null).show());
        k.addView(bts, h.margem(14));
        c.addView(k, h.margem(16));

        Map<LocalDate, List<Object[]>> tr = Fitness.treinosPorDia(h);
        JSONArray sem = p.optJSONArray("semanas");
        int atual = semanaAtual(p);
        String[] dn = {I18n.t("seg"), I18n.t("ter"), I18n.t("qua"), I18n.t("qui"), I18n.t("sex"), I18n.t("sáb"), I18n.t("dom")};
        if (sem != null) for (int i = 0; i < sem.length(); i++) {
            JSONObject s = sem.optJSONObject(i);
            LinearLayout w = h.cartao();
            TextView wt = h.texto("Semana " + s.optInt("numero", i + 1) + (s.optInt("numero", i + 1) == atual ? " · agora" : ""), 15, Tema.texto);
            wt.setTypeface(Tema.fSemi);
            w.addView(wt);
            w.addView(h.texto(s.optString("foco"), 12, Tema.texto3));
            JSONArray ts = s.optJSONArray("treinos");
            if (ts != null) for (int j = 0; j < ts.length(); j++) {
                JSONObject x = ts.optJSONObject(j);
                Boolean f = feito(tr, x);
                LocalDate dd;
                try { dd = LocalDate.parse(x.optString("data")); } catch (Exception e) { continue; }
                LinearLayout lin = new LinearLayout(h);
                lin.setGravity(Gravity.CENTER_VERTICAL);
                lin.setPadding(0, 10 * d, 0, 0);
                TextView dia = h.texto(dn[dd.getDayOfWeek().getValue() - 1] + "\n" + dd.getDayOfMonth() + "/" + dd.getMonthValue(), 11, Tema.texto3);
                dia.setGravity(Gravity.CENTER);
                lin.addView(dia, new LinearLayout.LayoutParams(40 * d, -2));
                LinearLayout tx = new LinearLayout(h);
                tx.setOrientation(LinearLayout.VERTICAL);
                tx.setPadding(10 * d, 0, 0, 0);
                TextView n = h.texto(x.optString("nome"), 14, Tema.texto);
                n.setTypeface(h.medio);
                tx.addView(n);
                tx.addView(h.texto(("forca".equals(x.optString("tipo")) ? "Força" : "Cardio") + " · " + x.optInt("duracao_min") + " min", 12, Tema.texto3));
                lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                TextView st = h.texto(f == null ? "" : f ? "✓" : "—", 16, f == null ? Tema.texto3 : f ? Tema.RECUPERACAO : Tema.texto3);
                st.setTypeface(Tema.fSemi);
                lin.addView(st);
                lin.setOnClickListener(v -> mostrarTreino(h, x));
                w.addView(lin);
            }
            c.addView(w, h.margem(12));
        }
        TextView dica = h.texto(I18n.t("Toque num treino para ver os detalhes. No Coach você pode perguntar \"estou em dia com o plano?\"."), 12, Tema.texto3);
        dica.setPadding(4 * d, 12 * d, 4 * d, 0);
        c.addView(dica);

        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    TextView botao(String s, boolean cheio) {
        TextView b = h.texto(s, 13, cheio ? Tema.textoBotao : Tema.texto);
        b.setTypeface(h.medio);
        b.setPadding(16 * d, 9 * d, 16 * d, 9 * d);
        b.setBackground(h.fundoCor(cheio ? Tema.botao : Tema.trilho, 16));
        return b;
    }

    void fechar() {
        h.telaAberta = null;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
    }

    // Detalhe de um treino do plano: descrição e botão para começar
    static void mostrarTreino(Health h, JSONObject x) {
        boolean forca = "forca".equals(x.optString("tipo"));
        new android.app.AlertDialog.Builder(h).setTitle(x.optString("nome"))
            .setMessage(x.optInt("duracao_min") + " min · " + (forca ? "força" : "cardio") + "\n\n" + x.optString("descricao"))
            .setPositiveButton(I18n.t("Começar"), (a, b) -> { if (h.telaAberta == null) { if (forca) new Musculacao(h).abrir(); else new Cardio(h).abrir(); } })
            .setNegativeButton(I18n.t("Fechar"), null).show();
    }

    // Reajuste: a pessoa conta o que mudou; a IA refaz do dia seguinte em diante, mantendo a meta
    void ajustar(JSONObject p, Runnable refazer) {
        EditText e = campo(I18n.t("O que mudou? Ex.: perdi a semana por gripe; agora só posso de manhã"), false);
        FrameLayout f = new FrameLayout(h);
        f.setPadding(22 * d, 8 * d, 22 * d, 0);
        f.addView(e);
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Ajustar o plano")).setView(f)
            .setMessage(I18n.t("A IA refaz as semanas que faltam olhando o que você fez e o que perdeu."))
            .setPositiveButton(I18n.t("Ajustar"), (x, y) -> ajustarCom(e.getText().toString().trim(), refazer))
            .setNegativeButton(I18n.t("Cancelar"), null).show();

    }

    void ajustarCom(String oQueMudou, Runnable refazer) {
        JSONObject p = ler(h);
        if (p == null) { Toast.makeText(h, I18n.t("Não há plano para ajustar."), Toast.LENGTH_SHORT).show(); return; }
        JSONObject pedido = new JSONObject();
        JSONObject atual = new JSONObject();
        try {
            int rest = Math.max(1, p.optInt("semanas_total") - semanaAtual(p) + 1);
            pedido.put("objetivo", p.optString("objetivo")).put("semanas_total", rest).put("dias_semana", p.optInt("dias_semana", 3))
                .put("limitacoes", p.optString("limitacoes")).put("preferencias", p.optString("preferencias"))
                .put("o_que_mudou", oQueMudou);
            int[] a = adesao(h, p);
            atual.put("titulo", p.optString("titulo")).put("treinos_feitos", a[0]).put("treinos_perdidos", a[1])
                .put("semana_atual", semanaAtual(p)).put("semanas_total_original", p.optInt("semanas_total"));
        } catch (Exception ignored) {
        }
        gerar(pedido, atual, refazer);
    }
}
