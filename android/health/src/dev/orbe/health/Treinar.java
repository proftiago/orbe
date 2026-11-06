package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Locale;

// Acompanhar um treino: meta recomendada, cronômetro com pausa e progresso até a meta.
// Sem batimento ao vivo: o relógio só entrega os dados ao Health Connect depois de sincronizar,
// então zonas e esforço reais aparecem no detalhe do treino, quando chegarem.
// O estado fica salvo pelo relógio do sistema, para não se perder se o app fechar no meio.
class Treinar {
    static final String[] TIPOS = {"Caminhada", "Corrida", "Bicicleta", "Musculação", "Outro"};
    final Health h;
    final int d;

    Treinar(Health h) { this.h = h; d = h.d; }

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("treinar", Context.MODE_PRIVATE); }
    static boolean emAndamento(Context c) { return prefs(c).getLong("inicio", 0) > 0; }

    // Minutos para sair do esforço de agora e chegar à meta mínima do dia, em cada zona: {zona 2, zona 3}; 0 = já chegou
    static int[] paraAMeta(Dia dia) {
        double alvoCarga = -220 * Math.log(1 - Math.min(99, dia.alvoMin) / 100.0), falta = alvoCarga - dia.carga;
        if (falta <= 0) return new int[]{0, 0};
        return new int[]{(int) Math.ceil(falta / 2), (int) Math.ceil(falta / 3)};
    }

    static String textoMeta(Dia dia) {
        int[] m = paraAMeta(dia);
        if (m[0] == 0) return I18n.t("Você já chegou à meta de hoje. Treinar mais é opcional.");
        return I18n.t("Para chegar à meta: cerca de ") + Health.horas(m[0]) + I18n.t(" em zona 2 ou ") + Health.horas(m[1]) + I18n.t(" em zona 3.");
    }

    // ---- começar ----

    void abrir() {
        if (emAndamento(h)) { telaAoVivo(); return; }
        Dia dia = h.dia;
        int[] m = dia == null ? new int[]{30, 20} : paraAMeta(dia);
        String[] nomes = new String[TIPOS.length];
        for (int i = 0; i < nomes.length; i++) nomes[i] = I18n.t(TIPOS[i]);
        new AlertDialog.Builder(h).setTitle(I18n.t("Qual treino?")).setItems(nomes, (dl, i) -> {
            int[] opcoes = {15, 20, 30, 45, 60, 90};
            int sugerido = m[0] == 0 ? 30 : Math.min(120, Math.max(10, m[0]));
            String[] rot = new String[opcoes.length + 2];
            rot[0] = I18n.t("Recomendado: ") + Health.horas(sugerido);
            for (int k = 0; k < opcoes.length; k++) rot[k + 1] = Health.horas(opcoes[k]);
            rot[rot.length - 1] = I18n.t("Sem meta");
            new AlertDialog.Builder(h).setTitle(I18n.t("Meta de tempo")).setItems(rot, (d2, k) -> {
                int alvo = k == 0 ? sugerido : k <= opcoes.length ? opcoes[k - 1] : 0;
                prefs(h).edit().clear().putLong("inicio", System.currentTimeMillis()).putString("nome", nomes[i]).putInt("alvo", alvo).apply();
                telaAoVivo();
            }).show();
        }).show();
    }

    // Tempo em movimento, descontadas as pausas
    static long movimentoMs(SharedPreferences p) {
        long agora = System.currentTimeMillis(), pausa = p.getLong("pausa_ini", 0);
        return (pausa > 0 ? pausa : agora) - p.getLong("inicio", 0) - p.getLong("pausado", 0);
    }

    static String relogio(long ms) {
        long s = Math.max(0, ms) / 1000;
        return s >= 3600 ? String.format(Locale.ROOT, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String.format(Locale.ROOT, "%02d:%02d", s / 60, s % 60);
    }

    // ---- ao vivo ----

    void telaAoVivo() {
        SharedPreferences p = prefs(h);
        FrameLayout f = new FrameLayout(h);
        f.setBackground(Fundo.drawable(h));
        f.setClickable(true);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setGravity(Gravity.CENTER_HORIZONTAL);
        c.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 18 * d);
        f.addView(c, new FrameLayout.LayoutParams(-1, -1));
        Runnable[] sair = new Runnable[1];
        c.addView(Tela.topo(h, p.getString("nome", I18n.t("Treino")), () -> sair[0].run()), new LinearLayout.LayoutParams(-1, -2));

        TextView rot = Tela.nomeForte(h, "Em movimento");
        rot.setPadding(0, 44 * d, 0, 0);
        rot.setGravity(Gravity.CENTER);
        c.addView(rot, new LinearLayout.LayoutParams(-1, -2));
        TextView tempo = h.texto("00:00", 76, Tema.texto);
        tempo.setTypeface(Tema.fNumero);
        tempo.setGravity(Gravity.CENTER);
        c.addView(tempo, new LinearLayout.LayoutParams(-1, -2));
        TextView total = h.texto("", 13, Tema.texto3);
        total.setGravity(Gravity.CENTER);
        c.addView(total, new LinearLayout.LayoutParams(-1, -2));

        int alvoMin = p.getInt("alvo", 0);
        FrameLayout tr = new FrameLayout(h);
        View barra = new View(h);
        TextView textoMeta = h.texto("", 13, Tema.texto2);
        textoMeta.setGravity(Gravity.CENTER);
        if (alvoMin > 0) {
            tr.setBackground(h.fundoCor(Tema.trilho, 4));
            barra.setBackground(h.fundoCor(Tema.ESFORCO, 4));
            tr.addView(barra, new FrameLayout.LayoutParams(0, -1));
            LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 8 * d);
            tp.topMargin = 30 * d;
            tp.leftMargin = 12 * d;
            tp.rightMargin = 12 * d;
            c.addView(tr, tp);
            textoMeta.setPadding(0, 10 * d, 0, 0);
            c.addView(textoMeta, new LinearLayout.LayoutParams(-1, -2));
        }
        TextView aviso = h.texto(I18n.t("O batimento e o esforço reais aparecem no detalhe do treino, depois que o relógio sincronizar."), 12, Tema.texto3);
        aviso.setGravity(Gravity.CENTER);
        aviso.setLineSpacing(0, 1.2f);
        aviso.setPadding(14 * d, 28 * d, 14 * d, 0);
        c.addView(aviso, new LinearLayout.LayoutParams(-1, -2));

        View mola = new View(h);
        c.addView(mola, new LinearLayout.LayoutParams(1, 0, 1));
        LinearLayout bs = new LinearLayout(h);
        TextView pausar = h.botao(""), encerrar = h.texto(I18n.t("Encerrar"), 15, Tema.texto);
        encerrar.setTypeface(Tema.fMedio);
        encerrar.setGravity(Gravity.CENTER);
        encerrar.setPadding(0, 13 * d, 0, 13 * d);
        encerrar.setBackground(h.fundoCor(Tema.trilho, 18));
        bs.addView(encerrar, new LinearLayout.LayoutParams(0, -2, 1));
        LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(0, -2, 1);
        pp.leftMargin = 10 * d;
        bs.addView(pausar, pp);
        c.addView(bs, new LinearLayout.LayoutParams(-1, -2));

        h.raiz.addView(f, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        Runnable anterior = h.telaAberta;
        boolean[] aberta = {true};
        sair[0] = () -> {       // sair não encerra: o treino continua contando
            aberta[0] = false;
            h.telaAberta = anterior;
            h.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            h.raiz.removeView(f);
            h.mostrarHoje();
        };
        h.telaAberta = sair[0];
        h.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);

        Runnable pintarPausa = () -> pausar.setText(I18n.t(p.getLong("pausa_ini", 0) > 0 ? "Retomar" : "Pausar"));
        pintarPausa.run();
        pausar.setOnClickListener(v -> {
            long ini = p.getLong("pausa_ini", 0), agora = System.currentTimeMillis();
            if (ini > 0) p.edit().putLong("pausado", p.getLong("pausado", 0) + agora - ini).putLong("pausa_ini", 0).apply();
            else p.edit().putLong("pausa_ini", agora).apply();
            pintarPausa.run();
        });
        encerrar.setOnClickListener(v -> new AlertDialog.Builder(h).setTitle(I18n.t("Encerrar o treino?"))
            .setPositiveButton(I18n.t("Encerrar"), (dl, w) -> { salvar(p); sair[0].run(); })
            .setNegativeButton(I18n.t("Cancelar"), null).show());

        Runnable[] tique = new Runnable[1];
        tique[0] = () -> {
            if (!aberta[0]) return;
            if (!emAndamento(h)) return;
            long mov = movimentoMs(p);
            tempo.setText(relogio(mov));
            tempo.setAlpha(p.getLong("pausa_ini", 0) > 0 ? 0.45f : 1f);
            total.setText(I18n.t("Tempo total: ") + relogio(System.currentTimeMillis() - p.getLong("inicio", 0)));
            if (alvoMin > 0) {
                double fr = mov / (alvoMin * 60000.0);
                barra.getLayoutParams().width = (int) (tr.getWidth() * Math.min(1, fr));
                barra.requestLayout();
                long resta = alvoMin * 60000L - mov;
                textoMeta.setText(resta > 0 ? I18n.t("Faltam ") + relogio(resta) + I18n.t(" para a meta de ") + Health.horas(alvoMin) : I18n.t("Meta de ") + Health.horas(alvoMin) + I18n.t(" cumprida"));
                if (resta <= 0 && !p.getBoolean("avisou", false)) {
                    p.edit().putBoolean("avisou", true).apply();
                    barra.setBackground(h.fundoCor(Tela.BOM, 4));
                    try {
                        Vibrator vb = h.getSystemService(Vibrator.class);
                        if (vb != null) vb.vibrate(VibrationEffect.createOneShot(400, VibrationEffect.DEFAULT_AMPLITUDE));
                    } catch (Exception ignored) {
                    }
                }
            }
            h.principal.postDelayed(tique[0], 500);
        };
        tique[0].run();
    }

    // ---- guardar ----

    static JSONArray sessoes(Context c) {
        try {
            File f = new File(c.getFilesDir(), "treinos_acompanhados.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    void salvar(SharedPreferences p) {
        long fim = System.currentTimeMillis(), pausa = p.getLong("pausa_ini", 0);
        if (movimentoMs(p) < 60_000) { p.edit().clear().apply(); return; }      // menos de 1 minuto não conta como treino
        try {
            JSONArray a = sessoes(h);
            a.put(new JSONObject().put("ini", p.getLong("inicio", 0)).put("fim", pausa > 0 ? pausa : fim).put("mov_min", Math.round(movimentoMs(p) / 60000.0))
                .put("nome", p.getString("nome", "")).put("alvo", p.getInt("alvo", 0)));
            Files.write(new File(h.getFilesDir(), "treinos_acompanhados.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        p.edit().clear().apply();
    }

    // Sessão acompanhada que coincide com um treino vindo do relógio
    static JSONObject coincide(Context c, long ini, long minutos) {
        JSONArray a = sessoes(c);
        long fim = ini + Math.max(1, minutos) * 60000;
        for (int i = a.length() - 1; i >= 0; i--) {
            JSONObject o = a.optJSONObject(i);
            if (o != null && o.optLong("ini") < fim && o.optLong("fim") > ini) return o;
        }
        return null;
    }
}
