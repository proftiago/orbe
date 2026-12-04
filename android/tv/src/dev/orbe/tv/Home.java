package dev.orbe.tv;

import android.animation.ArgbEvaluator;
import android.animation.ValueAnimator;
import android.app.Activity;
import android.app.AlertDialog;
import android.app.usage.UsageStats;
import android.app.usage.UsageStatsManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.media.tv.TvContract;
import android.media.tv.TvInputInfo;
import android.media.tv.TvInputManager;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.widget.FrameLayout;
import android.widget.GridLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

// Orbe TV — tela inicial estilo "Cinema" para a Philco (Google TV, 1 GB de RAM).
// Tudo é desenhado numa tela virtual de 1280×720 (px(v) converte para a tela real).
//
// Navegação: abas no alto → fileira "Seus apps" → fileira "Entradas e TV".
// O app em foco vira o destaque (nome grande + arte desfocada ao fundo).
public class Home extends Activity {
    static final int GOLD = 0xFFF3D58C, BG = 0xFF07080D, SOFT = 0xFFC3C7D3, DIM = 0xFFA8ADBD, FAINT = 0xFF7D8293;
    static final Set<String> IPTV = new HashSet<>(Arrays.asList(
        "app.play2peer.start.android", "com.cinevolutitv.cinevolutitviptvbox1"));
    static final Set<String> STREAMING = new HashSet<>(Arrays.asList(
        "com.globo.globotv", "com.wbd.stream", "com.disney.disneyplus", "com.netflix.ninja", "com.amazon.amazonvideo.livingroom",
        "com.google.android.youtube.tv", "tv.pluto.android", "com.google.android.videos"));
    // apps que não entram na fileira principal (continuam em "Todos os apps")
    static final Set<String> FORA = new HashSet<>(Arrays.asList(
        "dev.orbe.tv", "com.android.tv.settings", "com.spocky.projengmenu", "com.mediatek.wwtv.tvcenter", "com.tianci.localmedia"));
    static final String[] ABAS = { "Início", "IPTV", "Streaming", "Entradas" };
    static final String TODOS = "#todos", ANTENA = "com.mediatek.wwtv.tvcenter";
    static final int CW = 232, CH = 130, GAP = 22, X0 = 72; // cartão e margens
    static final int Y_FILA1 = 470, Y_FILA2 = 680, SUBIDA = 236;

    float k;
    SharedPreferences prefs;
    Handler h = new Handler(Looper.getMainLooper());
    Typeface serif, sans, sansBold;

    FrameLayout raiz, todos, conteudo;
    ImageView arteA, arteB, papel;
    View veu;
    long papelData = -1;
    boolean arteAVez = true;
    View brilho, esq, baixo;
    TextView relogio, data, clima, kicker, titulo, sub, rotulo1, rotulo2, dica;
    LinearLayout fila1, fila2, abas, hero;
    HorizontalScrollView rol1, rol2;
    int corAtual = 0xFF3B1420, aba = 0;
    boolean naFila2;
    Item emFoco;
    final List<Item> apps = new ArrayList<>();

    static class Item {
        String pkg, nome, entrada; Intent intent; Drawable banner, icone; int cor;
    }

