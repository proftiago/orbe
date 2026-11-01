package dev.orbe.health;

import android.app.AlertDialog;
import android.content.ContentValues;
import android.database.Cursor;
import android.provider.CalendarContract;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

// Partes do Orbe Intelligence além do chat simples: respostas com gráficos e
// tabelas, a memória (o que a IA sabe sobre você) e os planos da semana que
// vão para a agenda do Google (files/planos.json guarda os eventos criados).
class Intel {
    final Health h;
    final int d;

    Intel(Health h) { this.h = h; d = h.d; }

    // ---- resposta com blocos ```grafico``` e ```tabela``` ----

    static final Pattern BLOCO = Pattern.compile("```(grafico|tabela)\\s*\\n(.*?)\\n```", Pattern.DOTALL);

    void renderizar(LinearLayout bolha, String resposta) {
        bolha.removeAllViews();
        Matcher m = BLOCO.matcher(resposta);
        int pos = 0;
        while (m.find()) {
            texto(bolha, resposta.substring(pos, m.start()));
            try {
                JSONObject o = new JSONObject(m.group(2));
                bolha.addView(m.group(1).equals("grafico") ? grafico(o) : tabela(o), h.margem(8));
            } catch (Exception e) {
                texto(bolha, m.group(0));
            }
            pos = m.end();
        }
        texto(bolha, resposta.substring(pos));
    }

    void texto(LinearLayout bolha, String s) {
        s = Health.limparMarkdown(s).trim();
        if (s.isEmpty()) return;
        TextView t = h.texto(s, 15, Tema.texto);
        t.setLineSpacing(0, 1.25f);
        bolha.addView(t, h.margem(bolha.getChildCount() == 0 ? 0 : 8));
    }

