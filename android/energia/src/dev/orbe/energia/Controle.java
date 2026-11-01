package dev.orbe.energia;

import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.ResolveInfo;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

// Aba "Controle": cada app ganha um nível (Livre, Econômico, Dormindo) ou
// escolhas uma a uma do que pode fazer escondido. Quem aplica é o
// controle.sh do módulo Orbe Energia (root), que também guarda as escolhas
// e fecha os apps "dormindo" depois que a tela apaga.
class Controle {
    static final String SCRIPT = "/data/adb/modules/orbe-energia/controle.sh", DIR = "/data/adb/orbe-energia";
    static final String ORDEM = "fjwads";
    static final String ECONOMICO = "fjwa", DORMINDO = "fjwads";
    static final String[][] ITENS = {
        {"f", "Rodar escondido", "Trabalhar em segundo plano quando você não está usando"},
        {"j", "Tarefas agendadas", "Sincronizar e atualizar sozinho (bloqueado: no máximo 1 vez por dia)"},
        {"w", "Manter o celular acordado", "Impedir o celular de entrar em sono profundo"},
        {"a", "Alarmes exatos", "Acordar o celular em horário marcado (não afeta o app Relógio)"},
        {"d", "Internet móvel escondida", "Usar dados móveis em segundo plano (no Wi-Fi continua podendo)"},
        {"s", "Dormir", "Ser fechado quando a tela apaga; só volta quando você abrir"},
    };

    final Energia e;
    final int d;
    final Map<String, String> escolhas = new HashMap<>();   // pacote -> letras bloqueadas
    boolean pronto;            // o módulo está instalado e o root liberado
    int minutos = 5;
    String dormiu = "";
    // Seleção de vários (toque e segure um app)
    final Set<String> sel = new java.util.LinkedHashSet<>();
    final Map<String, TextView> marcas = new HashMap<>();
    final List<String> visiveis = new ArrayList<>();
    boolean selecionando;
    View barra;
    TextView barraTexto;

    Controle(Energia e) {
        this.e = e;
        d = e.d;
    }

    // Roda na fila (fora da thread principal)
    void ler() {
        String s = Sistema.root("[ -f " + SCRIPT + " ] && echo OK; cat " + DIR + "/apps.conf 2>/dev/null; echo M:$(cat " + DIR
            + "/minutos 2>/dev/null); echo D:$(cat " + DIR + "/dormiu.txt 2>/dev/null)");
        Map<String, String> m = new HashMap<>();
        boolean ok = false;
        int min = 5;
        String dm = "";
        for (String l : s.split("\n")) {
            l = l.trim();
            if (l.equals("OK")) ok = true;
            else if (l.startsWith("M:")) { try { min = Integer.parseInt(l.substring(2).trim()); } catch (Exception ignored) { } }
            else if (l.startsWith("D:")) dm = l.substring(2).trim();
            else if (l.contains(" ") && l.contains(".")) {
                String[] p = l.split("\\s+");
                if (p.length == 2) m.put(p[0], p[1]);
            }
        }
        boolean okf = ok;
        int minf = min;
        String dmf = dm;
        e.principal.post(() -> { pronto = okf; minutos = minf; dormiu = dmf; escolhas.clear(); escolhas.putAll(m); });
    }

    String letras(String pacote) {
        String l = escolhas.get(pacote);
        return l == null ? "" : l;
    }

    static String nivel(String l) {
        if (l.isEmpty()) return "Livre";
        if (l.equals(ECONOMICO)) return "Econômico";
        if (l.equals(DORMINDO)) return "Dormindo";
        return "Personalizado";
    }

    static int cor(String nivel) {
        switch (nivel) {
            case "Econômico": return Energia.LARANJA;
            case "Dormindo": return Energia.ROXO;
            case "Personalizado": return Energia.ROSA;
            default: return Energia.VERDE;
        }
    }

    static String normalizar(String l) {
        StringBuilder b = new StringBuilder();
        for (char c : ORDEM.toCharArray()) if (l.indexOf(c) >= 0) b.append(c);
        return b.toString();
    }