    int px(float v) { return Math.round(v * k); }

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        k = getResources().getDisplayMetrics().widthPixels / 1280f;
        prefs = getSharedPreferences("orbe", MODE_PRIVATE);
        serif = Typeface.create("serif", Typeface.BOLD);
        sans = Typeface.create("sans-serif", Typeface.NORMAL);
        sansBold = Typeface.create("sans-serif", Typeface.BOLD);
        montar();
        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_PACKAGE_ADDED); f.addAction(Intent.ACTION_PACKAGE_REMOVED); f.addAction(Intent.ACTION_PACKAGE_CHANGED);
        f.addDataScheme("package");
        registerReceiver(pacotes, f);
    }

    final BroadcastReceiver pacotes = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { h.postDelayed(() -> { carregarApps(); preencher(); }, 500); }
    };

    @Override protected void onDestroy() { super.onDestroy(); unregisterReceiver(pacotes); h.removeCallbacksAndMessages(null); }

    @Override protected void onResume() {
        super.onResume();
        tic();
        if (todos != null) { raiz.removeView(todos); todos = null; }
        if (aba != 0) { aba = 0; estiloAbas(); preencher(); }
        // começa com o último app usado em foco (o destaque acompanha o foco)
        Item it = acha(ultimoApp());
        int i = daAba().indexOf(it);
        focar(fila1, Math.max(0, i));
    }

    @Override public void onBackPressed() {
        if (todos != null) { raiz.removeView(todos); todos = null; focar(fila1, 0); return; }
        if (naFila2) focar(fila1, 0);
    }

    // ------------------------------------------------------------------ peças
    TextView texto(String s, float tam, int cor, Typeface tf) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextColor(cor); t.setTypeface(tf);
        t.setTextSize(TypedValue.COMPLEX_UNIT_PX, px(tam));
        t.setIncludeFontPadding(false);
        return t;
    }

    FrameLayout.LayoutParams em(int x, int y, int w, int hgt) {
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(w < 0 ? w : px(w), hgt < 0 ? hgt : px(hgt));
        lp.leftMargin = px(x); lp.topMargin = px(y);
        return lp;
    }

    ImageView arte() {
        ImageView v = new ImageView(this);
        v.setScaleType(ImageView.ScaleType.FIT_XY);
        v.setAlpha(0f);
        return v;
    }

    // ------------------------------------------------------------------ layout
    void montar() {
        raiz = new FrameLayout(this);
        raiz.setBackgroundColor(BG);
        setContentView(raiz);

        // papel de parede (o mesmo do PC, já desfocado: ver papel.sh) + véu escuro
        papel = new ImageView(this);
        papel.setScaleType(ImageView.ScaleType.CENTER_CROP);
        raiz.addView(papel, new FrameLayout.LayoutParams(-1, -1));
        veu = new View(this);
        veu.setBackgroundColor(0x2607080D);
        raiz.addView(veu, new FrameLayout.LayoutParams(-1, -1));

        // fundo: cor do app (brilho) + arte do banner desfocada, trocando em cruz
        brilho = new View(this);
        raiz.addView(brilho, em(330, 0, 950, 560));
        pintarBrilho(corAtual);
        arteA = arte(); arteB = arte();
        raiz.addView(arteA, em(470, -40, 860, 560));
        raiz.addView(arteB, em(470, -40, 860, 560));
        esq = new View(this);
        esq.setBackground(new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, new int[] { BG, BG, 0xC007080D, 0x0007080D }));
        raiz.addView(esq, em(0, 0, 980, 720));
        baixo = new View(this);
        baixo.setBackground(new GradientDrawable(GradientDrawable.Orientation.BOTTOM_TOP, new int[] { BG, BG, 0x0007080D }));
        raiz.addView(baixo, em(0, 360, 1280, 360));
        View cima = new View(this);
        cima.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[] { 0xB307080D, 0x0007080D }));
        raiz.addView(cima, em(0, 0, 1280, 120));

        // tudo o que sobe quando a 2ª fileira ganha foco
        conteudo = new FrameLayout(this);
        conteudo.setClipChildren(false);
        // mais alto que a tela: quando sobe, a 2ª fileira não pode ser cortada
        raiz.addView(conteudo, new FrameLayout.LayoutParams(-1, px(720 + SUBIDA + 40)));

        // destaque
        hero = new LinearLayout(this);
        hero.setOrientation(LinearLayout.VERTICAL);
        kicker = texto("", 14, GOLD, sansBold);
        kicker.setLetterSpacing(0.2f);
        hero.addView(kicker);
        titulo = texto("", 62, Color.WHITE, serif);
        titulo.setMaxLines(1); titulo.setEllipsize(TextUtils.TruncateAt.END);
        titulo.setShadowLayer(px(18), 0, px(2), 0x99000000);
        LinearLayout.LayoutParams lt = new LinearLayout.LayoutParams(-1, -2); lt.topMargin = px(14);
        hero.addView(titulo, lt);
        sub = texto("", 19, SOFT, sans);
        sub.setLineSpacing(0, 1.3f);
        LinearLayout.LayoutParams ls = new LinearLayout.LayoutParams(-1, -2); ls.topMargin = px(14);
        hero.addView(sub, ls);
        conteudo.addView(hero, em(X0, 170, 640, -2));

        // fileiras
        rotulo1 = texto("Seus apps", 18, Color.WHITE, sansBold);
        conteudo.addView(rotulo1, em(X0, Y_FILA1, -2, -2));
        rol1 = rolagem(); fila1 = (LinearLayout) rol1.getChildAt(0);
        conteudo.addView(rol1, em(0, Y_FILA1 + 18, 1280, CH + 50));
        rotulo2 = texto("Entradas e TV", 18, Color.WHITE, sansBold);
        conteudo.addView(rotulo2, em(X0, Y_FILA2, -2, -2));
        rol2 = rolagem(); fila2 = (LinearLayout) rol2.getChildAt(0);
        conteudo.addView(rol2, em(0, Y_FILA2 + 18, 1280, CH + 50));

        // barra de cima (fora do "conteudo": não sobe)
        LinearLayout topo = new LinearLayout(this);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        topo.addView(texto("Orbe", 26, GOLD, serif));
        abas = new LinearLayout(this);
        for (int i = 0; i < ABAS.length; i++) {
            final int n = i;
            LinearLayout a = new LinearLayout(this);
            a.setOrientation(LinearLayout.VERTICAL);
            a.setGravity(Gravity.CENTER_HORIZONTAL);
            a.setFocusable(true);
            a.setPadding(px(14), px(8), px(14), px(4));
            a.addView(texto(ABAS[i], 17, DIM, sans), new LinearLayout.LayoutParams(-2, -2));
            View traco = new View(this);
            traco.setBackground(redondo(GOLD, 2));
            LinearLayout.LayoutParams lu = new LinearLayout.LayoutParams(px(22), px(3)); lu.topMargin = px(6);
            a.addView(traco, lu);
            a.setOnFocusChangeListener((v, tem) -> { if (tem) trocarAba(n); estiloAbas(); });
            a.setOnClickListener(v -> focar(fila1, 0));
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
            lp.leftMargin = px(i == 0 ? 22 : 2);
            abas.addView(a, lp);
        }
        topo.addView(abas);
        topo.addView(new View(this), new LinearLayout.LayoutParams(0, 1, 1));
        LinearLayout hora = new LinearLayout(this);
        hora.setOrientation(LinearLayout.VERTICAL);
        hora.setGravity(Gravity.END);
        relogio = texto("", 30, Color.WHITE, sansBold);
        hora.addView(relogio);
        data = texto("", 14, DIM, sans);
        LinearLayout.LayoutParams ldt = new LinearLayout.LayoutParams(-2, -2); ldt.topMargin = px(4);
        hora.addView(data, ldt);
        topo.addView(hora);
        clima = texto("", 18, 0xFFD7DAE3, sans);
        LinearLayout.LayoutParams lc = new LinearLayout.LayoutParams(-2, -2); lc.leftMargin = px(22);
        topo.addView(clima, lc);
        TextView eng = texto("⚙", 24, DIM, sans);
        eng.setFocusable(true);
        eng.setPadding(px(12), px(6), px(12), px(6));
        eng.setContentDescription("Configurações");
        eng.setOnFocusChangeListener((v, tem) -> { ((TextView) v).setTextColor(tem ? BG : DIM); v.setBackground(tem ? redondo(Color.WHITE, 999) : null); });
        eng.setOnClickListener(v -> abrir(new Intent(Settings.ACTION_SETTINGS), null));
        LinearLayout.LayoutParams le = new LinearLayout.LayoutParams(-2, -2); le.leftMargin = px(12);
        topo.addView(eng, le);
        raiz.addView(topo, em(X0, 30, 1280 - 2 * X0, -2));

        // dica no rodapé
        dica = texto("OK  abrir     ·     Segure OK  mover ou esconder", 14, FAINT, sans);
        FrameLayout.LayoutParams ld = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.END);
        ld.rightMargin = px(X0); ld.bottomMargin = px(16);
        raiz.addView(dica, ld);

        carregarApps();
        estiloAbas();
        preencher();
        clima();
    }

    HorizontalScrollView rolagem() {
        HorizontalScrollView r = new HorizontalScrollView(this);
        r.setHorizontalScrollBarEnabled(false);
        r.setClipToPadding(false); r.setClipChildren(false);
        r.setSmoothScrollingEnabled(true);
        // espaço à direita para o último cartão também poder ficar na posição fixa
        r.setPadding(px(X0), px(14), px(1280 - X0 - CW), px(26));
        LinearLayout l = new LinearLayout(this);
        l.setClipChildren(false); l.setClipToPadding(false);
        r.addView(l);
        return r;
    }

    GradientDrawable redondo(int cor, int raio) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(cor);
        g.setCornerRadius(px(raio));
        return g;
    }

    void estiloAbas() {
        for (int i = 0; i < abas.getChildCount(); i++) {
            LinearLayout a = (LinearLayout) abas.getChildAt(i);
            TextView t = (TextView) a.getChildAt(0);
            boolean sel = i == aba, f = a.isFocused();
            t.setTextColor(f ? BG : sel ? Color.WHITE : DIM);
            t.setTypeface(sel ? sansBold : sans);
            a.getChildAt(1).setVisibility(sel && !f ? View.VISIBLE : View.INVISIBLE);
            a.setBackground(f ? redondo(Color.WHITE, 10) : null);
        }
    }

    void trocarAba(int n) {
        if (n == aba) return;
        aba = n;
        estiloAbas();
        preencher();
    }

    // ------------------------------------------------------------------ apps
    void carregarApps() {
        apps.clear();
        PackageManager pm = getPackageManager();
        Set<String> vistos = new HashSet<>();
        List<ResolveInfo> lista = new ArrayList<>(pm.queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER), 0));
        lista.addAll(pm.queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0));
        for (ResolveInfo r : lista) {
            String p = r.activityInfo.packageName;
            if (vistos.contains(p)) continue;
            Intent li = pm.getLeanbackLaunchIntentForPackage(p);
            if (li == null) li = pm.getLaunchIntentForPackage(p);
            if (li == null) continue;
            vistos.add(p);
            Item it = new Item();
            it.pkg = p; it.intent = li;
            it.nome = String.valueOf(r.loadLabel(pm));
            try {
                ApplicationInfo ai = pm.getApplicationInfo(p, 0);
                it.banner = r.activityInfo.loadBanner(pm);
                if (it.banner == null) it.banner = ai.loadBanner(pm);
            } catch (Exception ignored) {}
            it.icone = r.loadIcon(pm);
            it.cor = corDe(it);
            if (p.equals(ANTENA)) it.nome = "TV (antena)";
            apps.add(it);
        }
        try {
            TvInputManager tim = (TvInputManager) getSystemService(TV_INPUT_SERVICE);
            int n = 0;
            for (TvInputInfo ti : tim.getTvInputList()) {
                if (ti.getType() != TvInputInfo.TYPE_HDMI || ti.isHidden(this)) continue;
                n++;
                Item it = new Item();
                it.pkg = "entrada:" + ti.getId();
                it.entrada = ti.getId();
                CharSequence rot = ti.loadCustomLabel(this);
                it.nome = rot != null && rot.length() > 0 ? rot.toString() : "HDMI " + n;
                it.intent = new Intent(Intent.ACTION_VIEW, TvContract.buildChannelUriForPassthroughInput(ti.getId()));
                it.cor = 0xFF2B3A55;
                apps.add(it);
            }
        } catch (Exception ignored) {}
        List<String> ordem = new ArrayList<>(Arrays.asList(prefs.getString("ordem", "").split(",")));
        apps.sort((a, c) -> {
            int ia = ordem.indexOf(a.pkg), ic = ordem.indexOf(c.pkg);
            if (ia >= 0 && ic >= 0) return ia - ic;
            if (ia >= 0) return -1;
            if (ic >= 0) return 1;
            int pa = prioridade(a), pc = prioridade(c);
            if (pa != pc) return pa - pc;
            return a.nome.compareToIgnoreCase(c.nome);
        });
    }

    int prioridade(Item i) {
        if (IPTV.contains(i.pkg)) return 0;
        if (STREAMING.contains(i.pkg)) return 1;
        if (i.entrada != null) return 3;
        return 2;
    }

    Set<String> ocultos() { return new HashSet<>(Arrays.asList(prefs.getString("ocultos", "").split(","))); }

    boolean eIptv(Item i) { return IPTV.contains(i.pkg) || i.nome.toLowerCase(Locale.ROOT).contains("iptv"); }

    // fileira de cima de cada aba
    List<Item> daAba() {
        List<Item> out = new ArrayList<>();
        Set<String> oc = ocultos();
        for (Item i : apps) {
            if (oc.contains(i.pkg) || FORA.contains(i.pkg)) continue;
            boolean ok = aba == 0 ? i.entrada == null
                : aba == 1 ? eIptv(i)
                : aba == 2 ? STREAMING.contains(i.pkg)
                : i.entrada != null;
            if (ok) out.add(i);
        }
        if (aba == 3) { Item tv = acha(ANTENA); if (tv != null) out.add(tv); }
        return out;
    }

    // entradas + antena (2ª fileira do Início)
    List<Item> entradas() {
        List<Item> out = new ArrayList<>();
        for (Item i : apps) if (i.entrada != null) out.add(i);
        Item tv = acha(ANTENA);
        if (tv != null) out.add(tv);
        return out;
    }

    Item acha(String pkg) {
        if (pkg == null) return null;
        for (Item i : apps) if (i.pkg.equals(pkg)) return i;
        return null;
    }

    int corDe(Item it) {
        Drawable d = it.banner != null ? it.banner : it.icone;
        if (d == null) return 0xFF3B1420;
        try {
            Bitmap b = Bitmap.createBitmap(8, 8, Bitmap.Config.ARGB_8888);
            d.setBounds(0, 0, 8, 8);
            d.draw(new Canvas(b));
            // a cor mais "viva" entre os pixels, não a média (que vira cinza)
            int melhor = 0xFF3B1420; float sat = -1;
            float[] hsv = new float[3];
            for (int x = 0; x < 8; x++) for (int y = 0; y < 8; y++) {
                int p = b.getPixel(x, y);
                if (Color.alpha(p) < 200) continue;
                Color.colorToHSV(p, hsv);
                float s = hsv[1] * Math.min(hsv[2], 0.85f);
                if (s > sat) { sat = s; melhor = p; }
            }
            b.recycle();
            Color.colorToHSV(melhor, hsv);
            hsv[1] = Math.min(1f, hsv[1] * 1.1f);
            hsv[2] = Math.min(hsv[2], 0.62f);
            return Color.HSVToColor(hsv);
        } catch (Exception e) { return 0xFF3B1420; }
    }

    static int escurecer(int c, float f) {
        return Color.rgb((int) (Color.red(c) * f), (int) (Color.green(c) * f), (int) (Color.blue(c) * f));
    }

    // ------------------------------------------------------------------ cartões
    View cartao(Item it, int w, int hgt, boolean segundaFila) {
        FrameLayout c = new FrameLayout(this);
        c.setFocusable(true);
        c.setClipToOutline(true);
        GradientDrawable fundo = new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[] { it.cor, escurecer(it.cor, 0.45f) });
        fundo.setCornerRadius(px(14));
        c.setBackground(fundo);
        c.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), px(14)); }
        });
        c.setOutlineSpotShadowColor(it.cor | 0xFF000000);
        c.setOutlineAmbientShadowColor(it.cor | 0xFF000000);
        if (it.banner != null) {
            ImageView im = new ImageView(this);
            im.setImageDrawable(it.banner);
            im.setScaleType(ImageView.ScaleType.CENTER_CROP);
            c.addView(im, new FrameLayout.LayoutParams(-1, -1));
        } else {
            if (it.pkg.equals(TODOS)) {
                c.setBackground(redondo(0xFF1A1D28, 14));
                TextView ic = texto("▦", 36, Color.WHITE, sans);
                FrameLayout.LayoutParams li = new FrameLayout.LayoutParams(-2, -2);
                li.leftMargin = px(16); li.topMargin = px(10);
                c.addView(ic, li);
            } else if (it.icone != null) {
                ImageView im = new ImageView(this);
                im.setImageDrawable(it.icone);
                FrameLayout.LayoutParams li = new FrameLayout.LayoutParams(px(54), px(54));
                li.leftMargin = px(16); li.topMargin = px(14);
                c.addView(im, li);
            } else if (it.entrada != null) {
                TextView ic = texto("⎆", 34, Color.WHITE, sans);
                FrameLayout.LayoutParams li = new FrameLayout.LayoutParams(-2, -2);
                li.leftMargin = px(16); li.topMargin = px(12);
                c.addView(ic, li);
            }
            TextView n = texto(it.nome, 20, Color.WHITE, sansBold);
            n.setMaxLines(2); n.setEllipsize(TextUtils.TruncateAt.END);
            FrameLayout.LayoutParams ln = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
            ln.leftMargin = px(16); ln.rightMargin = px(12); ln.bottomMargin = px(14);
            c.addView(n, ln);
        }
        View moldura = new View(this);
        GradientDrawable m = new GradientDrawable();
        m.setCornerRadius(px(14));
        m.setStroke(px(3), Color.WHITE);
        moldura.setBackground(m);
        moldura.setVisibility(View.INVISIBLE);
        c.addView(moldura, new FrameLayout.LayoutParams(-1, -1));
        c.setOnFocusChangeListener((v, tem) -> {
            moldura.setVisibility(tem ? View.VISIBLE : View.INVISIBLE);
            v.animate().scaleX(tem ? 1.09f : 1f).scaleY(tem ? 1.09f : 1f).translationZ(tem ? px(22) : 0).setDuration(160).start();
            if (!tem) return;
            ancorar(v);
            subir(segundaFila);
            mostrarHero(it);
        });
        c.setOnClickListener(v -> { if (it.pkg.equals(TODOS)) todosOsApps(); else abrirItem(it); });
        if (!it.pkg.equals(TODOS)) c.setOnLongClickListener(v -> { menu(it); return true; });
        c.setContentDescription(it.nome);
        c.setLayoutParams(new LinearLayout.LayoutParams(px(w), px(hgt)));
        return c;
    }

    // o cartão em foco fica sempre na mesma posição; a fileira desliza
    void ancorar(View v) {
        HorizontalScrollView r = (HorizontalScrollView) v.getParent().getParent();
        r.smoothScrollTo(v.getLeft(), 0);
    }

    void subir(boolean segunda) {
        if (segunda == naFila2) return;
        naFila2 = segunda;
        conteudo.animate().translationY(segunda ? -px(SUBIDA) : 0).setDuration(260).start();
        hero.animate().alpha(segunda ? 0f : 1f).setDuration(200).start();
    }

    void preencher() {
        fila1.removeAllViews();
        fila2.removeAllViews();
        List<Item> l = daAba();
        if (aba == 0) {
            Item t = new Item();
            t.pkg = TODOS; t.nome = "Todos os apps"; t.cor = 0xFF1A1D28;
            l.add(t);
        }
        for (int i = 0; i < l.size(); i++) {
            View c = cartao(l.get(i), CW, CH, false);
            LinearLayout.LayoutParams lp = (LinearLayout.LayoutParams) c.getLayoutParams();
            if (i > 0) lp.leftMargin = px(GAP);
            fila1.addView(c, lp);
        }
        if (l.isEmpty()) fila1.addView(texto(aba == 1 ? "Nenhum app de IPTV instalado." : "Nada por aqui.", 18, DIM, sans));
        rotulo1.setText(aba == 0 ? "Seus apps" : ABAS[aba]);
        boolean duas = aba == 0;
        rotulo2.setVisibility(duas ? View.VISIBLE : View.GONE);
        rol2.setVisibility(duas ? View.VISIBLE : View.GONE);
        if (duas) {
            List<Item> e = entradas();
            for (int i = 0; i < e.size(); i++) {
                View c = cartao(e.get(i), CW, CH, true);
                LinearLayout.LayoutParams lp = (LinearLayout.LayoutParams) c.getLayoutParams();
                if (i > 0) lp.leftMargin = px(GAP);
                fila2.addView(c, lp);
            }
        }
        rol1.scrollTo(0, 0);
        rol2.scrollTo(0, 0);
        if (naFila2) subir(false);
    }

    // ------------------------------------------------------------------ destaque
    void mostrarHero(Item it) {
        emFoco = it;
        String k1, s1;
        if (it.pkg.equals(TODOS)) { k1 = "BIBLIOTECA"; s1 = "Todos os apps instalados na TV, inclusive os escondidos."; }
        else if (it.pkg.equals(ultimoApp())) { k1 = "CONTINUE ASSISTINDO"; s1 = "Volte de onde parou."; }
        else if (it.entrada != null) { k1 = "ENTRADA"; s1 = "Mostra o que está ligado nesta entrada: videogame, TV box, notebook…"; }
        else if (it.pkg.equals(ANTENA)) { k1 = "TV ABERTA"; s1 = "Canais da antena."; }
        else if (eIptv(it)) { k1 = "IPTV"; s1 = "Canais e filmes da sua lista."; }
        else if (STREAMING.contains(it.pkg)) { k1 = "STREAMING"; s1 = "Filmes e séries."; }
        else { k1 = "APP"; s1 = ""; }
        trocarTexto(kicker, k1);
        trocarTexto(titulo, it.nome);
        trocarTexto(sub, s1);
        pintarBrilho(it.cor);
        trocarArte(it.banner);
    }

    void trocarTexto(TextView t, String s) {
        if (s.contentEquals(t.getText())) return;
        t.animate().cancel();
        t.setAlpha(0.2f);
        t.setText(s);
        t.animate().alpha(1f).setDuration(220).start();
    }

    void trocarArte(Drawable d) {
        ImageView entra = arteAVez ? arteA : arteB, sai = arteAVez ? arteB : arteA;
        arteAVez = !arteAVez;
        sai.animate().alpha(0f).setDuration(320).start();
        if (d == null) return;
        entra.setImageBitmap(miniatura(d));
        entra.animate().alpha(temPapel() ? 0.12f : 0.55f).setDuration(320).start();
    }

    // arte "desfocada" barata: o banner reduzido a 40×23 px e ampliado com filtro
    // (gasta quase nada de memória, ao contrário do RenderEffect de blur)
    final java.util.Map<Drawable, Bitmap> minis = new java.util.HashMap<>();
    Bitmap miniatura(Drawable d) {
        Bitmap b = minis.get(d);
        if (b != null) return b;
        Bitmap g = Bitmap.createBitmap(160, 90, Bitmap.Config.ARGB_8888);
        Drawable c = d.getConstantState() != null ? d.getConstantState().newDrawable().mutate() : d;
        c.setBounds(0, 0, 160, 90);
        c.draw(new Canvas(g));
        Bitmap p = Bitmap.createScaledBitmap(g, 24, 14, true);
        g.recycle();
        b = Bitmap.createScaledBitmap(Bitmap.createScaledBitmap(p, 60, 34, true), 160, 90, true);
        p.recycle();
        minis.put(d, b);
        return b;
    }

    boolean temPapel() { return papel.getDrawable() != null; }

    // relê o papel de parede só quando o arquivo muda
    void carregarPapel() {
        java.io.File dir = getExternalFilesDir(null);
        java.io.File f = dir == null ? null : new java.io.File(dir, "papel.jpg");
        long d = f != null && f.exists() ? f.lastModified() : 0;
        if (d == papelData) return;
        papelData = d;
        Bitmap b = d == 0 ? null : android.graphics.BitmapFactory.decodeFile(f.getPath());
        papel.setImageBitmap(b);
        boolean tem = b != null;
        // com papel de parede: os degradês ficam mais leves para ele aparecer,
        // e a cor/arte do app vira só um toque por cima
        veu.setVisibility(tem ? View.VISIBLE : View.GONE);
        brilho.setAlpha(tem ? 0.18f : 1f);
        esq.setBackground(new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, tem
            ? new int[] { 0xB307080D, 0x4D07080D, 0x0007080D } : new int[] { BG, BG, 0xC007080D, 0x0007080D }));
        baixo.setBackground(new GradientDrawable(GradientDrawable.Orientation.BOTTOM_TOP, tem
            ? new int[] { 0xCC07080D, 0x6607080D, 0x0007080D } : new int[] { BG, BG, 0x0007080D }));
    }

    void pintarBrilho(int alvo) {
        int de = corAtual;
        corAtual = alvo;
        ValueAnimator va = ValueAnimator.ofObject(new ArgbEvaluator(), de, alvo);
        va.setDuration(350);
        va.addUpdateListener(a -> {
            int c = (int) a.getAnimatedValue();
            GradientDrawable g = new GradientDrawable();
            g.setGradientType(GradientDrawable.RADIAL_GRADIENT);
            g.setGradientRadius(px(640));
            g.setGradientCenter(0.68f, 0.38f);
            g.setColors(new int[] { c, escurecer(c, 0.42f), BG });
            brilho.setBackground(g);
        });
        va.start();
    }

    // ------------------------------------------------------------------ abrir
    void abrirItem(Item it) {
        if (it.entrada == null) prefs.edit().putString("ultimo", it.pkg).apply();
        abrir(it.intent, it);
    }

    void abrir(Intent i, Item it) {
        try { startActivity(new Intent(i).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }
        catch (Exception e) {
            if (it != null && it.entrada != null) {
                Intent tv = getPackageManager().getLaunchIntentForPackage(ANTENA);
                if (tv != null) startActivity(tv.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            }
        }
    }

    String ultimoCache; long ultimoQuando;

    // último app usado: pelas estatísticas de uso (se liberadas), senão o último aberto por aqui
    String ultimoApp() {
        long agora = System.currentTimeMillis();
        if (agora - ultimoQuando < 5000) return ultimoCache;
        ultimoQuando = agora;
        ultimoCache = prefs.getString("ultimo", null);
        try {
            UsageStatsManager um = (UsageStatsManager) getSystemService(USAGE_STATS_SERVICE);
            List<UsageStats> l = um.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, agora - 3L * 86400000, agora);
            UsageStats melhor = null;
            Set<String> oc = ocultos();
            for (UsageStats s : l) {
                String p = s.getPackageName();
                if (acha(p) == null || FORA.contains(p) || oc.contains(p) || s.getTotalTimeInForeground() < 20000) continue;
                if (melhor == null || s.getLastTimeUsed() > melhor.getLastTimeUsed()) melhor = s;
            }
            if (melhor != null) ultimoCache = melhor.getPackageName();
        } catch (Exception ignored) {}
        return ultimoCache;
    }

    // ------------------------------------------------------------------ menu do cartão (segurar OK)
    void menu(Item it) {
        List<String> ops = new ArrayList<>(Arrays.asList("Mover para a esquerda", "Mover para a direita", "Colocar em primeiro", "Esconder"));
        if (it.entrada == null) ops.add("Informações do app");
        new AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
            .setTitle(it.nome)
            .setItems(ops.toArray(new String[0]), (d, w) -> {
                if (w <= 2) mover(it, w == 0 ? -1 : w == 1 ? 1 : -999);
                else if (w == 3) { Set<String> oc = ocultos(); oc.add(it.pkg); salvar("ocultos", oc); preencher(); focar(fila1, 0); }
                else abrir(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + it.pkg)), null);
            }).show();
    }

    void mover(Item it, int d) {
        boolean segunda = it.entrada != null || it.pkg.equals(ANTENA);
        List<Item> l = segunda && aba == 0 ? entradas() : daAba();
        int i = l.indexOf(it);
        int j = d == -999 ? 0 : Math.max(0, Math.min(l.size() - 1, i + d));
        if (i < 0 || i == j) return;
        List<String> ordem = new ArrayList<>();
        for (Item a : apps) ordem.add(a.pkg);
        ordem.remove(it.pkg);
        int alvo = ordem.indexOf(l.get(j).pkg);
        ordem.add(d > 0 ? alvo + 1 : alvo, it.pkg);
        prefs.edit().putString("ordem", TextUtils.join(",", ordem)).apply();
        carregarApps();
        preencher();
        LinearLayout f = segunda && aba == 0 ? fila2 : fila1;
        List<Item> nova = segunda && aba == 0 ? entradas() : daAba();
        focar(f, nova.indexOf(acha(it.pkg)));
    }

    void focar(LinearLayout f, int i) {
        h.post(() -> {
            if (i < 0 || i >= f.getChildCount()) return;
            View c = f.getChildAt(i);
            if (c.isFocused() && c.getOnFocusChangeListener() != null) c.getOnFocusChangeListener().onFocusChange(c, true);
            else c.requestFocus();
        });
    }

    void salvar(String chave, Set<String> s) {
        s.remove("");
        prefs.edit().putString(chave, TextUtils.join(",", s)).apply();
    }

    // ------------------------------------------------------------------ todos os apps
    void todosOsApps() {
        todos = new FrameLayout(this);
        todos.setBackgroundColor(0xF507080D);
        ScrollView sv = new ScrollView(this);
        sv.setClipChildren(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setClipChildren(false);
        col.setPadding(px(X0), px(44), px(X0), px(48));
        col.addView(texto("Todos os apps", 36, Color.WHITE, serif));
        TextView d = texto("Segure OK para esconder ou mostrar um app na tela inicial. Voltar fecha esta tela.", 16, DIM, sans);
        LinearLayout.LayoutParams ld = new LinearLayout.LayoutParams(-2, -2); ld.topMargin = px(10); ld.bottomMargin = px(24);
        col.addView(d, ld);
        GridLayout g = new GridLayout(this);
        g.setColumnCount(5);
        g.setClipChildren(false);
        Set<String> oc = ocultos();
        for (Item it : apps) {
            if (it.pkg.equals("dev.orbe.tv")) continue;
            FrameLayout c = (FrameLayout) cartao(it, 208, 117, false);
            c.setOnFocusChangeListener((v, tem) -> {
                v.findViewWithTag("m");
                v.animate().scaleX(tem ? 1.08f : 1f).scaleY(tem ? 1.08f : 1f).translationZ(tem ? px(18) : 0).setDuration(140).start();
                c.getChildAt(c.getChildCount() - 1).setVisibility(tem ? View.VISIBLE : View.INVISIBLE);
            });
            if (oc.contains(it.pkg)) c.setAlpha(0.4f);
            c.setOnLongClickListener(v -> {
                Set<String> o = ocultos();
                if (o.contains(it.pkg)) { o.remove(it.pkg); v.setAlpha(1f); } else { o.add(it.pkg); v.setAlpha(0.4f); }
                salvar("ocultos", o);
                preencher();
                return true;
            });
            GridLayout.LayoutParams lp = new GridLayout.LayoutParams();
            lp.width = px(208); lp.height = px(117);
            lp.setMargins(0, 0, px(20), px(20));
            g.addView(c, lp);
        }
        col.addView(g);
        sv.addView(col);
        todos.addView(sv, new FrameLayout.LayoutParams(-1, -1));
        raiz.addView(todos, new FrameLayout.LayoutParams(-1, -1));
        if (g.getChildCount() > 0) g.getChildAt(0).requestFocus();
    }

    // ------------------------------------------------------------------ relógio e clima
    void tic() {
        Date agora = new Date();
        relogio.setText(new SimpleDateFormat("HH:mm", Locale.getDefault()).format(agora));
        int hr = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
        String saud = hr < 5 ? "Boa noite" : hr < 12 ? "Bom dia" : hr < 18 ? "Boa tarde" : "Boa noite";
        String dt = new SimpleDateFormat("EEEE, d 'de' MMMM", new Locale("pt", "BR")).format(agora);
        data.setText(saud + " · " + dt.substring(0, 1).toUpperCase() + dt.substring(1));
        carregarPapel(); // papel de parede novo vindo do PC aparece em até 1 minuto
        h.removeCallbacks(tique);
        h.postDelayed(tique, 60000 - System.currentTimeMillis() % 60000 + 50);
    }
    final Runnable tique = this::tic;

    void clima() {
        String salvo = prefs.getString("clima", "");
        if (!salvo.isEmpty()) clima.setText(salvo);
        new Thread(() -> {
            try {
                // Rio de Janeiro (Campo Grande)
                HttpURLConnection c = (HttpURLConnection) new URL("https://api.open-meteo.com/v1/forecast?latitude=-22.90&longitude=-43.56&current=temperature_2m,weather_code&timezone=America%2FSao_Paulo").openConnection();
                c.setConnectTimeout(8000); c.setReadTimeout(8000);
                InputStream in = c.getInputStream();
                String s = new String(in.readAllBytes());
                in.close();
                int i = s.lastIndexOf("\"temperature_2m\":"), j = s.lastIndexOf("\"weather_code\":");
                if (i > 0) {
                    String v = s.substring(i + 17).split("[,}]")[0].trim();
                    int cod = j > 0 ? Integer.parseInt(s.substring(j + 15).split("[,}]")[0].trim()) : 0;
                    String ic = cod == 0 ? "☀" : cod <= 3 ? "⛅" : cod >= 95 ? "⛈" : cod >= 51 ? "☂" : "☁";
                    String txt = ic + "  " + Math.round(Double.parseDouble(v)) + "° Rio";
                    prefs.edit().putString("clima", txt).apply();
                    h.post(() -> clima.setText(txt));
                }
            } catch (Exception ignored) {}
        }).start();
        h.postDelayed(this::clima, 30 * 60000);
    }

    @Override public boolean onKeyDown(int code, KeyEvent e) {
        View f = getCurrentFocus();
        // botão "menu" do controle = menu do app em foco
        if (code == KeyEvent.KEYCODE_MENU && f != null && emFoco != null && (f.getParent() == fila1 || f.getParent() == fila2) && !emFoco.pkg.equals(TODOS)) { menu(emFoco); return true; }
        // de cima de qualquer coisa da fileira 2, "cima" volta para a fileira 1 no mesmo ponto
        if (code == KeyEvent.KEYCODE_DPAD_UP && f != null && f.getParent() == fila2) { focar(fila1, Math.min(fila2.indexOfChild(f), fila1.getChildCount() - 1)); return true; }
        if (code == KeyEvent.KEYCODE_DPAD_DOWN && f != null && f.getParent() == fila1 && fila2.getChildCount() > 0 && rol2.getVisibility() == View.VISIBLE) { focar(fila2, Math.min(fila1.indexOfChild(f), fila2.getChildCount() - 1)); return true; }
        if (code == KeyEvent.KEYCODE_DPAD_UP && f != null && f.getParent() == fila1) { abas.getChildAt(aba).requestFocus(); return true; }
        if (code == KeyEvent.KEYCODE_DPAD_DOWN && f != null && f.getParent() == abas) { focar(fila1, 0); return true; }
        return super.onKeyDown(code, e);
    }
}
