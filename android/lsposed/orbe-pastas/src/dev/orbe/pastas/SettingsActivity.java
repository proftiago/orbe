package dev.orbe.pastas;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;

/** Ajustes do Orbe Pastas (abre pelo ícone do app ou pelo Vector). */
public class SettingsActivity extends Activity {
    private SharedPreferences prefs;
    private LinearLayout ilhaCard, batCard, leveCard;
    private float dp;
    private View previewTile;
    private View previewEdge;
    private View previewBlur;

    private static final int BG = 0xFF000000, CARD = 0xFF141416, TEXT = 0xFFFFFFFF, DIM = 0xFF8A8A8E, ACC = 0xFFFFFFFF;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        try {
            // O Vector deixa o launcher ler este arquivo (xposedsharedprefs)
            prefs = getSharedPreferences(Prefs.FILE, Context.MODE_WORLD_READABLE);
        } catch (SecurityException e) {
            prefs = getSharedPreferences(Prefs.FILE, Context.MODE_PRIVATE);
        }
        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);

        stage = new FrameLayout(this);
        stage.setBackgroundColor(BG);
        setContentView(stage);
        stage.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets i = ins.getInsets(WindowInsets.Type.systemBars());
            insetTop = i.top;
            insetBottom = i.bottom;
            if (current != null) current.getChildAt(0).setPadding(px(18), insetTop + px(14), px(18), insetBottom + px(28));
            return WindowInsets.CONSUMED;
        });
        show("menu", false);
        if (getIntent().getBooleanExtra("pin_clock", false)) stage.post(this::pinClock);
    }

    // =============================================================== navegação
    private FrameLayout stage;
    private ScrollView current;
    private String page = "menu";
    private int insetTop, insetBottom;
    private android.window.OnBackInvokedCallback backCb;

    /** Abre uma página (menu ou uma categoria) deslizando. */
    private void show(String id, boolean forward) {
        ilhaCard = batCard = leveCard = null;
        batSummary = null;
        previewTile = previewEdge = previewBlur = null;
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(BG);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(px(18), insetTop + px(14), px(18), insetBottom + px(28));
        sv.addView(col);
        page = id;
        if (id.equals("menu")) buildMenu(col);
        else {
            col.addView(header(TITLES.get(id)));
            switch (id) {
                case "ilha": buildIlha(col); break;
                case "central": buildCentral(col); break;
                case "pastas": buildPastas(col); break;
                case "tela": buildTela(col); break;
                case "desfoque": buildDesfoque(col); break;
                case "bateria": batCard = card(); col.addView(section("Agora")); col.addView(batCard); break;
                case "apps": leveCard = card(); col.addView(leveCard); break;
                case "bloqueio": buildBloqueio(col); break;
            }
        }
        ScrollView old = current;
        current = sv;
        stage.addView(sv, new FrameLayout.LayoutParams(-1, -1));
        float w = getResources().getDisplayMetrics().widthPixels;
        if (old != null) {
            sv.setTranslationX(forward ? w * 0.35f : -w * 0.25f);
            sv.setAlpha(0f);
            sv.animate().translationX(0).alpha(1f).setDuration(380).setInterpolator(new android.view.animation.PathInterpolator(0.2f, 0.9f, 0.3f, 1f)).start();
            old.animate().translationX(forward ? -w * 0.25f : w * 0.35f).alpha(0f).setDuration(260)
                    .withEndAction(() -> stage.removeView(old)).start();
        }
        if (previewTile != null) updatePreview();
        fillIlha();
        if (batCard != null || leveCard != null || batSummary != null) new Thread(this::loadRootStuff).start();
        // voltar: da categoria para o menu
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            if (backCb != null) getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(backCb);
            backCb = null;
            if (!id.equals("menu")) {
                backCb = () -> show("menu", false);
                getOnBackInvokedDispatcher().registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, backCb);
            }
        }
    }

    @Override public void onBackPressed() {
        if (!page.equals("menu")) show("menu", false); else super.onBackPressed();
    }

    private static final java.util.Map<String, String> TITLES = new java.util.LinkedHashMap<>();
    static {
        TITLES.put("ilha", "Ilha");
        TITLES.put("central", "Central de controle");
        TITLES.put("pastas", "Pastas");
        TITLES.put("tela", "Tela inicial");
        TITLES.put("desfoque", "Desfoque");
        TITLES.put("bateria", "Bateria");
        TITLES.put("apps", "Apps em segundo plano");
        TITLES.put("bloqueio", "Bloqueio de anúncios");
    }

    private TextView batSummary;

    private void buildMenu(LinearLayout col) {
        col.addView(text("Orbe Configuration", 32, TEXT, true));
        TextView sub = text("Tudo do Orbe no celular", 14, DIM, false);
        sub.setPadding(0, px(2), 0, px(18));
        col.addView(sub);
        LinearLayout g1 = card();
        g1.addView(menuRow("ilha", "◎", 0xFFFF9F0A, "Estilo, tamanho e o que aparece"));
        g1.addView(divider());
        g1.addView(menuRow("central", "▦", 0xFF0A84FF, "Blocos de vidro estilo ColorOS 17"));
        col.addView(g1);
        col.addView(spacer());
        LinearLayout g2 = card();
        g2.addView(menuRow("pastas", "▣", 0xFF30D158, "Vidro, nome e pasta em tela cheia"));
        g2.addView(divider());
        g2.addView(menuRow("tela", "▭", 0xFF5E5CE6, "Dock de vidro, relógio e animações"));
        g2.addView(divider());
        g2.addView(menuRow("desfoque", "◐", 0xFF64D2FF, "Força do desfoque do sistema"));
        col.addView(g2);
        col.addView(spacer());
        LinearLayout g3 = card();
        View bat = menuRow("bateria", "⚡", 0xFF34C759, "Temperatura e uso da tela");
        batSummary = (TextView) ((LinearLayout) ((LinearLayout) bat).getChildAt(1)).getChildAt(1);
        g3.addView(bat);
        g3.addView(divider());
        g3.addView(menuRow("apps", "❚❚", 0xFFFF453A, "Segurar apps pesados"));
        g3.addView(divider());
        g3.addView(menuRow("bloqueio", "⛨", 0xFFBF5AF2, "Anúncios e rastreadores"));
        col.addView(g3);
    }

    private View menuRow(String id, String glyph, int color, String hint) {
        LinearLayout v = new LinearLayout(this);
        v.setGravity(Gravity.CENTER_VERTICAL);
        v.setPadding(px(14), px(12), px(14), px(12));
        TextView ic = text(glyph, 17, 0xFFFFFFFF, true);
        ic.setGravity(Gravity.CENTER);
        GradientDrawable d = new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(px(10));
        ic.setBackground(d);
        v.addView(ic, new LinearLayout.LayoutParams(px(34), px(34)));
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.addView(text(TITLES.get(id), 16, TEXT, false));
        t.addView(text(hint, 12.5f, DIM, false));
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
        tl.leftMargin = px(14);
        v.addView(t, tl);
        v.addView(text("›", 22, 0xFF5A5A5F, false));
        v.setOnClickListener(x -> show(id, true));
        return v;
    }

    private View header(String title) {
        LinearLayout h = new LinearLayout(this);
        h.setGravity(Gravity.CENTER_VERTICAL);
        h.setPadding(0, 0, 0, px(6));
        TextView back = text("‹", 30, TEXT, false);
        back.setPadding(px(4), 0, px(14), px(4));
        back.setOnClickListener(x -> show("menu", false));
        h.addView(back);
        h.addView(text(title, 26, TEXT, true));
        return h;
    }

    private View spacer() {
        View v = new View(this);
        v.setLayoutParams(new LinearLayout.LayoutParams(-1, px(14)));
        return v;
    }

    // ============================================================== páginas
    private void buildIlha(LinearLayout col) {
        ilhaCard = card();
        col.addView(ilhaCard);
        col.addView(section("Aparência"));
        LinearLayout c7 = card();
        c7.addView(styleChooser());
        c7.addView(divider());
        c7.addView(slider("Largura com algo rolando", "Pílula de música, carregador, chamada e timer (avisos e cartões ficam no tamanho normal)", "ilha_compact_w", 236, 110, 260, " dp"));
        c7.addView(divider());
        c7.addView(slider("Posição vertical", "Acerte para a ilha ficar centrada na câmera (negativo = sobe)", "ilha_offset_y", 0, -30, 30, " dp"));
        col.addView(c7);
        col.addView(section("O que aparece"));
        LinearLayout c8 = card();
        c8.addView(toggle("Música", "Capa e barrinhas enquanto toca; toque para os controles", "ilha_media", true));
        c8.addView(divider());
        c8.addView(toggle("Mensagens e avisos", "As notificações passam pela ilha", "ilha_banners", true));
        c8.addView(divider());
        c8.addView(toggle("Carregador", "Animação ao ligar o cabo e aviso de bateria fraca", "ilha_charge", true));
        c8.addView(divider());
        c8.addView(toggle("Chamadas", "Ligação em andamento com o tempo", "ilha_calls", true));
        c8.addView(divider());
        c8.addView(toggle("Timers", "Contagem do timer do Relógio", "ilha_timers", true));
        col.addView(c8);
        col.addView(section("Eventos do sistema"));
        LinearLayout c10 = card();
        c10.addView(toggle("Modo de toque", "Som, vibrar ou silencioso ao trocar", "ilha_ev_som", true));
        c10.addView(divider());
        c10.addView(toggle("Fones", "Fone Bluetooth conectado (com a bateria) e fone com fio", "ilha_ev_fones", true));
        c10.addView(divider());
        c10.addView(toggle("Lanterna", "Fica na ilha enquanto ligada; toque para desligar", "ilha_ev_lanterna", true));
        c10.addView(divider());
        c10.addView(toggle("Cronômetro e gravações", "Cronômetro, gravação de tela e gravador de voz com o tempo", "ilha_ev_cronometro", true));
        c10.addView(divider());
        c10.addView(toggle("Desbloqueio", "Cadeado abrindo ao desbloquear", "ilha_ev_desbloqueio", true));
        c10.addView(divider());
        c10.addView(toggle("Alarme", "Horário do próximo alarme ao programar", "ilha_ev_alarme", true));
        c10.addView(divider());
        c10.addView(toggle("Conexões", "Roteador, VPN e modo avião", "ilha_ev_rede", true));
        c10.addView(divider());
        c10.addView(toggle("Carga completa", "Aviso quando a bateria chega a 100% no carregador", "ilha_ev_bateria", true));
        col.addView(c10);
        if (checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) != android.content.pm.PackageManager.PERMISSION_GRANTED
                || checkSelfPermission(android.Manifest.permission.ACCESS_COARSE_LOCATION) != android.content.pm.PackageManager.PERMISSION_GRANTED)
            requestPermissions(new String[]{android.Manifest.permission.BLUETOOTH_CONNECT, android.Manifest.permission.ACCESS_COARSE_LOCATION}, 7);
        col.addView(section("Testar"));
        LinearLayout tests = new LinearLayout(this);
        tests.addView(chip("Aviso", () -> ilhaTest("aviso")), new LinearLayout.LayoutParams(0, -2, 1f));
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
        tl.leftMargin = px(8);
        tests.addView(chip("Carregador", () -> ilhaTest("carregador")), tl);
        col.addView(tests);
        LinearLayout tests2 = new LinearLayout(this);
        tests2.setPadding(0, px(8), 0, 0);
        tests2.addView(chip("Fone", () -> ilhaTest("fone")), new LinearLayout.LayoutParams(0, -2, 1f));
        LinearLayout.LayoutParams tl2 = new LinearLayout.LayoutParams(0, -2, 1f);
        tl2.leftMargin = px(8);
        tests2.addView(chip("Silencioso", () -> ilhaTest("som")), tl2);
        LinearLayout.LayoutParams tl3 = new LinearLayout.LayoutParams(0, -2, 1f);
        tl3.leftMargin = px(8);
        tests2.addView(chip("Alarme", () -> ilhaTest("alarme")), tl3);
        col.addView(tests2);
    }

    private void buildCentral(LinearLayout col) {
        LinearLayout c9 = card();
        c9.addView(toggle("Blocos de vidro", "Blocos, cartão de música e barras translúcidos (no Vector, marque também a Interface do sistema)", "qs_glass", true));
        c9.addView(divider());
        c9.addView(slider("Transparência", "Menos = mais vidro", "qs_glass_opacity", 38, 15, 80, "%"));
        c9.addView(divider());
        c9.addView(toggle("Vidro claro", "Branco fosco, como no iOS 26 (desligado: vidro escuro)", "qs_tone_light", true));
        c9.addView(divider());
        c9.addView(toggle("Widgets na tela de bloqueio", "Clima, bateria e próximo alarme acima do relógio (reinicie a interface para aplicar)", "ls_widgets", true));
        c9.addView(divider());
        c9.addView(slider("Altura dos widgets", "Ajuste fino da posição (positivo = desce)", "ls_widgets_y", 0, -20, 80, " dp"));
        c9.addView(divider());
        c9.addView(toggle("Menu de desligar estilo iPhone", "Segurar o botão de ligar abre \"deslize para desligar\" (reinicie a interface para aplicar)", "power_ios", true));
        c9.addView(divider());
        c9.addView(toggle("Painel de volume Orbe", "Cápsula de vidro estilo ColorOS nos botões de volume (usa o serviço da Ilha)", "orbe_volume", true));
        c9.addView(divider());
        c9.addView(toggle("Borda de vidro", "Contorno claro e fino em cada bloco", "qs_glass_edge", true));
        c9.addView(divider());
        c9.addView(toggle("Player estilo iPhone", "Tocar no cartão de música abre o player do Orbe (capa grande, progresso e volume)", "qs_player", true));
        c9.addView(divider());
        c9.addView(toggle("Notificações de vidro", "Cartões de notificação translúcidos e desfocados", "notif_glass", true));
        col.addView(c9);
        col.addView(spacer());
        col.addView(chip("Aplicar agora (reinicia a interface do sistema)", () -> new Thread(() -> {
            String r = Root.run("killall com.android.systemui");
            if (r == null) runOnUiThread(() -> android.widget.Toast.makeText(this,
                    "Libere o root para o Orbe Configuration no KernelSU", android.widget.Toast.LENGTH_LONG).show());
        }).start()));
    }

    private void buildPastas(LinearLayout col) {
        col.addView(preview());
        col.addView(section("Pasta fechada"));
        LinearLayout c1 = card();
        c1.addView(slider("Cor sobre o vidro", "menos = mais transparente", Prefs.GLASS_OPACITY, Prefs.D_GLASS_OPACITY, 0, 100, "%"));
        c1.addView(divider());
        c1.addView(tones());
        c1.addView(divider());
        c1.addView(toggle("Borda de vidro", "Contorno claro e fino, como a beirada do vidro", Prefs.GLASS_EDGE, Prefs.D_GLASS_EDGE));
        c1.addView(divider());
        c1.addView(toggle("Nome embaixo da pasta", "O nome sempre aparece em cima quando a pasta abre", Prefs.SHOW_LABEL, Prefs.D_SHOW_LABEL));
        col.addView(c1);
        col.addView(section("Pasta aberta"));
        LinearLayout c2 = card();
        c2.addView(slider("Desfoque do fundo", "Com a pasta aberta em tela cheia", Prefs.OPEN_BLUR, Prefs.D_OPEN_BLUR, 10, 60, ""));
        col.addView(c2);
        col.addView(note("As mudanças aparecem quando você volta para a tela inicial."));
    }

    private void buildTela(LinearLayout col) {
        col.addView(section("Dock"));
        LinearLayout c3 = card();
        c3.addView(toggle("Dock de vidro", "Barra de vidro atrás dos apps de baixo", Prefs.DOCK_GLASS, Prefs.D_DOCK_GLASS));
        c3.addView(divider());
        c3.addView(toggle("Vidro fosco claro", "Desligado: o dock usa o mesmo tom e cor das pastas", Prefs.DOCK_FROST, Prefs.D_DOCK_FROST));
        col.addView(c3);
        col.addView(section("Widget"));
        LinearLayout c6 = card();
        View pin = info("Adicionar o Relógio Orbe", "Hora e data no estilo do Orbe, na tela inicial");
        pin.setOnClickListener(x -> pinClock());
        c6.addView(pin);
        col.addView(c6);
        col.addView(section("Animações"));
        LinearLayout c5 = card();
        c5.addView(toggle("Abrir apps com mola", "A janela do app cresce do ícone com um leve balanço", Prefs.SPRING_OPEN, Prefs.D_SPRING_OPEN));
        col.addView(c5);
        col.addView(note("As mudanças aparecem quando você volta para a tela inicial."));
    }

    private void buildDesfoque(LinearLayout col) {
        LinearLayout c2 = card();
        c2.addView(slider("Força do desfoque", "Do Axion: vale para pastas, dock e gaveta de apps", Prefs.BLUR_PCT, Prefs.D_BLUR_PCT, 20, 100, "%"));
        col.addView(c2);
    }

    private void buildBloqueio(LinearLayout col) {
        LinearLayout c8 = card();
        String dns = android.provider.Settings.Global.getString(getContentResolver(), "private_dns_specifier");
        boolean blk = "hostname".equals(android.provider.Settings.Global.getString(getContentResolver(), "private_dns_mode"))
                && "dns.adguard-dns.com".equals(dns);
        c8.addView(info(blk ? "Ativo" : "Desligado", blk ? "Anúncios e rastreadores bloqueados pelo DNS da AdGuard"
                : "Instale o módulo Orbe Bloqueio no KernelSU para ligar"));
        col.addView(c8);
    }

    private TextView note(String s) {
        TextView t = text(s, 13, DIM, false);
        t.setGravity(Gravity.CENTER);
        t.setPadding(px(8), px(18), px(8), 0);
        return t;
    }

    @Override protected void onResume() {
        super.onResume();
        if (stage != null) fillIlha();
        if (batCard != null || leveCard != null || batSummary != null) new Thread(this::loadRootStuff).start();
    }

    // ---------------------------------------------------------------- ilha
    private void fillIlha() {
        if (ilhaCard == null) return;
        ilhaCard.removeAllViews();
        boolean a11y = has(android.provider.Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, "dev.orbe.ilha.IslandService");
        boolean notif = has("enabled_notification_listeners", "dev.orbe.ilha.NotifService");
        View a = info(a11y ? "Ilha ligada" : "Ligar a ilha", "Acessibilidade › Orbe Ilha (desenha em cima da barra de status)");
        a.setOnClickListener(x -> startActivity(new android.content.Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)));
        ilhaCard.addView(a);
        ilhaCard.addView(divider());
        View n = info(notif ? "Lendo notificações" : "Permitir notificações", "Para música, chamadas, timers e mensagens");
        n.setOnClickListener(x -> startActivity(new android.content.Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
        ilhaCard.addView(n);
    }

    private boolean has(String key, String cls) {
        String v = android.provider.Settings.Secure.getString(getContentResolver(), key);
        return v != null && v.contains(cls);
    }

    private void ilhaTest(String what) {
        sendBroadcast(new android.content.Intent("dev.orbe.ilha.TESTE").setPackage(getPackageName()).putExtra("o", what));
        moveTaskToBack(true);
    }

    // ------------------------------------------------- módulos (root)
    private void loadRootStuff() {
        String st = (batCard != null || batSummary != null) ? Root.run("cat /data/adb/orbe-bateria/state.json") : null;
        String leve = leveCard != null ? Root.run("test -f /data/adb/modules/orbe-leve/leve.sh && cat /data/adb/orbe-leve/apps 2>/dev/null; echo") : null;
        String heavy = leve != null ? Root.run("sh /data/adb/modules/orbe-leve/leve.sh pesados") : null;
        runOnUiThread(() -> {
            if (batCard != null) fillBattery(st);
            if (leveCard != null) fillLeve(leve, heavy);
            if (batSummary != null && st != null) {
                try {
                    org.json.JSONObject o = new org.json.JSONObject(st);
                    int t = o.getInt("temp");
                    batSummary.setText(o.getInt("capacity") + "% · " + (t / 10) + "," + (t % 10) + " °C");
                } catch (Exception ignored) { }
            }
        });
    }

    private void fillBattery(String json) {
        batCard.removeAllViews();
        if (json == null) {
            batCard.addView(info("Sem acesso", "No KernelSU › Superusuário, libere o root para o Orbe Configuration (e instale o módulo Orbe Bateria)"));
            return;
        }
        try {
            org.json.JSONObject o = new org.json.JSONObject(json);
            int t = o.getInt("temp");
            boolean ch = "charging".equals(o.optString("state"));
            batCard.addView(info(o.getInt("capacity") + "%  ·  " + (t / 10) + "," + (t % 10) + " °C",
                    ch ? "Carregando · os contadores recomeçam ao tirar da tomada" : "Desde que saiu da tomada"));
            if (!ch) {
                batCard.addView(divider());
                batCard.addView(info("Tela ligada  " + hm(o.getInt("on_s")) + "  ·  " + p10(o.getInt("on_p10")),
                        rate(o.getInt("on_p10"), o.getInt("on_s"))));
                batCard.addView(divider());
                batCard.addView(info("Tela desligada  " + hm(o.getInt("off_s")) + "  ·  " + p10(o.getInt("off_p10")),
                        rate(o.getInt("off_p10"), o.getInt("off_s"))));
            }
        } catch (Exception e) {
            batCard.addView(info("Medindo…", "Volte em um minuto"));
        }
    }

    private static String hm(int s) { return (s / 3600) + "h" + String.format("%02d", s % 3600 / 60); }
    private static String p10(int v) { return (v / 10) + "," + (v % 10) + "%"; }
    private static String rate(int p10, int s) {
        if (s < 600) return "medindo…";
        double r = p10 / 10.0 / (s / 3600.0);
        return String.format(java.util.Locale.forLanguageTag("pt-BR"), "%.1f%% por hora", r);
    }

    private final java.util.Set<String> held = new java.util.HashSet<>();

    private void fillLeve(String list, String heavyJson) {
        leveCard.removeAllViews();
        if (list == null) {
            leveCard.addView(info("Sem acesso", "Libere o root para o Orbe Configuration e instale o módulo Orbe Leve"));
            return;
        }
        held.clear();
        for (String l : list.split("\n")) if (!l.trim().isEmpty()) held.add(l.trim());
        leveCard.addView(info("Segurar apps pesados", "Apps ligados aqui só rodam quando você abre. Notificações importantes continuam chegando."));
        try {
            org.json.JSONArray a = new org.json.JSONArray(heavyJson == null ? "[]" : heavyJson.trim());
            java.util.List<org.json.JSONObject> l = new java.util.ArrayList<>();
            for (int i = 0; i < a.length(); i++) l.add(a.getJSONObject(i));
            l.sort((x, y) -> y.optInt("s") - x.optInt("s"));
            for (int i = 0; i < Math.min(5, l.size()); i++) {
                leveCard.addView(divider());
                leveCard.addView(appRow(l.get(i).getString("p"), l.get(i).getInt("s") + " s de CPU agora"));
            }
        } catch (Exception ignored) { }
        leveCard.addView(divider());
        View all = info("Escolher entre todos os apps…", held.size() + " segurado(s)");
        all.setOnClickListener(x -> pickApps());
        leveCard.addView(all);
    }

    private View appRow(String pkg, String hint) {
        android.content.pm.PackageManager pm = getPackageManager();
        String label = pkg;
        android.graphics.drawable.Drawable icon = null;
        try {
            android.content.pm.ApplicationInfo ai = pm.getApplicationInfo(pkg, 0);
            label = pm.getApplicationLabel(ai).toString();
            icon = pm.getApplicationIcon(ai);
        } catch (Exception ignored) { }
        LinearLayout v = new LinearLayout(this);
        v.setGravity(Gravity.CENTER_VERTICAL);
        v.setPadding(px(16), px(10), px(12), px(10));
        android.widget.ImageView iv = new android.widget.ImageView(this);
        if (icon != null) iv.setImageDrawable(icon);
        v.addView(iv, new LinearLayout.LayoutParams(px(36), px(36)));
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.addView(text(label, 15, TEXT, false));
        if (hint != null) t.addView(text(hint, 12, DIM, false));
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
        tl.leftMargin = px(12);
        v.addView(t, tl);
        Switch sw = new Switch(this);
        sw.setChecked(held.contains(pkg));
        sw.setOnCheckedChangeListener((b, on) -> new Thread(() -> {
            Root.run("sh /data/adb/modules/orbe-leve/leve.sh " + (on ? "ligar " : "soltar ") + pkg);
            if (on) held.add(pkg); else held.remove(pkg);
        }).start());
        v.addView(sw);
        return v;
    }

    private void pickApps() {
        android.content.pm.PackageManager pm = getPackageManager();
        java.util.List<android.content.pm.ApplicationInfo> apps = new java.util.ArrayList<>();
        for (android.content.pm.ApplicationInfo ai : pm.getInstalledApplications(0)) {
            if ((ai.flags & android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0) continue;
            if (ai.packageName.equals(getPackageName())) continue;
            apps.add(ai);
        }
        apps.sort((a, b) -> pm.getApplicationLabel(a).toString().compareToIgnoreCase(pm.getApplicationLabel(b).toString()));
        LinearLayout list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        for (android.content.pm.ApplicationInfo ai : apps) list.addView(appRow(ai.packageName, null));
        ScrollView sv = new ScrollView(this);
        sv.addView(list);
        new android.app.AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle("Segurar em segundo plano")
                .setView(sv)
                .setPositiveButton("Pronto", (d, w) -> show("apps", false))
                .show();
    }

    private View info(String title, String hint) {
        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(px(16), px(14), px(16), px(14));
        v.addView(text(title, 16, TEXT, false));
        TextView h = text(hint, 12.5f, DIM, false);
        h.setPadding(0, px(2), 0, 0);
        v.addView(h);
        return v;
    }

    private TextView chip(String label, Runnable r) {
        TextView c = text(label, 14, TEXT, true);
        c.setGravity(Gravity.CENTER);
        c.setPadding(px(10), px(11), px(10), px(11));
        GradientDrawable d = new GradientDrawable();
        d.setCornerRadius(px(20));
        d.setColor(0xFF2C2C2E);
        c.setBackground(d);
        c.setOnClickListener(x -> r.run());
        return c;
    }

    private void pinClock() {
        android.appwidget.AppWidgetManager m = android.appwidget.AppWidgetManager.getInstance(this);
        if (m.isRequestPinAppWidgetSupported()) {
            m.requestPinAppWidget(new android.content.ComponentName(this, ClockWidget.class), null, null);
        } else {
            android.widget.Toast.makeText(this, "Segure na tela inicial › Widgets › Orbe", android.widget.Toast.LENGTH_LONG).show();
        }
    }

    @Override
    protected void onNewIntent(android.content.Intent i) {
        super.onNewIntent(i);
        if (i.getBooleanExtra("pin_clock", false)) pinClock();
    }

    // ----------------------------------------------------------------- prévia
    private View preview() {
        FrameLayout f = new FrameLayout(this);
        GradientDrawable clip = new GradientDrawable();
        clip.setCornerRadius(px(26));
        f.setBackground(clip);
        f.setClipToOutline(true);

        // "papel de parede" colorido, desfocado atrás da pasta
        previewBlur = new View(this);
        GradientDrawable wall = new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[]{0xFF1E3A8A, 0xFFEA580C, 0xFFF59E0B, 0xFF0F766E});
        previewBlur.setBackground(wall);
        f.addView(previewBlur, new FrameLayout.LayoutParams(-1, -1));

        // a pasta: vidro + borda + 4 "ícones"
        int size = px(132);
        FrameLayout tile = new FrameLayout(this);
        previewTile = new View(this);
        tile.addView(previewTile, new FrameLayout.LayoutParams(-1, -1));
        previewEdge = new View(this);
        tile.addView(previewEdge, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout grid = new LinearLayout(this);
        grid.setOrientation(LinearLayout.VERTICAL);
        grid.setGravity(Gravity.CENTER);
        for (int r = 0; r < 2; r++) {
            LinearLayout row = new LinearLayout(this);
            row.setGravity(Gravity.CENTER);
            for (int c = 0; c < 2; c++) {
                View ic = new View(this);
                GradientDrawable d = new GradientDrawable();
                d.setColor(new int[]{0xFF34C759, 0xFF0A84FF, 0xFFFF375F, 0xFFFFD60A}[r * 2 + c]);
                d.setCornerRadius(px(12));
                ic.setBackground(d);
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(px(42), px(42));
                lp.setMargins(px(6), px(6), px(6), px(6));
                row.addView(ic, lp);
            }
            grid.addView(row);
        }
        tile.addView(grid, new FrameLayout.LayoutParams(-1, -1));
        f.addView(tile, new FrameLayout.LayoutParams(size, size, Gravity.CENTER));

        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, px(210));
        lp.bottomMargin = px(8);
        f.setLayoutParams(lp);
        return f;
    }

    private void updatePreview() {
        if (previewTile == null || previewEdge == null || previewBlur == null) return;
        int alpha = Math.round(prefs.getInt(Prefs.GLASS_OPACITY, Prefs.D_GLASS_OPACITY) * 2.55f);
        String tone = prefs.getString(Prefs.GLASS_TONE, Prefs.D_GLASS_TONE);
        int base = "light".equals(tone) ? 0xFFFFFF : "dark".equals(tone) ? 0x000000 : 0x1C1C1E;
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(px(30));
        g.setColor((alpha << 24) | base);
        previewTile.setBackground(g);

        GradientDrawable e = new GradientDrawable();
        e.setCornerRadius(px(30));
        e.setColor(Color.TRANSPARENT);
        if (prefs.getBoolean(Prefs.GLASS_EDGE, Prefs.D_GLASS_EDGE)) e.setStroke(Math.max(1, Math.round(1.1f * dp)), 0x38FFFFFF);
        previewEdge.setBackground(e);

        // a prévia mostra o fundo desfocado de leve, só para dar a ideia
        float r = prefs.getInt(Prefs.BLUR_PCT, Prefs.D_BLUR_PCT) * 0.6f * dp;
        previewBlur.setRenderEffect(RenderEffect.createBlurEffect(r, r, Shader.TileMode.MIRROR));
    }

    // ------------------------------------------------------------- controles
    private View slider(String title, String hint, String key, int def, int min, int max, String unit) {
        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(px(16), px(14), px(16), px(10));
        LinearLayout head = new LinearLayout(this);
        TextView t = text(title, 16, TEXT, false);
        head.addView(t, new LinearLayout.LayoutParams(0, -2, 1f));
        TextView val = text("", 15, DIM, false);
        head.addView(val);
        v.addView(head);
        TextView hd = text(hint, 12.5f, DIM, false);
        v.addView(hd);
        SeekBar sb = new SeekBar(this);
        sb.setMin(min);
        sb.setMax(max);
        int cur = prefs.getInt(key, def);
        sb.setProgress(cur);
        val.setText(cur + unit);
        sb.getProgressDrawable().setTint(ACC);
        sb.getThumb().setTint(ACC);
        sb.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int p, boolean u) {
                val.setText(p + unit);
                prefs.edit().putInt(key, p).apply();
                updatePreview();
            }
            @Override public void onStartTrackingTouch(SeekBar s) { }
            @Override public void onStopTrackingTouch(SeekBar s) {
                if (key.startsWith("ilha_")) sendBroadcast(new android.content.Intent("dev.orbe.ilha.TESTE")
                        .setPackage(getPackageName()).putExtra("o", "carregador"));
            }
        });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = px(6);
        v.addView(sb, lp);
        return v;
    }

    private View toggle(String title, String hint, String key, boolean def) {
        LinearLayout v = new LinearLayout(this);
        v.setGravity(Gravity.CENTER_VERTICAL);
        v.setPadding(px(16), px(14), px(12), px(14));
        LinearLayout txt = new LinearLayout(this);
        txt.setOrientation(LinearLayout.VERTICAL);
        txt.addView(text(title, 16, TEXT, false));
        txt.addView(text(hint, 12.5f, DIM, false));
        v.addView(txt, new LinearLayout.LayoutParams(0, -2, 1f));
        Switch sw = new Switch(this);
        sw.setChecked(prefs.getBoolean(key, def));
        sw.setOnCheckedChangeListener((b, on) -> {
            prefs.edit().putBoolean(key, on).apply();
            if (key.equals("qs_tone_light")) prefs.edit().putString("qs_tone", on ? "claro" : "escuro").apply();
            updatePreview();
        });
        v.addView(sw);
        v.setOnClickListener(x -> sw.toggle());
        return v;
    }

    private View tones() {
        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(px(16), px(14), px(16), px(14));
        v.addView(text("Tom do vidro", 16, TEXT, false));
        LinearLayout row = new LinearLayout(this);
        row.setPadding(0, px(10), 0, 0);
        String[][] opts = {{"auto", "Automático"}, {"dark", "Escuro"}, {"light", "Claro"}};
        TextView[] chips = new TextView[opts.length];
        for (int i = 0; i < opts.length; i++) {
            String id = opts[i][0];
            TextView c = text(opts[i][1], 14, TEXT, true);
            c.setGravity(Gravity.CENTER);
            c.setPadding(px(14), px(9), px(14), px(9));
            chips[i] = c;
            c.setOnClickListener(x -> {
                prefs.edit().putString(Prefs.GLASS_TONE, id).apply();
                paintChips(chips, opts);
                updatePreview();
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i > 0) lp.leftMargin = px(8);
            row.addView(c, lp);
        }
        paintChips(chips, opts);
        v.addView(row);
        return v;
    }

    /** Estilo da ilha: iPhone (topo, preta) ou ColorOS 17 (embaixo, vidro). */
    private View styleChooser() {
        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(px(16), px(14), px(16), px(14));
        v.addView(text("Estilo da ilha", 16, TEXT, false));
        v.addView(text("iPhone: preta e sólida · ColorOS 17: vidro desfocado e fluido (as duas em volta da câmera)", 12.5f, DIM, false));
        LinearLayout row = new LinearLayout(this);
        row.setPadding(0, px(10), 0, 0);
        String[][] opts = {{"iphone", "iPhone"}, {"coloros", "ColorOS 17"}};
        TextView[] chips = new TextView[2];
        for (int i = 0; i < 2; i++) {
            String id = opts[i][0];
            TextView c = text(opts[i][1], 14, TEXT, true);
            c.setGravity(Gravity.CENTER);
            c.setPadding(px(14), px(9), px(14), px(9));
            chips[i] = c;
            c.setOnClickListener(x -> {
                prefs.edit().putString("ilha_style", id).apply();
                paintStyle(chips, opts);
                sendBroadcast(new android.content.Intent("dev.orbe.ilha.TESTE").setPackage(getPackageName()).putExtra("o", "carregador"));
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1f);
            if (i > 0) lp.leftMargin = px(8);
            row.addView(c, lp);
        }
        paintStyle(chips, opts);
        v.addView(row);
        return v;
    }

    private void paintStyle(TextView[] chips, String[][] opts) {
        String cur = prefs.getString("ilha_style", "iphone");
        for (int i = 0; i < chips.length; i++) {
            boolean on = opts[i][0].equals(cur);
            GradientDrawable d = new GradientDrawable();
            d.setCornerRadius(px(20));
            d.setColor(on ? ACC : 0xFF2C2C2E);
            chips[i].setBackground(d);
            chips[i].setTextColor(on ? 0xFF000000 : TEXT);
        }
    }

    private void paintChips(TextView[] chips, String[][] opts) {
        String cur = prefs.getString(Prefs.GLASS_TONE, Prefs.D_GLASS_TONE);
        for (int i = 0; i < chips.length; i++) {
            boolean on = opts[i][0].equals(cur);
            GradientDrawable d = new GradientDrawable();
            d.setCornerRadius(px(20));
            d.setColor(on ? ACC : 0xFF2C2C2E);
            chips[i].setBackground(d);
            chips[i].setTextColor(on ? 0xFF000000 : TEXT);
        }
    }

    private View section(String s) {
        TextView t = text(s.toUpperCase(), 12.5f, DIM, true);
        t.setLetterSpacing(0.06f);
        t.setPadding(px(6), px(22), 0, px(8));
        return t;
    }

    private LinearLayout card() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable d = new GradientDrawable();
        d.setColor(CARD);
        d.setCornerRadius(px(22));
        c.setBackground(d);
        return c;
    }

    private View divider() {
        View v = new View(this);
        v.setBackgroundColor(0xFF232326);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, Math.max(1, px(1) / 2));
        lp.leftMargin = px(16);
        v.setLayoutParams(lp);
        return v;
    }

    private TextView text(String s, float sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
        return t;
    }

    private int px(float v) { return Math.round(v * dp); }
}