    // Grava e aplica; depois chama "feito" na thread principal com true/false
    void definir(String pacote, String l, java.util.function.Consumer<Boolean> feito) {
        String n = normalizar(l);
        e.fila.execute(() -> {
            boolean ok = Sistema.root("sh " + SCRIPT + " definir " + pacote + " " + (n.isEmpty() ? "-" : n)).contains("feito");
            e.principal.post(() -> {
                if (ok) {
                    if (n.isEmpty()) escolhas.remove(pacote); else escolhas.put(pacote, n);
                    if (n.contains("f")) e.restritos.add(pacote); else e.restritos.remove(pacote);
                } else {
                    Toast.makeText(e, "Precisa do módulo Orbe Energia no KernelSU (e root para o Energia)", Toast.LENGTH_LONG).show();
                }
                feito.accept(ok);
            });
        });
    }

    // Apps que aparecem na gaveta, menos os que o celular precisa para funcionar
    List<String[]> appsControlaveis() {
        Intent i = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        Set<String> vistos = new HashSet<>();
        Set<String> essenciais = essenciais();
        List<String[]> r = new ArrayList<>();
        for (ResolveInfo ri : e.getPackageManager().queryIntentActivities(i, 0)) {
            String p = ri.activityInfo.packageName;
            if (!vistos.add(p) || essenciais.contains(p) || critico(p)) continue;
            r.add(new String[]{p, ri.loadLabel(e.getPackageManager()).toString()});
        }
        return r;
    }

    static boolean critico(String p) {
        return p.startsWith("com.google.android.gms") || p.startsWith("com.google.android.gsf") || p.startsWith("dev.orbe.")
            || p.equals("com.rifsxd.ksunext") || p.startsWith("com.android.") || p.startsWith("android")
            || p.startsWith("com.google.android.inputmethod") || p.startsWith("com.google.android.dialer")
            || p.startsWith("com.google.android.apps.messaging") || p.startsWith("com.google.android.deskclock")
            || p.startsWith("com.qualcomm") || p.startsWith("org.lineageos") || p.startsWith("com.lunaris");
    }

    // Tela inicial, telefone, SMS e teclado padrão
    Set<String> essenciais() {
        Set<String> s = new HashSet<>();
        try {
            ResolveInfo h = e.getPackageManager().resolveActivity(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0);
            if (h != null) s.add(h.activityInfo.packageName);
        } catch (Exception ignored) { }
        try {
            android.telecom.TelecomManager t = e.getSystemService(android.telecom.TelecomManager.class);
            if (t.getDefaultDialerPackage() != null) s.add(t.getDefaultDialerPackage());
        } catch (Exception ignored) { }
        try {
            String sms = android.provider.Telephony.Sms.getDefaultSmsPackage(e);
            if (sms != null) s.add(sms);
        } catch (Exception ignored) { }
        try {
            String ime = android.provider.Settings.Secure.getString(e.getContentResolver(), "default_input_method");
            if (ime != null) s.add(ime.split("/")[0]);
        } catch (Exception ignored) { }
        return s;
    }

    // ---- a página ----