    View grafico(JSONObject o) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        TextView t = h.texto(o.optString("titulo"), 13, Tema.texto2);
        t.setTypeface(h.medio);
        c.addView(t);
        JSONArray rot = o.optJSONArray("rotulos"), val = o.optJSONArray("valores");
        int n = val == null ? 0 : val.length();
        double[] v = new double[n];
        String[] r = new String[n];
        double max = 1;
        for (int i = 0; i < n; i++) {
            v[i] = val.isNull(i) ? Double.NaN : val.optDouble(i, Double.NaN);
            r[i] = rot != null && i < rot.length() ? rot.optString(i) : "";
            if (!Double.isNaN(v[i])) max = Math.max(max, v[i]);
        }
        View g;
        if ("barras".equals(o.optString("tipo"))) {
            Barras b = new Barras(h, Tema.SONO);
            b.unidade = "";
            b.definir(v, r, max * 1.1);
            g = b;
        } else {
            Tendencia tl = new Tendencia(h, Tema.SONO);
            tl.definir(v, n > 0 ? r[0] : "", n > 0 ? r[n - 1] : "", o.optString("unidade"));
            g = tl;
        }
        c.addView(g, new LinearLayout.LayoutParams(-1, 140 * d));
        return c;
    }

    View tabela(JSONObject o) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        TextView t = h.texto(o.optString("titulo"), 13, Tema.texto2);
        t.setTypeface(h.medio);
        c.addView(t);
        LinearLayout grade = new LinearLayout(h);
        grade.setOrientation(LinearLayout.VERTICAL);
        JSONArray col = o.optJSONArray("colunas"), lin = o.optJSONArray("linhas");
        if (col != null) grade.addView(linhaTabela(col, true));
        if (lin != null) for (int i = 0; i < lin.length(); i++) {
            JSONArray l = lin.optJSONArray(i);
            if (l != null) grade.addView(linhaTabela(l, false));
        }
        HorizontalScrollView hs = new HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        hs.addView(grade);
        c.addView(hs, h.margem(6));
        return c;
    }

    View linhaTabela(JSONArray a, boolean cabecalho) {
        LinearLayout l = new LinearLayout(h);
        l.setPadding(0, 6 * d, 0, 6 * d);
        if (cabecalho) l.setBackground(h.fundoCor(Tema.trilho, 6));
        for (int i = 0; i < a.length(); i++) {
            String v = a.isNull(i) || a.optString(i).equals("null") || a.optString(i).equals("-1") ? "—" : a.optString(i);
            TextView t = h.texto(v, 13, cabecalho ? Tema.texto : Tema.texto2);
            if (cabecalho) t.setTypeface(h.medio);
            t.setPadding(8 * d, 0, 8 * d, 0);
            t.setMinWidth(76 * d);
            l.addView(t);
        }
        return l;
    }

    // ---- memória ----

    View cartaoMemoria() {
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto("O que eu sei sobre você", 15, Tema.texto);
        t.setTypeface(h.medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView ed = h.texto("Editar", 12, Tema.texto2);
        ed.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        ed.setBackground(h.fundoCor(Tema.trilho, 14));
        ed.setOnClickListener(v -> editarMemoria());
        cab.addView(ed);
        k.addView(cab);
        String m = IA.memoria(h);
        TextView x = h.texto(m.isEmpty() ? "Nada ainda. Conte suas metas, rotina, preferências e restrições na conversa: eu guardo o que for duradouro e uso nas próximas respostas e planos." : m,
            13, m.isEmpty() ? Tema.texto3 : Tema.texto2);
        x.setLineSpacing(0, 1.25f);
        x.setPadding(0, 8 * d, 0, 0);
        k.addView(x);
        return k;
    }

    void editarMemoria() {
        EditText e = new EditText(h);
        e.setText(IA.memoria(h));
        e.setHint("- Meta: perder 8 kg até março\n- Dou aulas de manhã e à tarde");
        e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        e.setMinLines(4);
        LinearLayout c = new LinearLayout(h);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        c.addView(e, new LinearLayout.LayoutParams(-1, -2));
        new AlertDialog.Builder(h).setTitle("O que a IA sabe sobre você").setView(c)
            .setPositiveButton("Salvar", (dl, w) -> { IA.salvarMemoria(h, e.getText().toString()); h.recarregarCoach(); })
            .setNeutralButton("Apagar tudo", (dl, w) -> { IA.salvarMemoria(h, ""); h.recarregarCoach(); })
            .setNegativeButton("Cancelar", null).show();
    }

    // ---- planos da semana → agenda ----

    void pedirPlano(String tipo) {
        if (h.dia == null) return;
        EditText e = new EditText(h);
        e.setHint(tipo.equals("cardio") ? "Ex.: caminhada de manhã cedo, 4x por semana, tenho uma subida perto de casa"
            : tipo.equals("treino") ? "Ex.: 3x por semana, 40 min, antes das aulas, caminhada e musculação em casa com halteres"
            : "Ex.: café rápido, almoço de marmita, sem leite, gosto de frango e ovos");
        e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        e.setMinLines(3);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        c.addView(h.texto("A IA usa sua recuperação, o histórico, a memória e as metas. Diga o que for importante:", 13, Tema.texto3));
        c.addView(e, new LinearLayout.LayoutParams(-1, -2));
        new AlertDialog.Builder(h).setTitle(tipo.equals("treino") ? "Plano de treino da semana" : tipo.equals("cardio") ? "Plano de cardio da semana" : "Plano alimentar da semana").setView(c)
            .setPositiveButton("Montar", (dl, w) -> gerar(tipo, e.getText().toString().trim()))
            .setNegativeButton("Cancelar", null).show();
    }

    void gerar(String tipo, String pref) {
        Toast.makeText(h, "Montando o plano… (leva uns 20 s)", Toast.LENGTH_LONG).show();
        JSONObject r = h.dia.resumo();
        Diario.complementar(h, r);
        try { r.put("historico_30_dias", h.historicoCompacto()); } catch (Exception ignored) { }
        h.rede.execute(() -> {
            try {
                JSONObject p = h.ia.plano(tipo, pref, r);
                h.principal.post(() -> mostrarPlano(tipo, p));
            } catch (Exception x) {
                h.principal.post(() -> Toast.makeText(h, "Não consegui montar o plano (" + x.getMessage() + ")", Toast.LENGTH_LONG).show());
            }
        });
    }

    void mostrarPlano(String tipo, JSONObject p) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 8 * d);
        TextView res = h.texto(p.optString("resumo"), 14, Tema.texto2);
        res.setLineSpacing(0, 1.2f);
        c.addView(res);
        JSONArray ev = p.optJSONArray("eventos");
        if (ev != null) for (int i = 0; i < ev.length(); i++) {
            JSONObject e = ev.optJSONObject(i);
            LinearLayout l = new LinearLayout(h);
            l.setOrientation(LinearLayout.VERTICAL);
            l.setPadding(0, 12 * d, 0, 0);
            String quando;
            try {
                LocalDate dt = LocalDate.parse(e.optString("data"));
                quando = new String[]{"Seg", "Ter", "Qua", "Qui", "Sex", "Sáb", "Dom"}[dt.getDayOfWeek().getValue() - 1] + " " + dt.getDayOfMonth() + " · " + e.optString("inicio");
            } catch (Exception x) {
                quando = e.optString("data") + " " + e.optString("inicio");
            }
            TextView n = h.texto(quando + " · " + e.optString("titulo"), 14, Tema.texto);
            n.setTypeface(h.medio);
            l.addView(n);
            TextView ds = h.texto(e.optString("descricao"), 12, Tema.texto3);
            ds.setLineSpacing(0, 1.15f);
            l.addView(ds);
            c.addView(l);
        }
        ScrollView rol = new ScrollView(h);
        rol.addView(c);
        new AlertDialog.Builder(h).setTitle(p.optString("titulo")).setView(rol)
            .setPositiveButton("Pôr na agenda", (dl, w) -> paraAgenda(tipo, p))
            .setNegativeButton("Descartar", null).show();
    }

    // Agenda do Google principal (ou a primeira que aceita eventos)
    long agenda() {
        String[] col = {CalendarContract.Calendars._ID, CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.Calendars.IS_PRIMARY};
        long escolhida = -1;
        try (Cursor c = h.getContentResolver().query(CalendarContract.Calendars.CONTENT_URI, col,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL + ">=" + CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR + " AND " + CalendarContract.Calendars.VISIBLE + "=1",
            null, null)) {
            while (c != null && c.moveToNext()) {
                boolean google = "com.google".equals(c.getString(1));
                if (google && c.getInt(2) == 1) return c.getLong(0);
                if (escolhida < 0 || google) escolhida = c.getLong(0);
            }
        }
        return escolhida;
    }

    void paraAgenda(String tipo, JSONObject p) {
        if (h.checkSelfPermission(android.Manifest.permission.WRITE_CALENDAR) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            h.planoPendente = new Object[]{tipo, p};
            h.requestPermissions(new String[]{android.Manifest.permission.WRITE_CALENDAR, android.Manifest.permission.READ_CALENDAR}, 3);
            return;
        }
        long cal = agenda();
        if (cal < 0) { Toast.makeText(h, "Não achei uma agenda do Google no celular", Toast.LENGTH_LONG).show(); return; }
        JSONArray ids = new JSONArray();
        JSONArray ev = p.optJSONArray("eventos");
        int n = 0;
        if (ev != null) for (int i = 0; i < ev.length(); i++) {
            JSONObject e = ev.optJSONObject(i);
            try {
                long ini = LocalDate.parse(e.optString("data")).atTime(LocalTime.parse(e.optString("inicio"))).atZone(Dia.FUSO).toInstant().toEpochMilli();
                ContentValues v = new ContentValues();
                v.put(CalendarContract.Events.CALENDAR_ID, cal);
                v.put(CalendarContract.Events.TITLE, e.optString("titulo"));
                v.put(CalendarContract.Events.DESCRIPTION, e.optString("descricao") + "\n\n— Orbe Health");
                v.put(CalendarContract.Events.DTSTART, ini);
                v.put(CalendarContract.Events.DTEND, ini + Math.max(10, e.optInt("duracao_min", 30)) * 60_000L);
                v.put(CalendarContract.Events.EVENT_TIMEZONE, Dia.FUSO.getId());
                android.net.Uri u = h.getContentResolver().insert(CalendarContract.Events.CONTENT_URI, v);
                if (u != null) { ids.put(Long.parseLong(u.getLastPathSegment())); n++; }
            } catch (Exception ignored) {
            }
        }
        JSONArray planos = planos();
        try {
            planos.put(new JSONObject().put("tipo", tipo).put("titulo", p.optString("titulo")).put("resumo", p.optString("resumo"))
                .put("criado", LocalDate.now().toString()).put("eventos", ids));
            Files.write(new File(h.getFilesDir(), "planos.json").toPath(), planos.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        Toast.makeText(h, n + (n == 1 ? " evento na agenda" : " eventos na agenda"), Toast.LENGTH_LONG).show();
        h.recarregarCoach();
    }

    JSONArray planos() {
        try {
            File f = new File(h.getFilesDir(), "planos.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    void removerPlano(int i) {
        JSONArray a = planos();
        JSONObject p = a.optJSONObject(i);
        if (p == null) return;
        JSONArray ids = p.optJSONArray("eventos");
        if (ids != null) for (int j = 0; j < ids.length(); j++) {
            try { h.getContentResolver().delete(android.content.ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, ids.optLong(j)), null, null); } catch (Exception ignored) { }
        }
        a.remove(i);
        try { Files.write(new File(h.getFilesDir(), "planos.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
        h.recarregarCoach();
    }

    // Botões dos planos + planos já na agenda
    View cartaoPlanos() {
        LinearLayout k = h.cartao();
        TextView t = h.texto("Planos da semana", 15, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto("A IA monta e coloca na sua agenda do Google", 12, Tema.texto3));
        LinearLayout bts = new LinearLayout(h);
        TextView tr = h.botao("Treino");
        tr.setOnClickListener(v -> pedirPlano("treino"));
        bts.addView(tr, new LinearLayout.LayoutParams(0, -2, 1));
        TextView al = h.botao("Alimentação");
        al.setOnClickListener(v -> pedirPlano("alimentacao"));
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(0, -2, 1);
        ap.leftMargin = 8 * d;
        bts.addView(al, ap);
        k.addView(bts, h.margem(12));
        JSONArray a = planos();
        for (int i = a.length() - 1; i >= 0; i--) {
            JSONObject p = a.optJSONObject(i);
            final int idx = i;
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 12 * d, 0, 0);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView n = h.texto(p.optString("titulo"), 14, Tema.texto);
            n.setTypeface(h.medio);
            e.addView(n);
            int ne = p.optJSONArray("eventos") == null ? 0 : p.optJSONArray("eventos").length();
            e.addView(h.texto("criado em " + p.optString("criado") + " · " + ne + " eventos na agenda", 12, Tema.texto3));
            l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            TextView rm = h.texto("Remover", 12, Tema.VERMELHO);
            rm.setPadding(10 * d, 6 * d, 10 * d, 6 * d);
            rm.setOnClickListener(v -> new AlertDialog.Builder(h).setMessage("Remover \"" + p.optString("titulo") + "\" e os eventos dele da agenda?")
                .setPositiveButton("Remover", (dl, w) -> removerPlano(idx)).setNegativeButton("Cancelar", null).show());
            l.addView(rm);
            k.addView(l);
        }
        return k;
    }
}
