package dev.orbe.health;

import android.content.Context;
import android.content.Intent;
import android.provider.AlarmClock;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONObject;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.TreeMap;

// Planejador de sono: escolha quando acordar e quanto da necessidade quer cobrir; o app diz
// quando deitar. Não supõe sono à noite: vale para qualquer rotina, inclusive dormir à tarde.
class Planejador {
    static final int[] ALVOS = {100, 85, 70};
    static final String[] NOMES = {"Ótimo", "Bom", "Mínimo"};
    static final String[] MODOS = {"Hora exata", "Meta de sono", "Dias verdes"};
    static final int MIN_DIAS_VERDES = 5;

    final Health h;
    final int d;
    LinearLayout corpo;

    Planejador(Health h) { this.h = h; d = h.d; }

    static android.content.SharedPreferences prefs(Context c) { return c.getSharedPreferences("planejador", Context.MODE_PRIVATE); }
    static int alvo(Context c) { return prefs(c).getInt("alvo", 100); }
    static String acordar(Context c) { return prefs(c).getString("acordar", null); }
    static int modoAlarme(Context c) { return prefs(c).getInt("modo_alarme", 0); }

    // Quanto você costuma dormir antes de um dia de recuperação verde: {mediana em minutos, quantos dias}
    static long[] sonoVerde(TreeMap<LocalDate, JSONObject> hist) {
        java.util.List<Double> l = new java.util.ArrayList<>();
        if (hist != null) for (JSONObject o : hist.values())
            if (o.optInt("rec", -1) >= 67 && o.optDouble("dorm", 0) > 0) l.add(o.optDouble("dorm"));
        return new long[]{l.isEmpty() ? 0 : Math.round(Dia.mediana(l)), l.size()};
    }

    // Hora de deitar para mostrar nas outras telas: "agora" se a ideal já passou
    static boolean passou(Dia dia) {
        LocalTime acorda = LocalTime.parse(dia.horaAcordarRef);
        LocalDateTime agora = LocalDateTime.now(Dia.FUSO), hora = agora.toLocalDate().atTime(acorda);
        if (!hora.isAfter(agora)) hora = hora.plusDays(1);
        return hora.minusMinutes(dia.necessidadeSonoMin + dia.sonoAcordadoMin).isBefore(agora);
    }

    static String deitar(Dia dia) { return passou(dia) ? I18n.t("agora") : dia.horaDeitar; }

    void abrir() {
        Tela t = new Tela(h, I18n.t("Planejador de sono"));
        t.aoFechar = h::mostrarHoje;
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(corpo);
        preencher();
    }

    void aplicar() {
        if (h.dia != null) h.dia.calcularSonoHoje();
        preencher();
    }