    void pagina(LinearLayout c) {
        TextView intro = e.texto("O que cada app pode fazer quando você não está usando.", 14, Energia.TEXTO2);
        intro.setPadding(4 * d, 10 * d, 0, 0);
        c.addView(intro);
        if (!pronto) {
            c.addView(e.cartao("FALTA UM PASSO", Energia.LARANJA, "Precisa do módulo Orbe Energia",
                "Instale o módulo pelo KernelSU Next e libere o root para o Energia (KernelSU → Superusuário). Sem isso o Android não deixa um app mexer em outros."),
                e.margem(12));
            return;
        }
        c.addView(cartaoDormir(), e.margem(12));

        // gasto de cada app (para ordenar: quem mais gasta primeiro)
        Map<String, Analise.App> gasto = new HashMap<>();
        for (Analise.App a : e.analise.apps) gasto.put(a.pacote, a);
        List<String[]> apps = appsControlaveis();
        apps.sort((x, y) -> {
            double gx = gasto.containsKey(x[0]) ? gasto.get(x[0]).total : 0, gy = gasto.containsKey(y[0]) ? gasto.get(y[0]).total : 0;
            if (gx != gy) return Double.compare(gy, gx);
            return x[1].compareToIgnoreCase(y[1]);
        });

        int livres = 0, eco = 0, dorm = 0, pers = 0;
        for (String[] a : apps) {
            switch (nivel(letras(a[0]))) {
                case "Livre": livres++; break;
                case "Econômico": eco++; break;
                case "Dormindo": dorm++; break;
                default: pers++;
            }
        }
        LinearLayout resumo = new LinearLayout(e);
        resumo.addView(e.medida("LIVRES", "" + livres, "tudo liberado", Energia.VERDE), e.peso(0));
        resumo.addView(e.medida("ECONÔMICOS", "" + eco, "só com push", Energia.LARANJA), e.peso(8));
        resumo.addView(e.medida("DORMINDO", "" + dorm, pers > 0 ? "+" + pers + " do seu jeito" : "fechados", Energia.ROXO), e.peso(8));
        c.addView(resumo, e.margem(12));

        LinearLayout dica = new LinearLayout(e);
        dica.setGravity(Gravity.CENTER_VERTICAL);
        dica.setPadding(4 * d, 0, 0, 0);
        dica.addView(e.texto("Toque e segure para escolher vários", 13, Energia.TEXTO3), new LinearLayout.LayoutParams(0, -2, 1));
        TextView varios = e.texto("Selecionar", 13, 0xFF120B2B);
        varios.setTypeface(e.medio);
        varios.setPadding(14 * d, 7 * d, 14 * d, 7 * d);
        varios.setBackground(e.vidro(14, 0xFFEDE7FF));
        varios.setOnClickListener(v -> { if (selecionando) sair(); else entrar(); });
        dica.addView(varios);
        c.addView(dica, e.margem(14));

        marcas.clear();
        visiveis.clear();
        for (String[] a : apps) visiveis.add(a[0]);
        LinearLayout lista = e.cartaoVazio();
        lista.setPadding(14 * d, 6 * d, 14 * d, 6 * d);
        boolean primeiro = true;
        for (String[] a : apps) {
            if (!primeiro) {
                View sep = new View(e);
                sep.setBackgroundColor(0x14FFFFFF);
                lista.addView(sep, new LinearLayout.LayoutParams(-1, 1));
            }
            primeiro = false;
            lista.addView(linha(a[0], a[1], gasto.get(a[0])));
        }
        c.addView(lista, e.margem(12));
    }

    View cartaoDormir() {
        LinearLayout c = e.cartaoVazio();
        c.addView(e.rotulo("DORMIR"));
        TextView t = e.texto("Fechar os apps dormindo depois de", 17, Color.WHITE);
        t.setTypeface(e.medio);
        t.setPadding(0, 8 * d, 0, 10 * d);
        c.addView(t);
        LinearLayout op = new LinearLayout(e);
        int[] valores = {1, 5, 15, 30};
        List<TextView> chips = new ArrayList<>();
        for (int v : valores) {
            TextView ch = e.texto(v + " min", 13, 0);
            ch.setTypeface(e.medio);
            ch.setGravity(Gravity.CENTER);
            ch.setPadding(0, 9 * d, 0, 9 * d);
            chips.add(ch);
            op.addView(ch, e.peso(chips.size() == 1 ? 0 : 6));
        }
        Runnable pintar = () -> {
            for (int i = 0; i < valores.length; i++) {
                boolean sel = valores[i] == minutos;
                chips.get(i).setTextColor(sel ? 0xFF120B2B : Energia.TEXTO2);
                chips.get(i).setBackground(e.vidro(14, sel ? 0xFFEDE7FF : 0x14FFFFFF));
            }
        };
        pintar.run();
        for (int i = 0; i < valores.length; i++) {
            int v = valores[i];
            chips.get(i).setOnClickListener(x -> {
                minutos = v;
                pintar.run();
                e.fila.execute(() -> Sistema.root("echo " + v + " > " + DIR + "/minutos"));
            });
        }
        c.addView(op);
        String sub = "com a tela apagada. Música tocando, GPS e envios em andamento não são interrompidos.";
        if (!dormiu.isEmpty()) {
            String[] p = dormiu.split(" ");
            if (p.length >= 3) sub += "\nÚltima vez: " + p[0] + " às " + p[1] + " · " + p[2] + (p[2].equals("1") ? " app fechado" : " apps fechados");
        }
        TextView x = e.texto(sub, 13, Energia.TEXTO2);
        x.setPadding(0, 10 * d, 0, 0);
        x.setLineSpacing(0, 1.2f);
        c.addView(x);
        TextView agora = e.texto("Dormir agora", 14, 0xFF120B2B);
        agora.setTypeface(e.medio);
        agora.setGravity(Gravity.CENTER);
        agora.setPadding(0, 11 * d, 0, 11 * d);
        agora.setBackground(e.vidro(16, 0xFFEDE7FF));
        agora.setOnClickListener(v -> {
            agora.setEnabled(false);
            agora.setAlpha(0.5f);
            e.fila.execute(() -> {
                String n = Sistema.root("sh " + SCRIPT + " dormir agora").trim();
                ler();
                e.principal.post(() -> {
                    Toast.makeText(e, n.equals("1") ? "1 app foi dormir" : (n.isEmpty() ? "0" : n) + " apps foram dormir", Toast.LENGTH_SHORT).show();
                    e.mostrarPagina(3);
                });
            });
        });
        c.addView(agora, e.margem(14));
        return c;
    }

