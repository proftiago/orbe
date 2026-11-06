package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.TreeMap;

// O dia em três momentos: o panorama da manhã, o plano da semana e o resumo da noite.
class MeuDia {
    final Health h;
    final int d;

    MeuDia(Health h) { this.h = h; d = h.d; }

    // ---- panorama ----

    void panorama() {
        Dia dia = h.dia;
        Tela t = new Tela(h, I18n.t("Panorama do dia"));
        LinearLayout c = t.c;
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        k.addView(Tela.indicador(h, "Recuperação", dia.recuperacao < 0 ? "—" : dia.recuperacao + "%", 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Sono", dia.sono < 0 ? "—" : dia.sono + "%", 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Meta de esforço", Dia.e21(dia.alvoMin) + " – " + Dia.e21(dia.alvoMax), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Deite às", dia.horaDeitar == null ? "—" : Planejador.deitar(dia), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Aulas e compromissos", String.valueOf(dia.eventos), 0, true));
        Object[] cl = Clima.atual(h);
        if (cl != null) {
            k.addView(h.separador());
            k.addView(Tela.indicador(h, "Clima", Math.round((Float) cl[0]) + "°C", 0, true));
        }
        c.addView(k, h.margem(14));
        String texto = h.resumoIA == null ? I18n.t("O resumo da IA aparece aqui quando estiver pronto.") : Tela.semEmoji(Health.limparMarkdown(h.resumoIA).trim());
        c.addView(Tela.explicacao(h, texto, "Perguntar ao Coach", () -> new Chat(h, null).abrir(I18n.t("Com base nos meus dados de hoje, qual é a melhor forma de usar o meu dia?"))), h.margem(12));
        TextView jr = h.botao(I18n.t("Responder o diário"));
        jr.setOnClickListener(v -> { t.fechar(); h.diario.modo = 0; h.diario.dia = LocalDate.now(Dia.FUSO); h.irPara(3); });
        c.addView(jr, h.margem(14));
    }

    // ---- resumo da noite ----