    void preencher() {
        corpo.removeAllViews();
        Dia dia = h.dia;
        LocalTime acorda = LocalTime.parse(dia.horaAcordarRef);
        LocalDateTime agora = LocalDateTime.now(Dia.FUSO), hora = agora.toLocalDate().atTime(acorda);
        if (!hora.isAfter(agora)) hora = hora.plusDays(1);
        long necessidade = dia.necessidadeSonoMin;
        LocalDateTime deitar = hora.minusMinutes(necessidade + dia.sonoAcordadoMin);
        boolean passou = deitar.isBefore(agora);

        // resultado
        LinearLayout k = h.cartao();
        k.setGravity(Gravity.CENTER_HORIZONTAL);
        k.addView(Tela.nomeForte(h, passou ? "Deite agora" : "Deite às"));
        TextView v = h.texto(passou ? agora.toLocalTime().format(java.time.format.DateTimeFormatter.ofPattern("HH:mm")) : dia.horaDeitar, 56, Tema.texto);
        v.setTypeface(Tema.fNumero);
        k.addView(v);
        long possivel = java.time.Duration.between(agora, hora).toMinutes() - dia.sonoAcordadoMin;
        String sub = passou
            ? I18n.t("O horário ideal já passou. Deitando agora, você dorme ") + Health.horas(Math.max(0, possivel)) + I18n.t(" até ") + dia.horaAcordarRef + "."
            : I18n.t("Para dormir ") + Health.horas(necessidade) + I18n.t(" e acordar às ") + dia.horaAcordarRef + ".";
        TextView st = h.texto(sub, 13, Tema.texto2);
        st.setGravity(Gravity.CENTER);
        k.addView(st);
        corpo.addView(k, h.margem(14));

        // quanto dormir
        LinearLayout m = h.cartao();
        m.addView(h.tituloCartao(I18n.t("Quanto dormir")));
        LinearLayout chips = new LinearLayout(h);
        int atual = alvo(h);
        long cheia = dia.sonoCheio();
        for (int i = 0; i < ALVOS.length; i++) {
            final int a = ALVOS[i];
            LinearLayout b = new LinearLayout(h);
            b.setOrientation(LinearLayout.VERTICAL);
            b.setGravity(Gravity.CENTER);
            b.setPadding(0, 9 * d, 0, 9 * d);
            boolean sel = a == atual;
            b.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 12));
            TextView n = h.texto(I18n.t(NOMES[i]), 13, sel ? Tema.textoBotao : Tema.texto);
            n.setTypeface(Tema.fSemi);
            n.setGravity(Gravity.CENTER);
            b.addView(n, new LinearLayout.LayoutParams(-1, -2));
            TextView hs = h.texto(Health.horas(cheia * a / 100), 12, sel ? Tema.textoBotao : Tema.texto3);
            hs.setGravity(Gravity.CENTER);
            b.addView(hs, new LinearLayout.LayoutParams(-1, -2));
            b.setOnClickListener(x -> { prefs(h).edit().putInt("alvo", a).apply(); aplicar(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 6 * d;
            chips.addView(b, p);
        }
        m.addView(chips, h.margem(10));
        corpo.addView(m, h.margem(10));

        // quando acordar
        LinearLayout w = h.cartao();
        w.setPadding(16 * d, 4 * d, 14 * d, 4 * d);
        android.view.View linha = Tela.indicador(h, "Acordar às", dia.horaAcordarRef + "  ›", 0, true);
        linha.setOnClickListener(x -> {
            Regua r = Regua.horario(h, Regua.minutos(acorda), 5);
            Regua.dialogo(h, I18n.t("Acordar às"), null, new Regua[]{r}, () -> {
                prefs(h).edit().putString("acordar", Regua.hhmm(r.valor)).apply();
                aplicar();
            });
        });
        w.addView(linha);
        corpo.addView(w, h.margem(10));
        if (acordar(h) != null) {
            TextView volta = h.texto(I18n.t("Usar o horário em que acordei hoje"), 13, Tela.AZUL_LINK);
            volta.setPadding(4 * d, 10 * d, 4 * d, 0);
            volta.setOnClickListener(x -> { prefs(h).edit().remove("acordar").apply(); aplicar(); });
            corpo.addView(volta);
        }

        // de onde vem a necessidade
        LinearLayout q = h.cartao();
        q.setPadding(16 * d, 12 * d, 14 * d, 4 * d);
        q.addView(h.tituloCartao(I18n.t("Sua necessidade hoje")));
        q.addView(Tela.indicador(h, "Meta de sono", Health.horas(dia.sonoBase), 0, true));
        q.addView(h.separador());
        q.addView(Tela.indicador(h, "Pelo esforço de hoje", "+" + Health.horas(dia.sonoExtraEsforco), 0, true));
        q.addView(h.separador());
        q.addView(Tela.indicador(h, "Pela última noite", "+" + Health.horas(dia.sonoExtraDivida), 0, true));
        if (dia.sonoCochilos > 0) {
            q.addView(h.separador());
            q.addView(Tela.indicador(h, "Cochilos de hoje", "−" + Health.horas(dia.sonoCochilos), 0, true));
        }
        if (alvo(h) != 100) {
            q.addView(h.separador());
            q.addView(Tela.indicador(h, "Meta escolhida", alvo(h) + "%", 0, true));
        }
        q.addView(h.separador());
        q.addView(Tela.indicador(h, "Sono necessário", Health.horas(necessidade), 0, true));
        q.addView(h.separador());
        q.addView(Tela.indicador(h, "Tempo acordado na cama", "+" + Health.horas(dia.sonoAcordadoMin), 0, true));
        q.addView(h.separador());
        q.addView(Tela.indicador(h, "Tempo na cama", Health.horas(necessidade + dia.sonoAcordadoMin), 0, true));
        corpo.addView(q, h.margem(10));

        // últimos 7 dias
        LinearLayout r = h.cartao();
        r.setPadding(16 * d, 12 * d, 14 * d, 4 * d);
        r.addView(h.tituloCartao(I18n.t("Últimos 7 dias")));
        double divida = 0, soma = 0;
        int n = 0;
        TreeMap<LocalDate, JSONObject> hist = h.historico;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        if (hist != null) for (LocalDate x = hoje.minusDays(6); !x.isAfter(hoje); x = x.plusDays(1)) {
            JSONObject o = hist.get(x);
            double dm = o == null ? 0 : o.optDouble("dorm", 0);
            if (dm <= 0) continue;
            soma += dm;
            n++;
            divida += Math.max(0, dia.sonoBase - dm);
        }
        r.addView(Tela.indicador(h, "Média de sono", n == 0 ? "—" : Health.horas(Math.round(soma / n)), 0, true));
        r.addView(h.separador());
        r.addView(Tela.indicador(h, "Sono que faltou", n == 0 ? "—" : Health.horas(Math.round(divida)), 0, true));
        r.addView(h.separador());
        r.addView(Tela.indicador(h, "Variação do horário", Double.isNaN(dia.regularidadeMin) ? "—" : "± " + Health.horas(Math.round(dia.regularidadeMin)), 0, true));
        corpo.addView(r, h.margem(10));

        corpo.addView(cartaoAlarme(dia, hora), h.margem(10));
    }

    // Alarme: hora exata, ou "vou dormir agora" para completar o sono, sem passar da hora escolhida
    View cartaoAlarme(Dia dia, LocalDateTime limite) {
        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Alarme")));
        int modo = modoAlarme(h);
        LinearLayout chips = new LinearLayout(h);
        for (int i = 0; i < MODOS.length; i++) {
            final int m = i;
            TextView b = h.texto(I18n.t(MODOS[i]), 13, i == modo ? Tema.textoBotao : Tema.texto);
            b.setTypeface(Tema.fSemi);
            b.setGravity(Gravity.CENTER);
            b.setPadding(0, 11 * d, 0, 11 * d);
            b.setBackground(h.fundoCor(i == modo ? Tema.botao : Tema.trilho, 12));
            b.setOnClickListener(x -> { prefs(h).edit().putInt("modo_alarme", m).apply(); preencher(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 6 * d;
            chips.addView(b, p);
        }
        k.addView(chips, h.margem(10));

        long[] verde = sonoVerde(h.historico);
        boolean semDados = modo == 2 && verde[1] < MIN_DIAS_VERDES;
        long sono = modo == 1 ? dia.necessidadeSonoMin : verde[0];
        String lim = dia.horaAcordarRef, sub;
        if (modo == 0) sub = I18n.t("Toca às ") + lim + ".";
        else if (semDados) sub = I18n.t("Preciso de ") + MIN_DIAS_VERDES + I18n.t(" dias verdes no histórico. Você tem ") + verde[1] + ".";
        else if (modo == 1) sub = I18n.t("Quando for deitar, toque no botão. O alarme fica para completar ") + Health.horas(sono) + I18n.t(" de sono, sem passar de ") + lim + ".";
        else sub = I18n.t("Nos seus ") + verde[1] + I18n.t(" dias verdes, você dormiu cerca de ") + Health.horas(sono) + I18n.t(". Quando for deitar, toque no botão. O alarme fica para completar esse sono, sem passar de ") + lim + ".";
        TextView st = h.texto(sub, 13, Tema.texto2);
        st.setLineSpacing(0, 1.2f);
        st.setPadding(2 * d, 10 * d, 2 * d, 0);
        k.addView(st);

        if (!semDados) {
            LocalTime previsto = modo == 0 ? limite.toLocalTime() : horaAlarme(dia, sono, limite);
            String hhmm = previsto.format(java.time.format.DateTimeFormatter.ofPattern("HH:mm"));
            TextView alarme = h.botao(modo == 0 ? I18n.t("Criar alarme para ") + hhmm : I18n.t("Vou dormir agora · ") + hhmm);
            alarme.setOnClickListener(x -> criarAlarme(modo == 0 ? limite.toLocalTime() : horaAlarme(dia, sono, limite)));
            k.addView(alarme, h.margem(12));
        }
        TextView nota = h.texto(I18n.t("O alarme abre o relógio do celular. Os dados do sono só chegam depois que você acorda e o Fitbit sincroniza, então o app não consegue acordar você no instante em que a recuperação fica verde: \"Dias verdes\" usa o sono que costuma vir antes deles."), 12, Tema.texto3);
        nota.setLineSpacing(0, 1.2f);
        nota.setPadding(2 * d, 10 * d, 2 * d, 0);
        k.addView(nota);
        return k;
    }

    // Agora + o tempo acordado de costume + o sono desejado, sem passar do limite
    static LocalTime horaAlarme(Dia dia, long sono, LocalDateTime limite) {
        LocalDateTime t = LocalDateTime.now(Dia.FUSO).plusMinutes(sono + dia.sonoAcordadoMin);
        return (t.isAfter(limite) ? limite : t).toLocalTime();
    }

    void criarAlarme(LocalTime t) {
        Intent i = new Intent(AlarmClock.ACTION_SET_ALARM)
            .putExtra(AlarmClock.EXTRA_HOUR, t.getHour())
            .putExtra(AlarmClock.EXTRA_MINUTES, t.getMinute())
            .putExtra(AlarmClock.EXTRA_MESSAGE, I18n.t("Hora de acordar"));
        try { h.startActivity(i); }
        catch (Exception e) { Toast.makeText(h, I18n.t("Não encontrei um app de relógio."), Toast.LENGTH_LONG).show(); }
    }
}