    View linha(String pacote, String nome, Analise.App gasto) {
        LinearLayout l = new LinearLayout(e);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 11 * d, 0, 11 * d);
        TextView marca = e.texto("", 14, 0xFF120B2B);
        marca.setGravity(Gravity.CENTER);
        marca.setTypeface(e.negrito);
        LinearLayout.LayoutParams kp = new LinearLayout.LayoutParams(24 * d, 24 * d);
        kp.rightMargin = 12 * d;
        l.addView(marca, kp);
        marcas.put(pacote, marca);
        pintarMarca(pacote);
        ImageView ic = new ImageView(e);
        try { ic.setImageDrawable(e.getPackageManager().getApplicationIcon(pacote)); } catch (Exception x) { ic.setImageDrawable(e.vidro(10, 0x33FFFFFF)); }
        l.addView(ic, new LinearLayout.LayoutParams(38 * d, 38 * d));
        LinearLayout meio = new LinearLayout(e);
        meio.setOrientation(LinearLayout.VERTICAL);
        TextView n = e.texto(nome, 15, Color.WHITE);
        n.setTypeface(e.medio);
        n.setSingleLine(true);
        n.setEllipsize(android.text.TextUtils.TruncateAt.END);
        meio.addView(n);
        String sub = gasto == null || gasto.total < 0.5 ? "sem gasto desde a última carga"
            : String.format(Locale.ROOT, "%.0f mAh · escondido %s", gasto.total, Analise.tempo(gasto.tFundo + gasto.tServico));
        meio.addView(e.texto(sub, 12, Energia.TEXTO3));
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(0, -2, 1);
        mp.leftMargin = 14 * d;
        l.addView(meio, mp);
        String nv = nivel(letras(pacote));
        int cor = cor(nv);
        TextView pill = e.texto(nv, 12, cor);
        pill.setTypeface(e.medio);
        pill.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        pill.setBackground(e.vidro(14, (cor & 0x00FFFFFF) | 0x26000000));
        LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(-2, -2);
        pp.leftMargin = 10 * d;
        l.addView(pill, pp);
        l.setOnClickListener(v -> { if (selecionando) alternar(pacote); else folha(pacote, nome); });
        l.setOnLongClickListener(v -> {
            v.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
            if (!selecionando) entrar();
            alternar(pacote);
            return true;
        });
        return l;
    }

    // ---- vários de uma vez ----

    void pintarMarca(String pacote) {
        TextView m = marcas.get(pacote);
        if (m == null) return;
        m.setVisibility(selecionando ? View.VISIBLE : View.GONE);
        boolean s = sel.contains(pacote);
        m.setText(s ? "✓" : "");
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setShape(android.graphics.drawable.GradientDrawable.OVAL);
        if (s) g.setColor(0xFFEDE7FF); else g.setStroke(2 * d, 0x59FFFFFF);
        m.setBackground(g);
    }

    void alternar(String pacote) {
        if (!sel.remove(pacote)) sel.add(pacote);
        pintarMarca(pacote);
        atualizarBarra();
    }

    void entrar() {
        if (selecionando) return;
        selecionando = true;
        for (String p : marcas.keySet()) pintarMarca(p);
        mostrarBarra();
    }

    void sair() {
        if (!selecionando) return;
        selecionando = false;
        sel.clear();
        for (String p : marcas.keySet()) pintarMarca(p);
        if (barra != null) {
            View b = barra;
            barra = null;
            b.animate().translationY(b.getHeight() + 40 * d).setDuration(200).withEndAction(() -> e.raiz.removeView(b)).start();
        }
        e.rolagens[3].setPadding(0, 0, 0, e.baixo + 28 * d);
    }

    void atualizarBarra() {
        if (barraTexto == null) return;
        int n = sel.size();
        barraTexto.setText(n == 0 ? "Escolha os apps" : n == 1 ? "1 app selecionado" : n + " apps selecionados");
    }

    void mostrarBarra() {
        LinearLayout b = new LinearLayout(e);
        b.setOrientation(LinearLayout.VERTICAL);
        b.setPadding(18 * d, 14 * d, 18 * d, 16 * d);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setColor(0xF21A1236);
        g.setCornerRadius(26 * d);
        g.setStroke(d, 0x26FFFFFF);
        b.setBackground(g);
        b.setElevation(12 * d);
        b.setClickable(true);

        LinearLayout topo = new LinearLayout(e);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        barraTexto = e.texto("", 15, Color.WHITE);
        barraTexto.setTypeface(e.medio);
        topo.addView(barraTexto, new LinearLayout.LayoutParams(0, -2, 1));
        TextView todos = e.texto("Todos", 13, Energia.TEXTO2);
        todos.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        todos.setBackground(e.vidro(12, 0x14FFFFFF));
        todos.setOnClickListener(v -> {
            boolean tudo = sel.size() == visiveis.size();
            sel.clear();
            if (!tudo) sel.addAll(visiveis);
            for (String p : marcas.keySet()) pintarMarca(p);
            atualizarBarra();
        });
        topo.addView(todos);
        TextView fechar = e.texto("✕", 15, Energia.TEXTO2);
        fechar.setGravity(Gravity.CENTER);
        fechar.setBackground(e.vidro(16, 0x14FFFFFF));
        fechar.setOnClickListener(v -> sair());
        LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(32 * d, 32 * d);
        fp.leftMargin = 8 * d;
        topo.addView(fechar, fp);
        b.addView(topo);

        LinearLayout acoes = new LinearLayout(e);
        String[][] ns = {{"Livre", ""}, {"Econômico", ECONOMICO}, {"Dormindo", DORMINDO}};
        for (int i = 0; i < 3; i++) {
            String letras = ns[i][1], nome = ns[i][0];
            int cor = cor(nome);
            TextView t = e.texto(nome, 14, 0xFF120B2B);
            t.setTypeface(e.medio);
            t.setGravity(Gravity.CENTER);
            t.setPadding(0, 11 * d, 0, 11 * d);
            t.setBackground(e.vidro(14, cor));
            t.setOnClickListener(v -> aplicarVarios(letras, nome));
            acoes.addView(t, e.peso(i == 0 ? 0 : 6));
        }
        b.addView(acoes, e.margem(12));

        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        lp.setMargins(14 * d, 0, 14 * d, e.baixo + 10 * d);
        e.raiz.addView(b, lp);
        barra = b;
        atualizarBarra();
        b.setTranslationY(400 * d);
        b.animate().translationY(0).setDuration(300).setInterpolator(new DecelerateInterpolator(2f)).start();
        e.rolagens[3].setPadding(0, 0, 0, e.baixo + 170 * d);
    }

    void aplicarVarios(String letras, String nome) {
        if (sel.isEmpty()) {
            Toast.makeText(e, "Escolha os apps primeiro", Toast.LENGTH_SHORT).show();
            return;
        }
        List<String> lista = new ArrayList<>(sel);
        String n = normalizar(letras);
        StringBuilder cmd = new StringBuilder();
        for (String p : lista) cmd.append("sh ").append(SCRIPT).append(" definir ").append(p).append(' ').append(n.isEmpty() ? "-" : n).append('\n');
        if (barra != null) barra.setAlpha(0.6f);
        e.fila.execute(() -> {
            String r = Sistema.root(cmd.toString());
            int ok = r.split("feito", -1).length - 1;
            e.principal.post(() -> {
                if (ok > 0) for (String p : lista) {
                    if (n.isEmpty()) escolhas.remove(p); else escolhas.put(p, n);
                    if (n.contains("f")) e.restritos.add(p); else e.restritos.remove(p);
                }
                if (ok == 0) Toast.makeText(e, "Precisa do módulo Orbe Energia no KernelSU (e root para o Energia)", Toast.LENGTH_LONG).show();
                else Toast.makeText(e, ok + (ok == 1 ? " app agora " : " apps agora ") + nome.toLowerCase(Locale.ROOT), Toast.LENGTH_SHORT).show();
                sair();
                e.mostrarPagina(3);
                e.mostrarPagina(2);
            });
        });
    }

    // ---- folha de um app (sobe de baixo) ----

    void folha(String pacote, String nome) {
        FrameLayout raiz = e.raiz;
        FrameLayout fundo = new FrameLayout(e);
        fundo.setBackgroundColor(0x99000000);
        fundo.setAlpha(0);
        ScrollView rol = new ScrollView(e);
        rol.setVerticalScrollBarEnabled(false);
        LinearLayout f = new LinearLayout(e);
        f.setOrientation(LinearLayout.VERTICAL);
        f.setPadding(22 * d, 14 * d, 22 * d, 22 * d + e.baixo);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setColor(0xFF1A1236);
        float r = 28 * d;
        g.setCornerRadii(new float[]{r, r, r, r, 0, 0, 0, 0});
        g.setStroke(d, 0x1FFFFFFF);
        f.setBackground(g);
        f.setClickable(true);
        rol.addView(f);
        FrameLayout.LayoutParams fp = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        fundo.addView(rol, fp);
        raiz.addView(fundo, new FrameLayout.LayoutParams(-1, -1));

        View alca = new View(e);
        alca.setBackground(e.vidro(3, 0x40FFFFFF));
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(40 * d, 5 * d);
        ap.gravity = Gravity.CENTER_HORIZONTAL;
        ap.bottomMargin = 16 * d;
        f.addView(alca, ap);

        LinearLayout cab = new LinearLayout(e);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        ImageView ic = new ImageView(e);
        try { ic.setImageDrawable(e.getPackageManager().getApplicationIcon(pacote)); } catch (Exception x) { }
        cab.addView(ic, new LinearLayout.LayoutParams(48 * d, 48 * d));
        LinearLayout tt = new LinearLayout(e);
        tt.setOrientation(LinearLayout.VERTICAL);
        TextView tn = e.texto(nome, 20, Color.WHITE);
        tn.setTypeface(e.negrito);
        tt.addView(tn);
        TextView tnv = e.texto("", 13, Energia.TEXTO2);
        tt.addView(tnv);
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(0, -2, 1);
        tp.leftMargin = 14 * d;
        cab.addView(tt, tp);
        f.addView(cab);

        // três níveis prontos
        LinearLayout niveis = new LinearLayout(e);
        String[][] ns = {{"Livre", ""}, {"Econômico", ECONOMICO}, {"Dormindo", DORMINDO}};
        TextView[] bt = new TextView[3];
        for (int i = 0; i < 3; i++) {
            bt[i] = e.texto(ns[i][0], 14, 0);
            bt[i].setTypeface(e.medio);
            bt[i].setGravity(Gravity.CENTER);
            bt[i].setPadding(0, 11 * d, 0, 11 * d);
            niveis.addView(bt[i], e.peso(i == 0 ? 0 : 6));
        }
        f.addView(niveis, e.margem(18));
        TextView explica = e.texto("", 13, Energia.TEXTO2);
        explica.setLineSpacing(0, 1.2f);
        explica.setPadding(2 * d, 10 * d, 0, 4 * d);
        f.addView(explica);

        TextView sep = e.rotulo("O QUE ELE PODE FAZER ESCONDIDO");
        sep.setPadding(2 * d, 18 * d, 0, 4 * d);
        f.addView(sep);
        Switch[] sw = new Switch[ITENS.length];
        boolean[] mudando = {false};
        String[] atual = {letras(pacote)};

        Runnable pintar = () -> {
            mudando[0] = true;
            String nv = nivel(atual[0]);
            tnv.setText(nv);
            tnv.setTextColor(cor(nv));
            for (int i = 0; i < 3; i++) {
                boolean sel = ns[i][1].equals(atual[0]);
                int c = cor(ns[i][0]);
                bt[i].setTextColor(sel ? 0xFF120B2B : Energia.TEXTO2);
                bt[i].setBackground(e.vidro(14, sel ? c : 0x14FFFFFF));
            }
            switch (nv) {
                case "Livre": explica.setText("Pode tudo, como qualquer app normal."); break;
                case "Econômico": explica.setText("Só roda quando aberto. Notificações importantes (push) continuam chegando."); break;
                case "Dormindo": explica.setText("Além do econômico, é fechado alguns minutos depois que a tela apaga. Não manda notificação até você abrir de novo."); break;
                default: explica.setText("Do seu jeito: escolhido item por item abaixo.");
            }
            for (int i = 0; i < ITENS.length; i++) sw[i].setChecked(ITENS[i][0].equals("s") ? atual[0].contains("s") : !atual[0].contains(ITENS[i][0]));
            mudando[0] = false;
        };
        java.util.function.Consumer<String> aplicar = novo -> {
            String antes = atual[0];
            atual[0] = normalizar(novo);
            pintar.run();
            definir(pacote, atual[0], ok -> {
                if (!ok) { atual[0] = antes; pintar.run(); }
                e.mostrarPagina(3);
            });
        };

        for (int i = 0; i < ITENS.length; i++) {
            String letra = ITENS[i][0];
            LinearLayout it = new LinearLayout(e);
            it.setGravity(Gravity.CENTER_VERTICAL);
            it.setPadding(2 * d, 12 * d, 0, 12 * d);
            LinearLayout tx = new LinearLayout(e);
            tx.setOrientation(LinearLayout.VERTICAL);
            TextView a = e.texto(ITENS[i][1], 15, Color.WHITE);
            a.setTypeface(e.medio);
            tx.addView(a);
            TextView b = e.texto(ITENS[i][2], 12, Energia.TEXTO3);
            b.setPadding(0, 2 * d, 0, 0);
            tx.addView(b);
            it.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            Switch s = new Switch(e);
            int ligado = letra.equals("s") ? Energia.ROXO : Energia.VERDE;
            s.setThumbTintList(new ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{Color.WHITE, 0xFFB8B0D0}));
            s.setTrackTintList(new ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{ligado, 0x40FFFFFF}));
            sw[i] = s;
            LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(-2, -2);
            sp.leftMargin = 12 * d;
            it.addView(s, sp);
            s.setOnCheckedChangeListener((x, marcado) -> {
                if (mudando[0]) return;
                // "Dormir" ligado = letra presente; os outros ligados = permitido (letra ausente)
                boolean bloqueia = letra.equals("s") ? marcado : !marcado;
                String l = atual[0].replace(letra, "");
                aplicar.accept(bloqueia ? l + letra : l);
            });
            it.setOnClickListener(x -> s.toggle());
            f.addView(it);
        }
        for (int i = 0; i < 3; i++) {
            String alvo = ns[i][1];
            bt[i].setOnClickListener(x -> aplicar.accept(alvo));
        }
        pintar.run();

        Runnable fechar = () -> {
            e.folhaAberta = null;
            fundo.animate().alpha(0).setDuration(180).start();
            rol.animate().translationY(rol.getHeight()).setDuration(220).withEndAction(() -> raiz.removeView(fundo)).start();
        };
        e.folhaAberta = fechar;
        fundo.setOnClickListener(x -> fechar.run());
        rol.setTranslationY(2000);
        rol.post(() -> {
            rol.setTranslationY(rol.getHeight());
            rol.animate().translationY(0).setDuration(320).setInterpolator(new DecelerateInterpolator(2f)).start();
            fundo.animate().alpha(1).setDuration(220).start();
        });
    }
}