    static JSONObject reflexoes(Context c) {
        try {
            File f = new File(c.getFilesDir(), "reflexoes.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    void reflexao() {
        Dia dia = h.dia;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        Tela t = new Tela(h, I18n.t("Resumo do dia"));
        LinearLayout c = t.c;
        JSONArray marc = Diario.ler(h, "diario.json").get(hoje);
        List<String[]> perg = Diario.perguntas(h);
        int resp = 0;
        for (String[] x : perg) if (Diario.resposta(marc, x[0]) != 0) resp++;
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        k.addView(Tela.indicador(h, "Esforço", Dia.e21(dia.esforco) + " / " + Dia.e21(dia.alvoMin) + "–" + Dia.e21(dia.alvoMax), 0, true));
        k.addView(h.separador());
        double est = dia.estresse < 0 ? Double.NaN : dia.estresse * 3 / 100.0;
        k.addView(Tela.indicador(h, "Estresse médio", Double.isNaN(est) ? "—" : Tela.dec(est) + " · " + Monitor.nivel(est), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Passos", String.valueOf(dia.passos), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Diário", resp + I18n.t(" de ") + perg.size(), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Deite às", dia.horaDeitar == null ? "—" : Planejador.deitar(dia), 0, true));
        c.addView(k, h.margem(14));

        LinearLayout n = h.cartao();
        TextView tt = h.texto(I18n.t("Como foi o seu dia?"), 16, Tema.texto);
        tt.setTypeface(Tema.fSemi);
        n.addView(tt);
        EditText campo = new EditText(h);
        campo.setHint(I18n.t("Uma frase sobre hoje (opcional)"));
        campo.setTextColor(Tema.texto);
        campo.setHintTextColor(Tema.texto3);
        campo.setText(reflexoes(h).optString(hoje.toString(), ""));
        n.addView(campo, h.margem(8));
        TextView salvar = h.botao(I18n.t("Salvar"));
        salvar.setOnClickListener(v -> {
            try {
                JSONObject o = reflexoes(h);
                String tx = campo.getText().toString().trim();
                if (tx.isEmpty()) o.remove(hoje.toString()); else o.put(hoje.toString(), tx);
                Files.write(new File(h.getFilesDir(), "reflexoes.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
            } catch (Exception ignored) {
            }
            t.fechar();
        });
        n.addView(salvar, h.margem(10));
        c.addView(n, h.margem(12));
    }

    // ---- plano da semana: metas {id, dias, evitar} ----

    static JSONArray metas(Context c) {
        try {
            File f = new File(c.getFilesDir(), "metas_semana.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    static void salvarMetas(Context c, JSONArray a) {
        try { Files.write(new File(c.getFilesDir(), "metas_semana.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    // Dias desta semana (de segunda até hoje) em que a meta foi cumprida
    static int feitos(Context c, TreeMap<LocalDate, JSONArray> diario, JSONObject meta) {
        LocalDate hoje = LocalDate.now(Dia.FUSO), dd = hoje.with(DayOfWeek.MONDAY);
        int alvo = meta.optBoolean("evitar") ? -1 : 1, n = 0;
        for (; !dd.isAfter(hoje); dd = dd.plusDays(1)) if (Diario.resposta(diario.get(dd), meta.optString("id")) == alvo) n++;
        return n;
    }

    String resumoPlano() {
        JSONArray m = metas(h);
        if (m.length() == 0) return I18n.t("Escolha metas para esta semana");
        TreeMap<LocalDate, JSONArray> diario = Diario.ler(h, "diario.json");
        int ok = 0;
        for (int i = 0; i < m.length(); i++) if (feitos(h, diario, m.optJSONObject(i)) >= m.optJSONObject(i).optInt("dias")) ok++;
        return ok + I18n.t(" de ") + m.length() + I18n.t(" metas cumpridas");
    }

    void plano() {
        Tela t = new Tela(h, I18n.t("Plano da semana"));
        t.aoFechar = h::mostrarHoje;
        TextView sub = h.texto(I18n.t("Escolha poucos hábitos e quantos dias na semana. O progresso vem das respostas do diário."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(2 * d, 12 * d, 2 * d, 0);
        t.c.addView(sub);
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(lista);
        preencherPlano(lista);
    }

    void preencherPlano(LinearLayout c) {
        c.removeAllViews();
        JSONArray m = metas(h);
        TreeMap<LocalDate, JSONArray> diario = Diario.ler(h, "diario.json");
        List<String[]> todos = Diario.todos(h);
        for (int i = 0; i < m.length(); i++) {
            final int idx = i;
            JSONObject o = m.optJSONObject(i);
            String nome = o.optString("id");
            for (String[] x : todos) if (x[0].equals(o.optString("id"))) nome = x[2];
            int fe = feitos(h, diario, o), alvo = o.optInt("dias");
            LinearLayout k = h.cartao();
            LinearLayout cab = new LinearLayout(h);
            cab.setGravity(Gravity.CENTER_VERTICAL);
            cab.addView(h.texto((o.optBoolean("evitar") ? I18n.t("Evitar: ") : "") + nome, 15, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(fe + " / " + alvo + I18n.t(" dias"), 14, fe >= alvo ? Tela.BOM : Tema.texto2);
            v.setTypeface(Tema.fSemi);
            cab.addView(v);
            k.addView(cab);
            FrameLayout tr = new FrameLayout(h);
            tr.setBackground(h.fundoCor(Tema.trilho, 3));
            View b = new View(h);
            b.setBackground(h.fundoCor(Tela.BOM, 3));
            tr.addView(b, new FrameLayout.LayoutParams(0, -1));
            double fr = Math.min(1, fe / (double) Math.max(1, alvo));
            tr.post(() -> { b.getLayoutParams().width = (int) (tr.getWidth() * fr); b.requestLayout(); });
            LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 6 * d);
            tp.topMargin = 10 * d;
            k.addView(tr, tp);
            k.setOnLongClickListener(x -> {
                new AlertDialog.Builder(h).setTitle(I18n.t("Remover esta meta?"))
                    .setPositiveButton(I18n.t("Remover"), (dl, w) -> { m.remove(idx); salvarMetas(h, m); preencherPlano(c); })
                    .setNegativeButton(I18n.t("Cancelar"), null).show();
                return true;
            });
            c.addView(k, h.margem(10));
        }
        TextView nova = h.botao(I18n.t("Adicionar meta"));
        nova.setOnClickListener(v -> escolherHabito(c));
        c.addView(nova, h.margem(14));
        if (m.length() > 0) {
            TextView dica = h.texto(I18n.t("Toque e segure uma meta para remover."), 12, Tema.texto3);
            dica.setPadding(4 * d, 10 * d, 0, 0);
            c.addView(dica);
        }
    }

    void escolherHabito(LinearLayout c) {
        List<String[]> l = Diario.perguntas(h);
        if (l.isEmpty()) return;
        String[] nomes = new String[l.size()];
        for (int i = 0; i < nomes.length; i++) nomes[i] = l.get(i)[2];
        new AlertDialog.Builder(h).setTitle(I18n.t("Qual hábito?")).setItems(nomes, (dl, i) -> {
            String[] tipos = {I18n.t("Fazer"), I18n.t("Evitar")};
            new AlertDialog.Builder(h).setTitle(nomes[i]).setItems(tipos, (d2, tipo) -> {
                String[] dias = {"1", "2", "3", "4", "5", "6", "7"};
                new AlertDialog.Builder(h).setTitle(I18n.t("Quantos dias na semana?")).setItems(dias, (d3, n) -> {
                    try {
                        JSONArray m = metas(h);
                        m.put(new JSONObject().put("id", l.get(i)[0]).put("dias", n + 1).put("evitar", tipo == 1));
                        salvarMetas(h, m);
                        preencherPlano(c);
                    } catch (Exception ignored) {
                    }
                }).show();
            }).show();
        }).show();
    }
}
