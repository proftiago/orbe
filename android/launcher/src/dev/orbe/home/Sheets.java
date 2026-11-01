package dev.orbe.home;

import android.Manifest;
import android.appwidget.AppWidgetProviderInfo;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ShortcutInfo;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.UserHandle;
import android.provider.ContactsContract;
import android.provider.Settings;
import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/** Tudo o que abre por cima da tela: menus, alertas, pastas, busca e widgets. */
final class Sheets {
    final Home h;
    private final ArrayList<View> stack = new ArrayList<>();
    private int blurCount;

    Sheets(Home h) { this.h = h; }

    // ---------- Pilha de camadas ----------

    private FrameLayout layer(int dim) {
        FrameLayout l = new FrameLayout(h);
        l.setBackgroundColor(dim);
        l.setClickable(true);
        l.setOnClickListener(v -> closeTop());
        return l;
    }

    private void push(View v, boolean blur) {
        h.overlays.addView(v, new FrameLayout.LayoutParams(-1, -1));
        stack.add(v);
        v.setTag(blur);
        v.setAlpha(0f);
        v.animate().alpha(1f).setDuration(180).start();
        if (blur && blurCount++ == 0) h.blur(true);
    }

    boolean closeTop() {
        if (stack.isEmpty()) return false;
        View v = stack.remove(stack.size() - 1);
        if (v == spotlight) { spotlight = null; h.hideKeyboard(); }
        if (v == folderLayer) { commitFolderName(); zoomFolder(false, null); folderFrom = null; }
        if (Boolean.TRUE.equals(v.getTag()) && --blurCount == 0) h.blur(false);
        v.setClickable(false);
        v.animate().alpha(0f).setDuration(150).withEndAction(() -> h.overlays.removeView(v)).start();
        return true;
    }

    boolean closeAll() {
        boolean any = !stack.isEmpty();
        while (closeTop()) { }
        return any;
    }

    // ---------- Menu de toque longo ----------

    static final class Entry {
        final String text;
        final Drawable icon;
        final String glyph;
        final int color;
        final Runnable run;
        boolean groupEnd;
        String[] chips;                       // linha de tamanhos
        int sel;
        java.util.function.IntConsumer pick;

        static Entry sizes(String[] chips, int sel, java.util.function.IntConsumer pick) {
            Entry e = new Entry(null, null, null, Ui.TEXT, null);
            e.chips = chips;
            e.sel = sel;
            e.pick = pick;
            e.groupEnd = true;
            return e;
        }

        Entry(String text, String glyph, Drawable icon, int color, Runnable run) {
            this.text = text;
            this.glyph = glyph;
            this.icon = icon;
            this.color = color;
            this.run = run;
        }
    }

    static final String[] ICON_SIZES = {Tr.t("Normal"), Tr.t("Grande")};
    static final String[] WIDGET_SIZES = {Tr.t("Pequeno"), Tr.t("Médio"), Tr.t("Grande"), Tr.t("Página")};
    static final int[][] WIDGET_DIMS = {{2, 2}, {4, 2}, {4, 4}, {4, 6}};

    /** Tamanho em células; "Página" (XL do iOS 27) ocupa a grade toda. */
    static int[] dims(int k) { return k == 3 ? new int[]{Model.COLS, Model.ROWS} : WIDGET_DIMS[k]; }

    static int widgetSizeIndex(Item it) { return it.h >= Model.ROWS ? 3 : it.w <= 2 ? 0 : it.h <= 2 ? 1 : 2; }

    void itemMenu(View anchor, Item it, List<Item> list) {
        ArrayList<Entry> e = new ArrayList<>();
        boolean onPage = list != h.model.dock && list != h.model.today;
        if (it.type == Item.APP) {
            AppInfo a = h.model.app(it.key);
            if (a == null) return;
            if (onPage) e.add(Entry.sizes(ICON_SIZES, it.big() ? 1 : 0, k -> h.resize(it, k + 1, k + 1)));
            addShortcuts(e, a);
            e.add(new Entry(Tr.t("Editar Tela de Início"), "✎", null, Ui.TEXT, () -> h.setEditing(true)));
            e.add(new Entry(Tr.t("Informações do App"), "ⓘ", null, Ui.TEXT, () -> h.appDetails(a)));
            e.add(new Entry(Tr.t("Ocultar App"), "◌", null, Ui.TEXT, () -> h.hideApp(a)));
            e.add(new Entry(Tr.t("Remover App"), "⊖", null, Ui.RED, () -> h.askRemove(it)));
        } else if (it.type == Item.FOLDER) {
            if (onPage) e.add(Entry.sizes(ICON_SIZES, it.big() ? 1 : 0, k -> h.resize(it, k + 1, k + 1)));
            e.add(new Entry(Tr.t("Abrir e Renomear"), "✎", null, Ui.TEXT, () -> folder(it, anchor)));
            e.add(new Entry(Tr.t("Editar Tela de Início"), "▦", null, Ui.TEXT, () -> h.setEditing(true)));
            e.add(new Entry(Tr.t("Remover Pasta"), "⊖", null, Ui.RED, () -> h.askRemove(it)));
        } else if (it.widgetLike()) {
            if (it.type == Item.ORBE) {
                // Só os tamanhos que esse widget aceita (o Meu Dia: Grande e Página)
                int[] ok = OrbeWidgets.sizes(it.name == null ? "" : it.name);
                String[] names = new String[ok.length];
                int sel = 0;
                for (int k = 0; k < ok.length; k++) { names[k] = WIDGET_SIZES[ok[k]]; if (ok[k] == widgetSizeIndex(it)) sel = k; }
                e.add(Entry.sizes(names, sel, k -> { int[] dm = dims(ok[k]); h.resize(it, dm[0], dm[1]); }));
            } else e.add(Entry.sizes(Arrays.copyOf(WIDGET_SIZES, 3), Math.min(2, widgetSizeIndex(it)),
                k -> h.resize(it, WIDGET_DIMS[k][0], WIDGET_DIMS[k][1])));
            if (it.appWidget()) e.add(new Entry(it.type == Item.STACK ? Tr.t("Adicionar Widget à Pilha") : Tr.t("Empilhar Outro Widget"), "❐", null, Ui.TEXT,
                () -> widgets(it)));
            if (it.type == Item.STACK) {
                e.add(new Entry(Tr.t("Tirar Este da Pilha"), "⇱", null, Ui.TEXT, () -> h.unstack(it)));
                e.add(new Entry(it.rotate ? Tr.t("Rotação Inteligente: Ligada") : Tr.t("Rotação Inteligente: Desligada"), "↻", null, Ui.TEXT, () -> {
                    it.rotate = !it.rotate;
                    h.model.save();
                    android.widget.Toast.makeText(h, it.rotate ? Tr.t("A pilha troca sozinha a cada 20 min") : Tr.t("A pilha só troca quando você desliza"),
                        android.widget.Toast.LENGTH_SHORT).show();
                }));
            }
            if (onPage) e.add(new Entry(Tr.t("Editar Tela de Início"), "▦", null, Ui.TEXT, () -> h.setEditing(true)));
            e.add(new Entry(it.type == Item.STACK ? Tr.t("Remover Pilha") : Tr.t("Remover Widget"), "⊖", null, Ui.RED, () -> h.askRemove(it)));
        }
        boolean lifted = anchor instanceof IconView && !it.big();
        Bitmap lift = lifted ? ((IconView) anchor).iconBitmap() : null;
        menu(lifted ? ((IconView) anchor).img : anchor, e, lift);
    }

    void libraryMenu(View anchor, AppInfo a) {
        ArrayList<Entry> e = new ArrayList<>();
        addShortcuts(e, a);
        if (!h.model.onHome(a.key)) e.add(new Entry(Tr.t("Adicionar à Tela de Início"), "⊕", null, Ui.TEXT, () -> h.addAppToHome(a)));
        e.add(new Entry(Tr.t("Informações do App"), "ⓘ", null, Ui.TEXT, () -> h.appDetails(a)));
        if (h.model.isHidden(a)) e.add(new Entry(Tr.t("Mostrar App"), "◉", null, Ui.TEXT, () -> { closeAll(); h.unhideApp(a); }));
        else e.add(new Entry(Tr.t("Ocultar App"), "◌", null, Ui.TEXT, () -> { closeAll(); h.hideApp(a); }));
        e.add(new Entry(Tr.t("Excluir App"), "⊖", null, Ui.RED, () -> h.uninstall(a)));
        menu(anchor, e, a.icon);
    }

    private void addShortcuts(List<Entry> e, AppInfo a) {
        List<ShortcutInfo> sc = h.shortcuts(a);
        for (ShortcutInfo s : sc) {
            Drawable d = null;
            try { d = h.la.getShortcutIconDrawable(s, 0); } catch (Exception ignored) { }
            CharSequence t = s.getShortLabel() != null ? s.getShortLabel() : s.getLongLabel();
            e.add(new Entry(String.valueOf(t), null, d, Ui.TEXT, () -> h.startShortcut(s)));
        }
        if (!e.isEmpty()) e.get(e.size() - 1).groupEnd = true;
    }

    void menu(View anchor, List<Entry> entries, Bitmap lift) {
        FrameLayout l = layer(0x1F000000);
        int[] loc = new int[2];
        anchor.getLocationOnScreen(loc);
        int aw = anchor.getWidth(), ah = anchor.getHeight();
        if (lift != null) {
            ImageView li = new ImageView(h);
            li.setImageBitmap(lift);
            l.addView(li, new FrameLayout.LayoutParams(aw, ah));
            li.setX(loc[0]);
            li.setY(loc[1]);
            li.setElevation(Ui.dp(10));
        }
        LinearLayout panel = new LinearLayout(h);
        panel.setOrientation(LinearLayout.VERTICAL);
        // Vidro do iOS 27: o fundo já está desfocado; o menu flutua com a borda escura
        // (sem elevação: a sombra apareceria através do vidro translúcido)
        panel.setBackground(new Glass(Ui.light ? 0xC7F7F7FA : 0xB3242428, Ui.dp(24)));
        Ui.roundClip(panel, 24);
        for (int i = 0; i < entries.size(); i++) {
            Entry en = entries.get(i);
            if (en.chips != null) {
                LinearLayout cr = new LinearLayout(h);
                cr.setPadding(Ui.dp(10), Ui.dp(10), Ui.dp(10), Ui.dp(10));
                for (int k = 0; k < en.chips.length; k++) {
                    boolean on = k == en.sel;
                    TextView c = Ui.text(h, en.chips[k], 14, on ? Ui.SEL_FG : Ui.TEXT, 600);
                    c.setGravity(Gravity.CENTER);
                    c.setBackground(Ui.rounded(on ? Ui.SEL_BG : Ui.FILL, 10));
                    int kk = k;
                    c.setOnClickListener(v -> { closeTop(); if (kk != en.sel) en.pick.accept(kk); });
                    LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, Ui.dp(36), 1);
                    if (k > 0) cl.leftMargin = Ui.dp(6);
                    cr.addView(c, cl);
                }
                panel.addView(cr);
                if (i < entries.size() - 1) {
                    View div = new View(h);
                    div.setBackgroundColor(Ui.light ? 0x14000000 : 0x26000000);
                    panel.addView(div, new LinearLayout.LayoutParams(-1, Ui.dp(7)));
                }
                continue;
            }
            LinearLayout row = new LinearLayout(h);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(Ui.dp(16), 0, Ui.dp(16), 0);
            row.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
            TextView t = Ui.text(h, en.text, 16, en.color, 400);
            t.setSingleLine();
            t.setEllipsize(TextUtils.TruncateAt.END);
            row.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
            if (en.icon != null) {
                ImageView iv = new ImageView(h);
                iv.setImageDrawable(en.icon);
                row.addView(iv, new LinearLayout.LayoutParams(Ui.dp(22), Ui.dp(22)));
            } else if (en.glyph != null) {
                TextView g = Ui.text(h, en.glyph, 17, en.color, 400);
                row.addView(g);
            }
            row.setOnClickListener(v -> { closeTop(); if (en.run != null) en.run.run(); });
            panel.addView(row, new LinearLayout.LayoutParams(-1, Ui.dp(46)));
            if (i < entries.size() - 1) {
                View div = new View(h);
                div.setBackgroundColor(en.groupEnd ? (Ui.light ? 0x14000000 : 0x26000000) : Ui.SEP);
                panel.addView(div, new LinearLayout.LayoutParams(-1, en.groupEnd ? Ui.dp(6) : Math.max(1, Ui.dp(0.5f))));
            }
        }
        int pw = Ui.dp(254);
        panel.measure(View.MeasureSpec.makeMeasureSpec(pw, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED));
        int ph = panel.getMeasuredHeight();
        int x = Ui.clamp(loc[0] + aw / 2 - pw / 2, Ui.dp(14), h.screenW - pw - Ui.dp(14));
        boolean below = loc[1] + ah + Ui.dp(12) + ph < h.screenH - h.bottomInset - Ui.dp(10);
        int y = below ? loc[1] + ah + Ui.dp(12) : loc[1] - ph - Ui.dp(12);
        y = Math.max(h.topInset + Ui.dp(6), y);
        l.addView(panel, new FrameLayout.LayoutParams(pw, ph));
        panel.setX(x);
        panel.setY(y);
        panel.setPivotX(Ui.clamp(loc[0] + aw / 2 - x, 0, pw));
        panel.setPivotY(below ? 0 : ph);
        panel.setScaleX(0.85f);
        panel.setScaleY(0.85f);
        panel.animate().scaleX(1f).scaleY(1f).setDuration(200).start();
        push(l, true);
    }

    // ---------- Alerta ----------

    void alert(String title, String msg, String[] labels, int[] colors, Runnable[] actions) {
        FrameLayout l = layer(0x40000000);
        LinearLayout card = new LinearLayout(h);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(Ui.rounded(Ui.SHEET, 16));
        card.setClickable(true);
        Ui.roundClip(card, 16);
        TextView t = Ui.text(h, title, 17, Ui.TEXT, 600);
        t.setGravity(Gravity.CENTER);
        t.setPadding(Ui.dp(18), Ui.dp(20), Ui.dp(18), msg == null ? Ui.dp(18) : Ui.dp(6));
        card.addView(t);
        if (msg != null) {
            TextView m = Ui.text(h, msg, 13, Ui.TEXT2, 400);
            m.setGravity(Gravity.CENTER);
            m.setLineSpacing(0, 1.2f);
            m.setPadding(Ui.dp(18), 0, Ui.dp(18), Ui.dp(18));
            card.addView(m);
        }
        for (int i = 0; i < labels.length; i++) {
            View div = new View(h);
            div.setBackgroundColor(Ui.FILL);
            card.addView(div, new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f))));
            TextView b = Ui.text(h, labels[i], 17, colors[i], i == labels.length - 1 ? 600 : 400);
            b.setGravity(Gravity.CENTER);
            b.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
            Runnable r = actions[i];
            b.setOnClickListener(v -> { closeTop(); if (r != null) r.run(); });
            card.addView(b, new LinearLayout.LayoutParams(-1, Ui.dp(48)));
        }
        l.addView(card, new FrameLayout.LayoutParams(Ui.dp(282), -2, Gravity.CENTER));
        card.setScaleX(1.1f);
        card.setScaleY(1.1f);
        card.animate().scaleX(1f).scaleY(1f).setDuration(200).start();
        push(l, true);
    }

    // ---------- Pastas ----------

    private View folderLayer;
    private Item openFolder;
    private EditText folderTitle;

    void folder(Item f, View from) {
        ArrayList<AppInfo> apps = new ArrayList<>();
        for (String k : f.apps) { AppInfo a = h.model.app(k); if (a != null) apps.add(a); }
        openFolder = f;
        folderLayer = open(f.name, apps, f);
        folderFrom = from;
        zoomFolder(true, null);
    }

    private View folderFrom;

    /** A pasta abre crescendo a partir do ícone e fecha voltando para ele (como no iPhone). */
    private void zoomFolder(boolean in, Runnable end) {
        View from = folderFrom;
        if (!(folderLayer instanceof ViewGroup) || ((ViewGroup) folderLayer).getChildCount() == 0 || from == null || !from.isAttachedToWindow()) {
            if (end != null) end.run();
            return;
        }
        View content = ((ViewGroup) folderLayer).getChildAt(0);
        int[] a = new int[2], b = new int[2];
        from.getLocationOnScreen(a);
        h.overlays.getLocationOnScreen(b);
        content.setPivotX(a[0] - b[0] + from.getWidth() / 2f);
        content.setPivotY(a[1] - b[1] + from.getHeight() / 2f);
        android.view.animation.DecelerateInterpolator di = new android.view.animation.DecelerateInterpolator(2f);
        if (in) {
            content.setScaleX(0.2f);
            content.setScaleY(0.2f);
            content.animate().scaleX(1f).scaleY(1f).setInterpolator(di).setDuration(280).start();
        } else {
            content.animate().scaleX(0.2f).scaleY(0.2f).setInterpolator(new android.view.animation.AccelerateInterpolator(1.6f))
                .setDuration(180).withEndAction(end).start();
        }
    }

    /** Categoria da Biblioteca: tela inteira desfocada, título no alto e os apps em 4 colunas, sem quadro. */
    void category(String name, List<AppInfo> apps) { open(name, apps, null); }

    /** Pasta (f != null, nome editável) ou categoria da Biblioteca: tela inteira desfocada,
     *  título no alto e os apps soltos em 4 colunas, sem quadro (como no iPhone). */
    private View open(String title, List<AppInfo> apps, Item f) {
        FrameLayout l = layer(0x40000000);
        ScrollView sv = new ScrollView(h);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        LinearLayout col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(12), h.topInset + Ui.dp(28), Ui.dp(12), h.bottomInset + Ui.dp(40));
        TextView t;
        if (f != null) {
            EditText e = new EditText(h);
            e.setText(title);
            e.setBackground(null);
            e.setSingleLine();
            e.setImeOptions(EditorInfo.IME_ACTION_DONE);
            e.setOnEditorActionListener((v, a, ev) -> { commitFolderName(); h.hideKeyboard(); e.clearFocus(); return true; });
            folderTitle = e;
            t = e;
        } else {
            t = new TextView(h);
            t.setText(title);
            folderTitle = null;
        }
        t.setTextSize(30);
        t.setTextColor(Ui.WHITE);
        t.setTypeface(android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, 700, false));
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 0, 0, Ui.dp(26));
        Ui.shadow(t);
        col.addView(t, new LinearLayout.LayoutParams(-1, -2));
        int cw = (h.screenW - Ui.dp(24)) / 4, ch = h.iconPx + Ui.dp(40);
        LinearLayout row = null;
        for (int i = 0; i < apps.size(); i++) {
            if (i % 4 == 0) {
                row = new LinearLayout(h);
                col.addView(row);
            }
            AppInfo a = apps.get(i);
            IconView iv = new IconView(h, Item.app(a.key), true);
            iv.onTap = () -> { closeAll(); h.launch(a, iv.img); };
            if (f != null) iv.onLong = () -> { Ui.haptic(iv); folderAppMenu(iv, f, a); h.pendingFolderDrag(iv, f, a.key); };
            else iv.onLong = () -> { Ui.haptic(iv); libraryMenu(iv.img, a); };
            row.addView(iv, new LinearLayout.LayoutParams(cw, ch));
        }
        sv.addView(col);
        // Toque fora dos ícones fecha (como no iPhone)
        col.setOnClickListener(v -> closeTop());
        l.addView(sv, new FrameLayout.LayoutParams(-1, -1));
        col.setScaleX(0.92f);
        col.setScaleY(0.92f);
        col.animate().scaleX(1f).scaleY(1f).setDuration(220).start();
        push(l, true);
        return l;
    }

    private void commitFolderName() {
        if (openFolder == null || folderTitle == null) return;
        String n = folderTitle.getText().toString().trim();
        if (!n.isEmpty() && !n.equals(openFolder.name)) {
            openFolder.name = n;
            h.model.save();
            h.refreshAll();
        }
    }

    private void folderAppMenu(IconView iv, Item f, AppInfo a) {
        ArrayList<Entry> e = new ArrayList<>();
        addShortcuts(e, a);
        e.add(new Entry(Tr.t("Tirar da Pasta"), "⇱", null, Ui.TEXT, () -> {
            f.apps.remove(a.key);
            List<Item> l = h.model.listOf(f);
            if (l == null) l = h.model.pages.get(0);
            int i = l.indexOf(f);
            if (l == h.model.dock) l = h.model.pages.get(0);
            l.add(Math.max(0, i + 1), Item.app(a.key));
            h.model.normalize();
            h.model.save();
            closeAll();
            h.refreshAll();
        }));
        e.add(new Entry(Tr.t("Informações do App"), "ⓘ", null, Ui.TEXT, () -> h.appDetails(a)));
        e.add(new Entry(Tr.t("Excluir App"), "⊖", null, Ui.RED, () -> h.uninstall(a)));
        menu(iv.img, e, a.icon);
    }

    // ---------- Busca (deslizar para baixo) ----------

    private View spotlight;
    private EditText field;
    private LinearLayout results;
    private ScrollView resultsScroll;
    private Runnable firstAction;

    static final String[][] SETTINGS = {
        {Tr.t("Wi-Fi"), Settings.ACTION_WIFI_SETTINGS, "wifi internet rede"},
        {Tr.t("Bluetooth"), Settings.ACTION_BLUETOOTH_SETTINGS, "fone relogio"},
        {Tr.t("Rede e internet"), Settings.ACTION_WIRELESS_SETTINGS, "dados moveis chip sim 5g roteador hotspot ponto de acesso"},
        {Tr.t("Bateria"), Intent.ACTION_POWER_USAGE_SUMMARY, "energia carga"},
        {Tr.t("Tela"), Settings.ACTION_DISPLAY_SETTINGS, "brilho modo escuro fonte"},
        {Tr.t("Som e vibração"), Settings.ACTION_SOUND_SETTINGS, "volume toque vibrar"},
        {Tr.t("Notificações"), "android.settings.NOTIFICATION_SETTINGS", "avisos"},
        {Tr.t("Não perturbe"), "android.settings.ZEN_MODE_SETTINGS", "silencio foco"},
        {Tr.t("Apps"), Settings.ACTION_APPLICATION_SETTINGS, "aplicativos"},
        {Tr.t("Apps padrão"), Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS, "navegador padrao"},
        {Tr.t("Tela inicial padrão"), Settings.ACTION_HOME_SETTINGS, "launcher"},
        {Tr.t("Armazenamento"), Settings.ACTION_INTERNAL_STORAGE_SETTINGS, "espaco memoria"},
        {Tr.t("Localização"), Settings.ACTION_LOCATION_SOURCE_SETTINGS, "gps"},
        {Tr.t("Segurança"), Settings.ACTION_SECURITY_SETTINGS, "senha bloqueio digital"},
        {Tr.t("Privacidade"), Settings.ACTION_PRIVACY_SETTINGS, "permissoes"},
        {Tr.t("Contas"), Settings.ACTION_SYNC_SETTINGS, "google sincronizar"},
        {Tr.t("Acessibilidade"), Settings.ACTION_ACCESSIBILITY_SETTINGS, ""},
        {Tr.t("Idiomas"), Settings.ACTION_LOCALE_SETTINGS, "idioma lingua"},
        {Tr.t("Teclado"), Settings.ACTION_INPUT_METHOD_SETTINGS, ""},
        {Tr.t("Data e hora"), Settings.ACTION_DATE_SETTINGS, "relogio fuso"},
        {Tr.t("Modo avião"), Settings.ACTION_AIRPLANE_MODE_SETTINGS, "aviao"},
        {Tr.t("NFC"), Settings.ACTION_NFC_SETTINGS, "pagamento aproximacao"},
        {Tr.t("Uso de dados"), Settings.ACTION_DATA_USAGE_SETTINGS, "consumo"},
        {Tr.t("Papel de parede"), Intent.ACTION_SET_WALLPAPER, "fundo tema"},
        {Tr.t("Opções do desenvolvedor"), Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS, "dev usb depuracao"},
        {Tr.t("Sobre o telefone"), Settings.ACTION_DEVICE_INFO_SETTINGS, "versao android"},
        {Tr.t("Configurações"), Settings.ACTION_SETTINGS, "ajustes"},
    };

    void spotlight() {
        if (spotlight != null) return;
        FrameLayout l = layer(Ui.DIM);
        LinearLayout col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(14), h.topInset + Ui.dp(10), Ui.dp(14), 0);
        LinearLayout bar = new LinearLayout(h);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        field = new EditText(h);
        field.setHint(Tr.t("Pesquisar"));
        field.setHintTextColor(Ui.TEXT2);
        field.setTextColor(Ui.TEXT);
        field.setTextSize(17);
        field.setSingleLine();
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        field.setImeOptions(EditorInfo.IME_ACTION_GO);
        field.setBackground(Ui.glass(12));
        field.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        field.setCompoundDrawablePadding(Ui.dp(8));
        bar.addView(field, new LinearLayout.LayoutParams(0, Ui.dp(42), 1));
        TextView cancel = Ui.text(h, Tr.t("Cancelar"), 16, Ui.TEXT, 500);
        cancel.setPadding(Ui.dp(14), Ui.dp(10), Ui.dp(4), Ui.dp(10));
        cancel.setOnClickListener(v -> closeTop());
        bar.addView(cancel);
        col.addView(bar);
        resultsScroll = new ScrollView(h);
        resultsScroll.setVerticalScrollBarEnabled(false);
        resultsScroll.setClipToPadding(false);
        results = new LinearLayout(h);
        results.setOrientation(LinearLayout.VERTICAL);
        results.setPadding(0, Ui.dp(6), 0, Ui.dp(24));
        resultsScroll.addView(results);
        // Toque fora dos resultados fecha a busca
        resultsScroll.setOnTouchListener(new View.OnTouchListener() {
            float y0;
            @Override public boolean onTouch(View v, android.view.MotionEvent e) {
                if (e.getActionMasked() == android.view.MotionEvent.ACTION_DOWN) y0 = e.getY();
                if (e.getActionMasked() == android.view.MotionEvent.ACTION_UP && Math.abs(e.getY() - y0) < Ui.dp(8)
                        && e.getY() + v.getScrollY() > results.getHeight()) closeTop();
                return false;
            }
        });
        col.addView(resultsScroll, new LinearLayout.LayoutParams(-1, -1));
        col.setClickable(true);
        l.addView(col, new FrameLayout.LayoutParams(-1, -1));
        field.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void afterTextChanged(Editable s) { refreshSearch(); }
        });
        field.setOnEditorActionListener((v, a, e) -> {
            if (firstAction != null) firstAction.run();
            return true;
        });
        spotlight = l;
        push(l, true);
        col.setTranslationY(-Ui.dp(30));
        col.animate().translationY(0).setDuration(220).start();
        refreshSearch();
        field.requestFocus();
        h.ui.postDelayed(() -> {
            if (field != null) h.getSystemService(InputMethodManager.class).showSoftInput(field, 0);
        }, 120);
    }

    void onIme(int ime) {
        if (convBar != null && convBar.isAttachedToWindow()) convBar.setTranslationY(-Math.max(0, ime - h.bottomInset));
        if (resultsScroll != null) resultsScroll.setPadding(0, 0, 0, ime);
    }

    void refreshSearch() {
        if (spotlight == null || results == null) return;
        results.removeAllViews();
        firstAction = null;
        String q = field.getText().toString().trim();
        String nq = Ui.norm(q);
        if (q.isEmpty()) {
            List<AppInfo> sug = h.model.mostUsed(8);
            if (sug.isEmpty()) sug = h.model.recent(8);
            section(Tr.t("Sugestões de Apps"));
            results.addView(appGrid(sug));
            return;
        }
        Double calc = Calc.eval(q);
        if (calc != null) {
            String r = Calc.format(calc);
            section(Tr.t("Calculadora"));
            LinearLayout c = card();
            TextView expr = Ui.text(h, q, 14, Ui.TEXT2, 400);
            expr.setPadding(Ui.dp(16), Ui.dp(14), Ui.dp(16), Ui.dp(2));
            TextView val = Ui.text(h, "= " + r, 30, Ui.TEXT, 600);
            val.setPadding(Ui.dp(16), Ui.dp(4), Ui.dp(16), Ui.dp(14));
            c.addView(expr);
            c.addView(val);
            Runnable copy = () -> {
                h.getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("resultado", r));
                Toast.makeText(h, Tr.t("Resultado copiado"), Toast.LENGTH_SHORT).show();
            };
            c.setOnClickListener(v -> copy.run());
            results.addView(c);
            firstAction = copy;
        }
        ArrayList<AppInfo> apps = new ArrayList<>();
        ArrayList<Integer> score = new ArrayList<>();
        for (AppInfo a : h.model.visibleApps()) {
            String n = Ui.norm(a.label);
            int s = n.startsWith(nq) ? 3 : n.contains(" " + nq) ? 2 : n.contains(nq) ? 1 : 0;
            if (s == 0 && nq.length() >= 3 && Ui.norm(a.category).startsWith(nq)) s = 1;
            if (s > 0) { apps.add(a); score.add(s * 1000); }
        }
        ArrayList<Integer> order = new ArrayList<>();
        for (int i = 0; i < apps.size(); i++) order.add(i);
        order.sort((x, y) -> score.get(x).intValue() != score.get(y).intValue() ? score.get(y) - score.get(x)
            : Long.compare(apps.get(y).usage, apps.get(x).usage));
        ArrayList<AppInfo> top = new ArrayList<>();
        for (int i = 0; i < Math.min(8, order.size()); i++) top.add(apps.get(order.get(i)));
        if (!top.isEmpty()) {
            section(Tr.t("Apps"));
            results.addView(appGrid(top));
            AppInfo first = top.get(0);
            if (firstAction == null) firstAction = () -> { closeAll(); h.launch(first, null); };
        }
        // Contatos
        if (h.checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED) {
            LinearLayout c = null;
            try (Cursor cur = h.getContentResolver().query(
                    Uri.withAppendedPath(ContactsContract.Contacts.CONTENT_FILTER_URI, Uri.encode(q)),
                    new String[]{ContactsContract.Contacts._ID, ContactsContract.Contacts.LOOKUP_KEY, ContactsContract.Contacts.DISPLAY_NAME_PRIMARY},
                    null, null, ContactsContract.Contacts.TIMES_CONTACTED + " DESC")) {
                int n = 0;
                while (cur != null && cur.moveToNext() && n++ < 5) {
                    if (c == null) { section(Tr.t("Contatos")); c = card(); results.addView(c); }
                    String name = cur.getString(2);
                    Uri uri = ContactsContract.Contacts.getLookupUri(cur.getLong(0), cur.getString(1));
                    row(c, initials(name), name, () -> {
                        closeAll();
                        try { h.startActivity(new Intent(Intent.ACTION_VIEW, uri)); } catch (Exception ignored) { }
                    });
                }
            } catch (Exception ignored) {
            }
        }
        // Agenda: eventos com a palavra no título (30 dias para trás, 90 para a frente)
        if (nq.length() >= 2 && h.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED) {
            LinearLayout ac = null;
            long now = System.currentTimeMillis();
            Uri.Builder ub = android.provider.CalendarContract.Instances.CONTENT_URI.buildUpon();
            android.content.ContentUris.appendId(ub, now - 30 * 86_400_000L);
            android.content.ContentUris.appendId(ub, now + 90 * 86_400_000L);
            try (Cursor cur = h.getContentResolver().query(ub.build(), new String[]{android.provider.CalendarContract.Instances.EVENT_ID,
                    android.provider.CalendarContract.Instances.BEGIN, android.provider.CalendarContract.Instances.TITLE},
                android.provider.CalendarContract.Instances.VISIBLE + "=1 AND " + android.provider.CalendarContract.Instances.TITLE + " LIKE ?",
                new String[]{"%" + q + "%"}, android.provider.CalendarContract.Instances.BEGIN + " ASC")) {
                // Primeiro os próximos; se faltar, os que já passaram (mais recentes)
                ArrayList<long[]> next = new ArrayList<>(), past = new ArrayList<>();
                ArrayList<String> nt = new ArrayList<>(), pt = new ArrayList<>();
                while (cur != null && cur.moveToNext()) {
                    long[] e = {cur.getLong(0), cur.getLong(1)};
                    if (e[1] >= now - 3600_000L) { if (next.size() < 5) { next.add(e); nt.add(cur.getString(2)); } }
                    else { past.add(0, e); pt.add(0, cur.getString(2)); }
                }
                for (int i = 0; i < past.size() && next.size() < 5; i++) { next.add(past.get(i)); nt.add(pt.get(i)); }
                java.text.SimpleDateFormat df = new java.text.SimpleDateFormat(Tr.PT ? "EEE, d MMM · HH:mm" : "EEE, MMM d · HH:mm", Tr.loc());
                for (int i = 0; i < next.size(); i++) {
                    if (ac == null) { section(Tr.t("Agenda")); ac = card(); results.addView(ac); }
                    long id = next.get(i)[0], begin = next.get(i)[1];
                    row(ac, "📅", (nt.get(i) == null ? Tr.t("(sem título)") : nt.get(i)) + "  ·  " + df.format(new java.util.Date(begin)), () -> {
                        closeAll();
                        try {
                            h.startActivity(new Intent(Intent.ACTION_VIEW, android.content.ContentUris.withAppendedId(android.provider.CalendarContract.Events.CONTENT_URI, id))
                                .putExtra(android.provider.CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin));
                        } catch (Exception ignored) { }
                    });
                }
            } catch (Exception ignored) {
            }
        }
        // Conversas: nome da conversa ou trecho de mensagem
        if (nq.length() >= 2) {
            LinearLayout cc = null;
            int nc = 0;
            for (TreeStore.Conv cv : TreeStore.list(null, false)) {
                if (nc >= 5) break;
                String hit = null;
                if (Ui.norm(cv.title).contains(nq)) hit = cv.msgs.isEmpty() ? "" : cv.msgs.get(cv.msgs.size() - 1).text;
                else for (int i = cv.msgs.size() - 1; i >= 0; i--) if (Ui.norm(cv.msgs.get(i).text).contains(nq)) { hit = cv.msgs.get(i).text; break; }
                if (hit == null) continue;
                if (cc == null) { section(Tr.t("Conversas")); cc = card(); results.addView(cc); }
                nc++;
                row(cc, "💬", cv.title + (hit.isEmpty() ? "" : "  ·  " + hit), () -> { closeAll(); conversation(cv); });
            }
        }
        // Ajustes do Orbe Início (Rotinas, Papel de parede, Gestos…)
        String[][] orbe = {{"rotinas", Tr.t("Rotinas"), "foco focus aula dormir trabalho"}, {"papel", Tr.t("Papel de parede"), "wallpaper fundo foto"},
            {"aparencia", Tr.t("Aparência"), "modo escuro claro icones tingido transparente"}, {"vidro", Tr.t("Vidro e movimento"), "transparencia fosco cena espacial escurecer"},
            {"gestos", Tr.t("Gestos"), "desenho dois dedos"}, {"copia", Tr.t("Cópia de segurança"), "backup restaurar"},
            {"tela", Tr.t("Tela de Início"), "grade pesquisar"}, {"icones", Tr.t("Ícones e nomes"), "tamanho nomes"}};
        LinearLayout oc = null;
        for (String[] o : orbe) {
            if (!Ui.norm(o[1]).contains(nq) && !(nq.length() >= 3 && Ui.norm(o[2]).contains(nq))) continue;
            if (oc == null) { section("✦  Orbe"); oc = card(); results.addView(oc); }
            row(oc, "✦", o[1], () -> { closeAll(); h.setEditing(true); settingsPage(o[0]); });
        }
        // Configurações
        LinearLayout sc = null;
        int ns = 0;
        for (String[] s : SETTINGS) {
            if (ns >= 4) break;
            if (!Ui.norm(s[0]).contains(nq) && !Ui.norm(s[2]).contains(nq)) continue;
            if (sc == null) { section(Tr.t("Configurações")); sc = card(); results.addView(sc); }
            ns++;
            String action = s[1];
            row(sc, "⚙", s[0], () -> {
                closeAll();
                try { h.startActivity(new Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (Exception e) {
                    Toast.makeText(h, Tr.t("Não disponível neste celular"), Toast.LENGTH_SHORT).show();
                }
            });
        }
        // Web e Play Store
        section(Tr.t("Mais"));
        LinearLayout w = card();
        results.addView(w);
        Runnable web = () -> {
            closeAll();
            Intent i = new Intent(Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, q);
            try { h.startActivity(i); } catch (Exception e) {
                h.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(q))));
            }
        };
        row(w, "⌕", Tr.t("Pesquisar na web: “") + q + "”", web);
        row(w, "▶", Tr.t("Buscar “") + q + Tr.t("” na Play Store"), () -> {
            closeAll();
            try { h.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("market://search?q=" + Uri.encode(q)))); } catch (Exception ignored) { }
        });
        if (h.checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED)
            row(w, "☺", Tr.t("Buscar também nos contatos"), () -> h.requestPermissions(new String[]{Manifest.permission.READ_CONTACTS}, Home.REQ_CONTACTS));
        if (firstAction == null) firstAction = web;
    }

    private static String initials(String n) {
        if (n == null || n.isEmpty()) return "?";
        String[] p = n.trim().split("\\s+");
        String s = p[0].substring(0, 1);
        if (p.length > 1) s += p[p.length - 1].substring(0, 1);
        return s.toUpperCase();
    }

    private void section(String title) {
        TextView t = Ui.text(h, title, 15, Ui.TEXT2, 700);
        t.setPadding(Ui.dp(6), Ui.dp(18), 0, Ui.dp(8));
        Ui.shadow(t);
        results.addView(t);
    }

    private LinearLayout card() {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.glass(16));
        Ui.roundClip(c, 16);
        return c;
    }

    private void row(LinearLayout card, String glyph, String text, Runnable run) {
        if (card.getChildCount() > 0) {
            View d = new View(h);
            d.setBackgroundColor(Ui.SEP);
            LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f)));
            dl.leftMargin = Ui.dp(60);
            card.addView(d, dl);
        }
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(12), 0, Ui.dp(14), 0);
        r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
        TextView g = Ui.text(h, glyph, 15, Ui.TEXT, 600);
        g.setGravity(Gravity.CENTER);
        g.setBackground(Ui.rounded(Ui.FILL2, 17));
        r.addView(g, new LinearLayout.LayoutParams(Ui.dp(34), Ui.dp(34)));
        TextView t = Ui.text(h, text, 16, Ui.TEXT, 400);
        t.setSingleLine();
        t.setEllipsize(TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
        tl.leftMargin = Ui.dp(14);
        r.addView(t, tl);
        r.setOnClickListener(v -> run.run());
        card.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(52)));
    }

    private View appGrid(List<AppInfo> apps) {
        LinearLayout c = card();
        c.setPadding(0, Ui.dp(12), 0, Ui.dp(4));
        int cw = (h.screenW - Ui.dp(28)) / 4, ch = h.iconPx + Ui.dp(32);
        LinearLayout row = null;
        for (int i = 0; i < apps.size(); i++) {
            if (i % 4 == 0) { row = new LinearLayout(h); c.addView(row); }
            AppInfo a = apps.get(i);
            IconView iv = new IconView(h, Item.app(a.key), true);
            iv.onTap = () -> { closeAll(); h.launch(a, iv.img); };
            iv.onLong = () -> { Ui.haptic(iv); libraryMenu(iv.img, a); };
            row.addView(iv, new LinearLayout.LayoutParams(cw, ch));
        }
        return c;
    }

    // ---------- Adicionar (+): widgets, apps e pastas ----------

    /** Folha que sobe de baixo com título e um "✕"; devolve o conteúdo (abaixo do título). */
    private LinearLayout sheet(String title, boolean blur) {
        FrameLayout l = layer(0x40000000);
        LinearLayout sheet = new LinearLayout(h);
        sheet.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable g = new GradientDrawable();
        // Folha por cima de outra folha (Ajustes › Rotinas › …): opaca, senão o texto de baixo aparece através
        g.setColor(stack.isEmpty() ? Ui.SHEET : Ui.SHEET | 0xFF000000);
        float r = Ui.dp(28);
        g.setCornerRadii(new float[]{r, r, r, r, 0, 0, 0, 0});
        sheet.setBackground(g);
        sheet.setClickable(true);
        LinearLayout head = new LinearLayout(h);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(Ui.dp(22), Ui.dp(20), Ui.dp(16), Ui.dp(10));
        TextView t = Ui.text(h, title, 26, Ui.TEXT, 700);
        head.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView x = Ui.text(h, "✕", 17, Ui.TEXT2, 600);
        x.setGravity(Gravity.CENTER);
        x.setBackground(Ui.rounded(Ui.FILL, 16));
        x.setOnClickListener(v -> closeTop());
        head.addView(x, new LinearLayout.LayoutParams(Ui.dp(32), Ui.dp(32)));
        sheet.addView(head);
        FrameLayout.LayoutParams sl = new FrameLayout.LayoutParams(-1, (int) (h.screenH * 0.88f), Gravity.BOTTOM);
        l.addView(sheet, sl);
        sheet.setTranslationY(Ui.dp(80));
        sheet.animate().translationY(0).setDuration(240).start();
        push(l, blur);
        return sheet;
    }

    private ScrollView scroller(LinearLayout into) {
        ScrollView sv = new ScrollView(h);
        sv.setClipToPadding(false);
        LinearLayout list = into;
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(Ui.dp(16), 0, Ui.dp(16), h.bottomInset + Ui.dp(24));
        sv.addView(list);
        return sv;
    }

    // ---------- Apps ocultos (depois da digital) ----------

    void hidden() {
        List<AppInfo> apps = h.model.hiddenApps();
        if (apps.isEmpty()) {
            alert(Tr.t("Nenhum app oculto"), Tr.t("Para ocultar, segure um app e toque em Ocultar App."), new String[]{"OK"},
                new int[]{Ui.BLUE}, new Runnable[]{null});
            return;
        }
        open(Tr.t("Apps Ocultos"), apps, null);
    }

    // ---------- Mover selecionados ----------

    void move() {
        int n = h.selected.size();
        LinearLayout sheet = sheet(n == 1 ? Tr.t("Mover 1 item") : Tr.t("Mover ") + n + Tr.t(" itens"), false);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        // Pasta nova
        LinearLayout nf = new LinearLayout(h);
        nf.setGravity(Gravity.CENTER_VERTICAL);
        EditText name = searchField(Tr.t("Nome da pasta nova"));
        name.setText(Tr.t("Nova Pasta"));
        nf.addView(name, new LinearLayout.LayoutParams(0, Ui.dp(42), 1));
        TextView mk = Ui.text(h, Tr.t("Criar pasta"), 14, Ui.WHITE, 700);
        mk.setGravity(Gravity.CENTER);
        mk.setBackground(Ui.rounded(Ui.BLUE, 20));
        mk.setOnClickListener(v -> {
            String s = name.getText().toString().trim();
            closeAll();
            h.moveSelected(null, s.isEmpty() ? Tr.t("Pasta") : s, null);
        });
        LinearLayout.LayoutParams ml = new LinearLayout.LayoutParams(Ui.dp(116), Ui.dp(42));
        ml.leftMargin = Ui.dp(10);
        nf.addView(mk, ml);
        list.addView(nf);
        // Pastas que já existem
        ArrayList<Item> folders = new ArrayList<>();
        for (List<Item> p : h.model.pages) for (Item i : p) if (i.type == Item.FOLDER) folders.add(i);
        for (Item i : h.model.dock) if (i.type == Item.FOLDER) folders.add(i);
        if (!folders.isEmpty()) {
            TextView t = Ui.text(h, Tr.t("Para uma pasta"), 15, Ui.TEXT2, 700);
            t.setPadding(Ui.dp(4), Ui.dp(20), 0, Ui.dp(8));
            list.addView(t);
            LinearLayout c = card();
            list.addView(c);
            for (Item f : folders) {
                ImageView ic = new ImageView(h);
                ic.setImageBitmap(Icons.folder(h.model, f, h.iconPx));
                pickRow(c, ic, f.name + "  ·  " + f.apps.size() + Tr.t(" apps"), () -> { closeAll(); h.moveSelected(f, null, null); });
            }
        }
        // Páginas
        TextView t = Ui.text(h, Tr.t("Para uma página"), 15, Ui.TEXT2, 700);
        t.setPadding(Ui.dp(4), Ui.dp(20), 0, Ui.dp(8));
        list.addView(t);
        LinearLayout c = card();
        list.addView(c);
        List<ArrayList<Item>> vis = h.model.visiblePages();
        for (int i = 0; i < vis.size(); i++) {
            ArrayList<Item> pg = vis.get(i);
            TextView num = Ui.text(h, String.valueOf(i + 1), 16, Ui.TEXT, 700);
            num.setGravity(Gravity.CENTER);
            num.setBackground(Ui.rounded(Ui.FILL2, 10));
            pickRow(c, num, Tr.t("Página ") + (i + 1) + "  ·  " + pg.size() + Tr.t(" itens"), () -> { closeAll(); h.moveSelected(null, null, pg); });
        }
        TextView plus = Ui.text(h, "+", 20, Ui.WHITE, 700);
        plus.setGravity(Gravity.CENTER);
        plus.setBackground(Ui.rounded(Ui.BLUE, 10));
        pickRow(c, plus, Tr.t("Página nova"), () -> {
            closeAll();
            ArrayList<Item> pg = new ArrayList<>();
            h.model.pages.add(pg);
            h.moveSelected(null, null, pg);
        });
    }

    private void pickRow(LinearLayout card, View icon, String text, Runnable run) {
        if (card.getChildCount() > 0) {
            View d = new View(h);
            d.setBackgroundColor(Ui.SEP);
            LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f)));
            dl.leftMargin = Ui.dp(62);
            card.addView(d, dl);
        }
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(12), 0, Ui.dp(14), 0);
        r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
        r.addView(icon, new LinearLayout.LayoutParams(Ui.dp(36), Ui.dp(36)));
        // "Título\nexplicação": a explicação vai embaixo, menor e cinza
        int nl = text.indexOf('\n');
        LinearLayout col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        TextView t = Ui.text(h, nl < 0 ? text : text.substring(0, nl), 16, Ui.TEXT, nl < 0 ? 400 : 600);
        t.setSingleLine();
        t.setEllipsize(TextUtils.TruncateAt.END);
        col.addView(t);
        if (nl >= 0) {
            TextView sub = Ui.text(h, text.substring(nl + 1), 13, Ui.TEXT2, 400);
            sub.setMaxLines(2);
            sub.setEllipsize(TextUtils.TruncateAt.END);
            sub.setPadding(0, Ui.dp(2), 0, 0);
            col.addView(sub);
        }
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
        tl.leftMargin = Ui.dp(14);
        r.addView(col, tl);
        r.setOnClickListener(v -> run.run());
        if (nl >= 0) {
            r.setPadding(Ui.dp(12), Ui.dp(10), Ui.dp(14), Ui.dp(10));
            r.setMinimumHeight(Ui.dp(64));
            card.addView(r, new LinearLayout.LayoutParams(-1, -2));
        } else card.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
    }

    // ---------- Editar Páginas (toque nos pontinhos no modo de edição) ----------

    void pages() {
        LinearLayout sheet = sheet(Tr.t("Editar Páginas"), true);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        fillPages(list);
    }

    private void fillPages(LinearLayout list) {
        list.removeAllViews();
        TextView hint = Ui.text(h, Tr.t("Desmarque para esconder uma página (os apps continuam na Biblioteca). As setas mudam a ordem."),
            13, Ui.TEXT2, 400);
        hint.setLineSpacing(0, 1.2f);
        hint.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(12));
        list.addView(hint);
        int tw = (h.screenW - Ui.dp(32) - Ui.dp(14)) / 2;
        int th = Math.round(tw * h.screenH / (float) h.screenW * 0.78f);
        LinearLayout row = null;
        for (int i = 0; i < h.model.pages.size(); i++) {
            ArrayList<Item> pg = h.model.pages.get(i);
            if (i % 2 == 0) {
                row = new LinearLayout(h);
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.bottomMargin = Ui.dp(16);
                list.addView(row, rl);
            }
            boolean shown = !h.model.hiddenPages.contains(pg);
            LinearLayout cell = new LinearLayout(h);
            cell.setOrientation(LinearLayout.VERTICAL);
            cell.setGravity(Gravity.CENTER_HORIZONTAL);
            PageThumb th0 = new PageThumb(h, pg);
            th0.setAlpha(shown ? 1f : 0.4f);
            cell.addView(th0, new LinearLayout.LayoutParams(tw, th));
            LinearLayout ctl = new LinearLayout(h);
            ctl.setGravity(Gravity.CENTER);
            ctl.setPadding(0, Ui.dp(8), 0, 0);
            int idx = i;
            TextView left = Ui.text(h, "◀", 15, i > 0 ? Ui.TEXT : Ui.FILL2, 600);
            left.setGravity(Gravity.CENTER);
            left.setOnClickListener(v -> { if (idx > 0) { java.util.Collections.swap(h.model.pages, idx, idx - 1); pagesChanged(list); } });
            TextView chk = Ui.text(h, "", 15, Ui.TEXT, 700);
            chk.setGravity(Gravity.CENTER);
            Ui.styleCheck(chk, shown ? 2 : 1);
            chk.setOnClickListener(v -> {
                if (shown) {
                    if (h.model.visiblePages().size() <= 1) {
                        Toast.makeText(h, Tr.t("Pelo menos uma página fica à mostra"), Toast.LENGTH_SHORT).show();
                        return;
                    }
                    h.model.hiddenPages.add(pg);
                } else h.model.hiddenPages.remove(pg);
                pagesChanged(list);
            });
            TextView right = Ui.text(h, "▶", 15, i < h.model.pages.size() - 1 ? Ui.TEXT : Ui.FILL2, 600);
            right.setGravity(Gravity.CENTER);
            right.setOnClickListener(v -> {
                if (idx < h.model.pages.size() - 1) { java.util.Collections.swap(h.model.pages, idx, idx + 1); pagesChanged(list); }
            });
            ctl.addView(left, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(32)));
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(Ui.dp(28), Ui.dp(28));
            cl.leftMargin = cl.rightMargin = Ui.dp(10);
            ctl.addView(chk, cl);
            ctl.addView(right, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(32)));
            cell.addView(ctl);
            TextView del = Ui.text(h, Tr.t("Apagar página"), 13, Ui.RED, 600);
            del.setPadding(0, Ui.dp(6), 0, 0);
            del.setGravity(Gravity.CENTER);
            del.setOnClickListener(v -> alert(Tr.t("Apagar a página ") + (idx + 1) + "?",
                Tr.t("Os apps continuam instalados, na Biblioteca de Apps. Widgets desta página são removidos."),
                new String[]{Tr.t("Apagar"), Tr.t("Cancelar")}, new int[]{Ui.RED, Ui.BLUE},
                new Runnable[]{() -> {
                    for (Item it : pg) for (int id : Home.idsOf(it)) try { h.host.deleteAppWidgetId(id); } catch (Exception ignored) { }
                    h.model.pages.remove(pg);
                    h.model.hiddenPages.remove(pg);
                    if (h.model.pages.isEmpty()) h.model.pages.add(new ArrayList<>());
                    pagesChanged(list);
                }, null}));
            cell.addView(del);
            LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(tw, -2);
            if (i % 2 == 1) pl.leftMargin = Ui.dp(14);
            row.addView(cell, pl);
        }
    }

    private void pagesChanged(LinearLayout list) {
        h.model.save();
        h.refreshAll();
        fillPages(list);
    }

    // ---------- Conversas (Tree): todas as mensagens juntas ----------

    private LinearLayout convList;
    private TreeStore.Conv openConv;
    private LinearLayout convMsgs;
    private ScrollView convScroll;
    private View convBar;
    private boolean onlyUnread;

    void conversations() {
        LinearLayout sheet = sheet(Tr.t("Conversas"), true);
        LinearLayout chips = new LinearLayout(h);
        chips.setPadding(Ui.dp(16), 0, Ui.dp(16), Ui.dp(8));
        sheet.addView(chips);
        convList = new LinearLayout(h);
        sheet.addView(scroller(convList), new LinearLayout.LayoutParams(-1, -1));
        Runnable chipsFill = new Runnable() {
            @Override public void run() {
                chips.removeAllViews();
                String[] names = {Tr.t("Todas"), Tr.t("Não lidas")};
                for (int k = 0; k < 2; k++) {
                    boolean on = (k == 1) == onlyUnread;
                    TextView c = Ui.text(h, names[k], 14, on ? Ui.SEL_FG : Ui.TEXT, 700);
                    c.setGravity(Gravity.CENTER);
                    c.setPadding(Ui.dp(16), 0, Ui.dp(16), 0);
                    c.setBackground(Ui.rounded(on ? Ui.SEL_BG : Ui.FILL, 16));
                    int kk = k;
                    Runnable me = this;
                    c.setOnClickListener(v -> { onlyUnread = kk == 1; me.run(); fillConversations(); });
                    LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, Ui.dp(34));
                    l.rightMargin = Ui.dp(8);
                    chips.addView(c, l);
                }
            }
        };
        chipsFill.run();
        fillConversations();
    }

    void treeChanged() {
        if (convList != null && convList.isAttachedToWindow()) fillConversations();
        if (convMsgs != null && convMsgs.isAttachedToWindow()) fillMessages();
    }

    private void fillConversations() {
        convList.removeAllViews();
        List<TreeStore.Conv> l = TreeStore.list(null, onlyUnread);
        if (!Badges.connected && TreeStore.convs.isEmpty()) {
            TextView t = Ui.text(h, Tr.t("Para juntar as conversas, o Orbe Início precisa do acesso às notificações. Toque aqui para permitir."),
                15, Ui.TEXT2, 500);
            t.setLineSpacing(0, 1.25f);
            t.setPadding(Ui.dp(4), Ui.dp(12), Ui.dp(4), 0);
            t.setOnClickListener(v -> h.askBadgeAccess());
            convList.addView(t);
            return;
        }
        if (l.isEmpty()) {
            TextView t = Ui.text(h, onlyUnread ? Tr.t("Nenhuma conversa não lida.") : Tr.t("As mensagens que chegarem aparecem aqui."), 15, Ui.TEXT2, 500);
            t.setPadding(Ui.dp(4), Ui.dp(12), Ui.dp(4), 0);
            convList.addView(t);
        }
        LinearLayout c = card();
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        for (TreeStore.Conv cv : l) {
            if (c.getChildCount() > 0) {
                View d = new View(h);
                d.setBackgroundColor(Ui.SEP);
                LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f)));
                dl.leftMargin = Ui.dp(70);
                c.addView(d, dl);
            }
            c.addView(convRow(cv));
        }
        if (!l.isEmpty()) convList.addView(c);
        List<TreeStore.Conv> sn = TreeStore.snoozed();
        if (!sn.isEmpty()) {
            TextView hd = Ui.text(h, Tr.t("ADIADAS"), 12, Ui.TEXT2, 700);
            hd.setPadding(Ui.dp(4), Ui.dp(18), 0, Ui.dp(8));
            convList.addView(hd);
            LinearLayout c2 = card();
            c2.setBackground(Ui.rounded(Ui.CARD, 16));
            for (TreeStore.Conv cv : sn) c2.addView(convRow(cv));
            convList.addView(c2);
        }
    }

    private View convRow(TreeStore.Conv cv) {
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(12), Ui.dp(10), Ui.dp(14), Ui.dp(10));
        r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
        r.addView(avatar(cv, 46), new LinearLayout.LayoutParams(Ui.dp(46), Ui.dp(46)));
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(12), 0, 0, 0);
        LinearLayout top = new LinearLayout(h);
        TextView n = Ui.text(h, cv.title, 16, Ui.TEXT, cv.unread > 0 ? 800 : 600);
        n.setSingleLine();
        n.setEllipsize(TextUtils.TruncateAt.END);
        top.addView(n, new LinearLayout.LayoutParams(0, -2, 1));
        top.addView(Ui.text(h, cv.snoozeUntil > System.currentTimeMillis() ? "⏰ " + hour(cv.snoozeUntil) : ago(cv.last), 12, Ui.TEXT2, 500));
        tx.addView(top);
        TreeStore.Msg m = cv.msgs.isEmpty() ? null : cv.msgs.get(cv.msgs.size() - 1);
        AppInfo a = h.model.byPackage(cv.pkg);
        String prev = (a != null ? a.label + " · " : "") + (m == null ? "" : (m.mine ? Tr.t("Você: ") : cv.group && m.sender != null ? m.sender + ": " : "") + m.text);
        TextView p = Ui.text(h, prev, 14, cv.unread > 0 ? Ui.TEXT : Ui.TEXT2, cv.unread > 0 ? 600 : 400);
        p.setSingleLine();
        p.setEllipsize(TextUtils.TruncateAt.END);
        p.setPadding(0, Ui.dp(3), 0, 0);
        tx.addView(p);
        r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (cv.unread > 0) {
            TextView u = Ui.text(h, String.valueOf(Math.min(99, cv.unread)), 12, Ui.WHITE, 800);
            u.setGravity(Gravity.CENTER);
            u.setMinWidth(Ui.dp(22));
            u.setPadding(Ui.dp(6), 0, Ui.dp(6), 0);
            u.setBackground(Ui.rounded(Ui.BLUE, 11));
            LinearLayout.LayoutParams ul = new LinearLayout.LayoutParams(-2, Ui.dp(22));
            ul.leftMargin = Ui.dp(8);
            r.addView(u, ul);
        }
        r.setOnClickListener(v -> conversation(cv));
        r.setOnLongClickListener(v -> { Ui.haptic(v); convMenu(cv); return true; });
        return r;
    }

    /** Foto da pessoa (ou iniciais) com o ícone do app no canto. */
    private View avatar(TreeStore.Conv cv, int sizeDp) {
        FrameLayout f = new FrameLayout(h);
        if (cv.avatar != null) {
            ImageView iv = new ImageView(h);
            iv.setImageBitmap(cv.avatar);
            iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
            iv.setBackground(Ui.rounded(Ui.FILL, sizeDp / 2f));
            iv.setClipToOutline(true);
            f.addView(iv, new FrameLayout.LayoutParams(-1, -1));
        } else {
            TextView t = Ui.text(h, initials(cv.title), sizeDp * 0.36f, Ui.TEXT, 700);
            t.setGravity(Gravity.CENTER);
            t.setBackground(Ui.rounded(Ui.FILL2, sizeDp / 2f));
            f.addView(t, new FrameLayout.LayoutParams(-1, -1));
        }
        AppInfo a = h.model.byPackage(cv.pkg);
        if (a != null) {
            ImageView ic = new ImageView(h);
            ic.setImageBitmap(a.icon);
            f.addView(ic, new FrameLayout.LayoutParams(Ui.dp(18), Ui.dp(18), Gravity.END | Gravity.BOTTOM));
        }
        return f;
    }

    private static String ago(long t) {
        if (t <= 0) return "";
        if (android.text.format.DateUtils.isToday(t)) return new java.text.SimpleDateFormat("HH:mm", Tr.loc()).format(new java.util.Date(t));
        return android.text.format.DateUtils.getRelativeTimeSpanString(t, System.currentTimeMillis(), android.text.format.DateUtils.DAY_IN_MILLIS).toString();
    }

    private static String hour(long t) {
        return new java.text.SimpleDateFormat(android.text.format.DateUtils.isToday(t) ? "HH:mm" : "EEE HH:mm",
            Tr.loc()).format(new java.util.Date(t));
    }

    private void convMenu(TreeStore.Conv cv) {
        ArrayList<Entry> e = new ArrayList<>();
        if (cv.snoozeUntil > System.currentTimeMillis())
            e.add(new Entry(Tr.t("Tirar do adiamento"), "⏰", null, Ui.TEXT, () -> { cv.snoozeUntil = 0; TreeStore.save(); TreeStore.changed(); }));
        else {
            e.add(new Entry(Tr.t("Lembrar daqui a 1 hora"), "⏰", null, Ui.TEXT, () -> snooze(cv, System.currentTimeMillis() + 3600_000L)));
            e.add(new Entry(Tr.t("Lembrar hoje às 20h"), "⏰", null, Ui.TEXT, () -> snooze(cv, at(20, false))));
            e.add(new Entry(Tr.t("Lembrar amanhã às 9h"), "⏰", null, Ui.TEXT, () -> snooze(cv, at(9, true))));
        }
        if (cv.unread > 0) e.add(new Entry(Tr.t("Marcar como lida"), "✓", null, Ui.TEXT, () -> TreeStore.markRead(h, cv)));
        e.add(new Entry(Tr.t("Abrir no app"), "↗", null, Ui.TEXT, () -> openConvApp(cv)));
        e.add(new Entry(Tr.t("Apagar das Conversas"), "⊖", null, Ui.RED, () -> TreeStore.delete(cv)));
        menu(convList != null && convList.isAttachedToWindow() ? convList : h.root, e, null);
    }

    private static long at(int hr, boolean tomorrow) {
        java.util.Calendar c = java.util.Calendar.getInstance();
        if (tomorrow) c.add(java.util.Calendar.DAY_OF_YEAR, 1);
        c.set(java.util.Calendar.HOUR_OF_DAY, hr);
        c.set(java.util.Calendar.MINUTE, 0);
        c.set(java.util.Calendar.SECOND, 0);
        if (!tomorrow && c.getTimeInMillis() < System.currentTimeMillis()) c.add(java.util.Calendar.DAY_OF_YEAR, 1);
        return c.getTimeInMillis();
    }

    /** Adiar: some da lista e, na hora, chega um lembrete "Responder Fulano". */
    private void snooze(TreeStore.Conv cv, long when) {
        cv.snoozeUntil = when;
        TreeStore.save();
        if (h.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            h.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 9);
        android.content.Intent i = new android.content.Intent(h, Lembrete.class).putExtra("titulo", cv.title);
        android.app.PendingIntent pi = android.app.PendingIntent.getBroadcast(h, cv.key.hashCode(), i,
            android.app.PendingIntent.FLAG_IMMUTABLE | android.app.PendingIntent.FLAG_UPDATE_CURRENT);
        h.getSystemService(android.app.AlarmManager.class).setAndAllowWhileIdle(android.app.AlarmManager.RTC_WAKEUP, when, pi);
        Toast.makeText(h, Tr.t("Vou lembrar às ") + hour(when), Toast.LENGTH_SHORT).show();
        TreeStore.changed();
    }

    private void openConvApp(TreeStore.Conv cv) {
        closeAll();
        try { if (cv.open != null) { cv.open.send(); return; } } catch (Exception ignored) { }
        android.content.Intent i = h.getPackageManager().getLaunchIntentForPackage(cv.pkg);
        if (i != null) h.startActivity(i);
    }

    /** Conversa aberta: balões, responder pela notificação do app, menu ⋯. */
    void conversation(TreeStore.Conv cv) {
        openConv = cv;
        LinearLayout sheet = sheet(cv.title, true);
        AppInfo a = h.model.byPackage(cv.pkg);
        TextView sub = Ui.text(h, (a != null ? a.label : cv.pkg) + Tr.t("  ·  ⋯ mais opções"), 13, Ui.TEXT2, 600);
        sub.setPadding(Ui.dp(22), 0, 0, Ui.dp(6));
        sub.setOnClickListener(v -> convMenu(cv));
        sheet.addView(sub);
        convScroll = new ScrollView(h);
        convScroll.setVerticalScrollBarEnabled(false);
        convMsgs = new LinearLayout(h);
        convMsgs.setOrientation(LinearLayout.VERTICAL);
        convMsgs.setPadding(Ui.dp(14), 0, Ui.dp(14), Ui.dp(10));
        convScroll.addView(convMsgs);
        sheet.addView(convScroll, new LinearLayout.LayoutParams(-1, 0, 1));
        LinearLayout bar = new LinearLayout(h);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(Ui.dp(14), Ui.dp(6), Ui.dp(14), h.bottomInset + Ui.dp(12));
        EditText e = searchField(cv.reply != null ? Tr.t("Responder") : Tr.t("Abra o app para responder"));
        e.setEnabled(cv.reply != null);
        e.setImeOptions(EditorInfo.IME_ACTION_SEND);
        e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        bar.addView(e, new LinearLayout.LayoutParams(0, Ui.dp(44), 1));
        TextView send = Ui.text(h, cv.reply != null ? "↑" : "↗", 20, Ui.WHITE, 800);
        send.setGravity(Gravity.CENTER);
        send.setBackground(Ui.rounded(Ui.BLUE, 22));
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(Ui.dp(44), Ui.dp(44));
        sl.leftMargin = Ui.dp(8);
        bar.addView(send, sl);
        Runnable go = () -> {
            if (cv.reply == null) { openConvApp(cv); return; }
            String t = e.getText().toString().trim();
            if (t.isEmpty()) return;
            if (TreeStore.reply(h, cv, t)) e.setText("");
            else Toast.makeText(h, Tr.t("O app não deixou responder daqui. Abra a conversa no app."), Toast.LENGTH_LONG).show();
        };
        send.setOnClickListener(v -> go.run());
        e.setOnEditorActionListener((v, act, ev) -> { go.run(); return true; });
        sheet.addView(bar);
        convBar = bar;
        TreeStore.markRead(h, cv);
        fillMessages();
    }

    private void fillMessages() {
        if (convMsgs == null || openConv == null) return;
        convMsgs.removeAllViews();
        java.text.SimpleDateFormat hm = new java.text.SimpleDateFormat("HH:mm", Tr.loc());
        String lastDay = "";
        for (TreeStore.Msg m : openConv.msgs) {
            String day = android.text.format.DateUtils.isToday(m.time) ? Tr.t("Hoje")
                : new java.text.SimpleDateFormat(Tr.date("d 'de' MMMM"), Tr.loc()).format(new java.util.Date(m.time));
            if (!day.equals(lastDay)) {
                lastDay = day;
                TextView d = Ui.text(h, day, 12, Ui.TEXT2, 700);
                d.setGravity(Gravity.CENTER);
                d.setPadding(0, Ui.dp(10), 0, Ui.dp(6));
                convMsgs.addView(d, new LinearLayout.LayoutParams(-1, -2));
            }
            LinearLayout b = new LinearLayout(h);
            b.setOrientation(LinearLayout.VERTICAL);
            b.setPadding(Ui.dp(12), Ui.dp(8), Ui.dp(12), Ui.dp(7));
            b.setBackground(Ui.rounded(m.mine ? Ui.BLUE : Ui.CARD, 18));
            if (openConv.group && !m.mine && m.sender != null) b.addView(Ui.text(h, m.sender, 12, Ui.TEXT2, 700));
            TextView t = Ui.text(h, m.text, 16, m.mine ? Ui.WHITE : Ui.TEXT, 400);
            t.setLineSpacing(0, 1.15f);
            t.setTextIsSelectable(true);
            b.addView(t);
            TextView tm = Ui.text(h, hm.format(new java.util.Date(m.time)), 10, m.mine ? 0xB3FFFFFF : Ui.TEXT2, 600);
            tm.setGravity(Gravity.END);
            tm.setPadding(0, Ui.dp(3), 0, 0);
            b.addView(tm);
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, -2);
            l.gravity = m.mine ? Gravity.END : Gravity.START;
            l.topMargin = Ui.dp(4);
            if (m.mine) l.leftMargin = Ui.dp(52); else l.rightMargin = Ui.dp(52);
            convMsgs.addView(b, l);
        }
        convScroll.post(() -> convScroll.fullScroll(View.FOCUS_DOWN));
    }

    // ---------- Desenhar para abrir um app (dois dedos para cima) ----------

    /** Área onde se desenha: guarda os traços e mostra a linha. */
    static final class Pad extends View {
        final ArrayList<android.graphics.PointF> pts = new ArrayList<>();
        private final android.graphics.Path path = new android.graphics.Path();
        private final android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        Runnable onStroke;

        Pad(Home h) {
            super(h);
            p.setStyle(android.graphics.Paint.Style.STROKE);
            p.setStrokeWidth(Ui.dp(7));
            p.setStrokeCap(android.graphics.Paint.Cap.ROUND);
            p.setStrokeJoin(android.graphics.Paint.Join.ROUND);
            p.setColor(Ui.WHITE);
            p.setShadowLayer(Ui.dp(8), 0, 0, 0xB30A84FF);
            setLayerType(LAYER_TYPE_SOFTWARE, null);
        }

        void clear() { pts.clear(); path.reset(); invalidate(); }

        @Override public boolean onTouchEvent(MotionEvent e) {
            float x = e.getX(), y = e.getY();
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: path.moveTo(x, y); pts.add(new android.graphics.PointF(x, y)); break;
                case MotionEvent.ACTION_MOVE: path.lineTo(x, y); pts.add(new android.graphics.PointF(x, y)); break;
                case MotionEvent.ACTION_UP: if (onStroke != null) onStroke.run(); break;
            }
            invalidate();
            return true;
        }

        @Override protected void onDraw(android.graphics.Canvas c) { c.drawPath(path, p); }
    }

    /** teachKey != null: modo ensinar (o desenho fica ligado a esse app). */
    void drawPad() { drawPad(null, null); }

    void drawPad(String teachKey, String teachName) {
        FrameLayout l = layer(0x80000000);
        l.setOnClickListener(null);
        Pad pad = new Pad(h);
        l.addView(pad, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout top = new LinearLayout(h);
        top.setOrientation(LinearLayout.VERTICAL);
        top.setGravity(Gravity.CENTER_HORIZONTAL);
        top.setPadding(Ui.dp(20), h.topInset + Ui.dp(30), Ui.dp(20), 0);
        TextView t = Ui.text(h, teachKey != null ? Tr.t("Desenhe para ") + teachName : Tr.t("Desenhe para abrir um app"), 24, Ui.WHITE, 800);
        t.setGravity(Gravity.CENTER);
        top.addView(t);
        TextView sub = Ui.text(h, teachKey != null ? Tr.t("Faça o desenho do jeito que vai fazer sempre (pode ter mais de um traço).")
            : Strokes.all.isEmpty() ? Tr.t("Você ainda não ensinou nenhum desenho. Toque em Ensinar.") : Tr.t("Uma letra, um número ou qualquer forma que você ensinou."),
            14, 0xCCFFFFFF, 500);
        sub.setGravity(Gravity.CENTER);
        sub.setPadding(0, Ui.dp(8), 0, 0);
        top.addView(sub);
        l.addView(top, new FrameLayout.LayoutParams(-1, -2, Gravity.TOP));
        LinearLayout bot = new LinearLayout(h);
        bot.setGravity(Gravity.CENTER);
        bot.setPadding(Ui.dp(16), 0, Ui.dp(16), h.bottomInset + Ui.dp(24));
        TextView teach = Ui.text(h, teachKey != null ? Tr.t("Apagar e refazer") : Tr.t("Ensinar desenho"), 15, Ui.WHITE, 700);
        teach.setGravity(Gravity.CENTER);
        teach.setBackground(Ui.rounded(0x40FFFFFF, 22));
        TextView close = Ui.text(h, Tr.t("Fechar"), 15, Ui.WHITE, 700);
        close.setGravity(Gravity.CENTER);
        close.setBackground(Ui.rounded(0x40FFFFFF, 22));
        close.setOnClickListener(v -> closeTop());
        bot.addView(teach, new LinearLayout.LayoutParams(0, Ui.dp(46), 1));
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, Ui.dp(46), 1);
        cl.leftMargin = Ui.dp(10);
        bot.addView(close, cl);
        l.addView(bot, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        Runnable check = () -> {
            if (pad.pts.size() < 8) { pad.clear(); return; }
            if (teachKey != null) {
                Strokes.add(teachKey, teachName, new ArrayList<>(pad.pts));
                Toast.makeText(h, Tr.t("Pronto: esse desenho abre ") + teachName, Toast.LENGTH_SHORT).show();
                closeTop();
                return;
            }
            Strokes.Template m = Strokes.recognize(pad.pts);
            AppInfo a = m != null ? h.model.app(m.app) : null;
            if (a != null) { closeAll(); h.launch(a, null); return; }
            sub.setText(Tr.t("Não reconheci. Tente de novo, ou toque em Ensinar para ligar este desenho a um app."));
            sub.animate().translationX(Ui.dp(12)).setDuration(60).withEndAction(() ->
                sub.animate().translationX(-Ui.dp(10)).setDuration(60).withEndAction(() -> sub.animate().translationX(0).setDuration(60).start()).start()).start();
            ArrayList<android.graphics.PointF> last = new ArrayList<>(pad.pts);
            teach.setText(Tr.t("Ensinar este desenho"));
            teach.setOnClickListener(v -> pickApp(key -> {
                AppInfo ap = h.model.app(key);
                Strokes.add(key, ap != null ? ap.label : "", last);
                Toast.makeText(h, Tr.t("Pronto: esse desenho abre ") + (ap != null ? ap.label : Tr.t("o app")), Toast.LENGTH_SHORT).show();
                closeAll();
            }));
            pad.clear();
        };
        // Espera um pouco depois do último traço (letras com mais de um traço)
        Runnable[] pending = new Runnable[1];
        pad.onStroke = () -> {
            if (pending[0] != null) h.ui.removeCallbacks(pending[0]);
            pending[0] = check;
            h.ui.postDelayed(check, 650);
        };
        if (teachKey != null) teach.setOnClickListener(v -> pad.clear());
        else teach.setOnClickListener(v -> pickApp(key -> {
            AppInfo ap = h.model.app(key);
            closeTop();
            drawPad(key, ap != null ? ap.label : Tr.t("o app"));
        }));
        push(l, true);
    }

    /** Lista de apps para escolher um (ensinar desenho). */
    private void pickApp(java.util.function.Consumer<String> done) {
        LinearLayout sheet = sheet(Tr.t("Escolha o app"), false);
        LinearLayout wrap = new LinearLayout(h);
        wrap.setOrientation(LinearLayout.VERTICAL);
        EditText q = searchField(Tr.t("Buscar app"));
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.bottomMargin = Ui.dp(8);
        wrap.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        wrap.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        sheet.addView(wrap, new LinearLayout.LayoutParams(-1, -1));
        Runnable fill = () -> {
            list.removeAllViews();
            String nq = Ui.norm(q.getText().toString().trim());
            for (AppInfo a : h.model.sorted()) {
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                LinearLayout r = appRow(a);
                r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
                r.setOnClickListener(v -> { closeTop(); done.accept(a.key); });
                list.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
            }
        };
        watch(q, fill);
        fill.run();
    }

    /** Ajustes › Gestos: explica e lista os desenhos ensinados. */
    private void gesturesPage() {
        LinearLayout list = page(Tr.t("Gestos"));
        TextView info = Ui.text(h, Tr.t("• Dois dedos para baixo: configurações rápidas\n• Dois dedos para cima: desenhar para abrir um app\n")
            + Tr.t("• Deslizar para baixo pelo topo: notificações\n• Deslizar para baixo no meio: busca"), 15, Ui.TEXT, 500);
        info.setLineSpacing(0, 1.4f);
        info.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(16));
        list.addView(info);
        TextView hd = Ui.text(h, Tr.t("DESENHOS"), 12, Ui.TEXT2, 700);
        hd.setPadding(Ui.dp(4), 0, 0, Ui.dp(8));
        list.addView(hd);
        LinearLayout c = card();
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        list.addView(c);
        for (Strokes.Template t : new ArrayList<>(Strokes.all)) {
            AppInfo a = h.model.app(t.app);
            ImageView iv = new ImageView(h);
            if (a != null) iv.setImageBitmap(a.icon);
            pickRow(c, iv, (a != null ? a.label : Tr.t("App removido")) + Tr.t("   ·   toque para apagar"), () -> {
                Strokes.all.remove(t);
                Strokes.save();
                closeTop();
                gesturesPage();
            });
        }
        TextView plus = Ui.text(h, "+", 20, Ui.WHITE, 700);
        plus.setGravity(Gravity.CENTER);
        plus.setBackground(Ui.rounded(Ui.BLUE, 10));
        pickRow(c, plus, Tr.t("Ensinar um desenho novo"), () -> pickApp(key -> {
            AppInfo ap = h.model.app(key);
            closeAll();
            drawPad(key, ap != null ? ap.label : Tr.t("o app"));
        }));
    }

    // ---------- Cópia de segurança ----------

    private void backupPage() {
        LinearLayout list = page(Tr.t("Cópia de segurança"));
        TextView info = Ui.text(h, Tr.t("A tela de início, os ajustes, as rotinas e os desenhos ficam guardados em Documentos › Orbe Início. Uma cópia é feita sozinha por dia (ficam as 7 últimas). Antes de trocar de ROM, copie essa pasta para o PC ou para o Drive."),
            14, Ui.TEXT2, 400);
        info.setLineSpacing(0, 1.2f);
        info.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(14));
        list.addView(info);
        TextView now = Ui.text(h, Tr.t("Fazer uma cópia agora"), 16, Ui.WHITE, 700);
        now.setGravity(Gravity.CENTER);
        now.setBackground(Ui.rounded(Ui.BLUE, 14));
        now.setOnClickListener(v -> {
            h.model.save();
            java.io.File f = Backup.save(h);
            Toast.makeText(h, f != null ? Tr.t("Cópia salva") : Tr.t("Não deu para salvar a cópia"), Toast.LENGTH_SHORT).show();
            closeTop();
            backupPage();
        });
        LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(-1, Ui.dp(48));
        nl.bottomMargin = Ui.dp(6);
        list.addView(now, nl);
        sectionTitle(list, Tr.t("RESTAURAR"));
        List<java.io.File> l = Backup.list(h);
        if (l.isEmpty()) {
            TextView e = Ui.text(h, Tr.t("Nenhuma cópia ainda."), 14, Ui.TEXT2, 500);
            e.setPadding(Ui.dp(4), 0, 0, 0);
            list.addView(e);
            return;
        }
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        java.text.DateFormat df = java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT, Tr.loc());
        for (java.io.File f : l) {
            TextView ic = Ui.text(h, "💾", 20, Ui.TEXT, 400);
            ic.setGravity(Gravity.CENTER);
            pickRow(c, ic, df.format(new java.util.Date(f.lastModified())) + "\n" + (f.length() / 1024) + " KB · " + f.getName(), () ->
                alert(Tr.t("Restaurar esta cópia?"), Tr.t("A tela de início e os ajustes voltam a ser como estavam nela. O Orbe Início reabre sozinho. Widgets que não existem mais neste celular ficam de fora."),
                    new String[]{Tr.t("Restaurar"), Tr.t("Cancelar")}, new int[]{Ui.BLUE, Ui.BLUE}, new Runnable[]{() -> {
                        if (Backup.restore(h, f)) {
                            Toast.makeText(h, Tr.t("Cópia restaurada"), Toast.LENGTH_SHORT).show();
                            h.restartProcess();
                        } else Toast.makeText(h, Tr.t("Não deu para restaurar"), Toast.LENGTH_SHORT).show();
                    }, null}));
        }
        list.addView(c);
    }

    // ---------- Papel de parede: escolher e enquadrar (como no iOS 26) ----------

    private void wallpaperPage() {
        LinearLayout list = page(Tr.t("Papel de parede"));
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        TextView a = Ui.text(h, "🖼️", 22, Ui.TEXT, 400);
        a.setGravity(Gravity.CENTER);
        pickRow(c, a, Tr.t("Escolher uma foto") + "\n" + Tr.t("Da galeria, e depois enquadrar com os dedos"), h::pickWallpaper);
        TextView b = Ui.text(h, "✂️", 22, Ui.TEXT, 400);
        b.setGravity(Gravity.CENTER);
        pickRow(c, b, Tr.t("Enquadrar o atual") + "\n" + Tr.t("Mudar a posição ou o zoom do papel de parede de agora"), () -> {
            Bitmap cur = null;
            try {
                Drawable d = android.app.WallpaperManager.getInstance(h).getDrawable();
                if (d instanceof android.graphics.drawable.BitmapDrawable) cur = ((android.graphics.drawable.BitmapDrawable) d).getBitmap();
            } catch (Throwable ignored) {
            }
            if (cur == null) Toast.makeText(h, Tr.t("Não consegui ler o papel de parede"), Toast.LENGTH_SHORT).show();
            else wallEditor(cur);
        });
        list.addView(c);
        TextView hint = Ui.text(h, Tr.t("Fotos com céu na parte de cima ficam com a cena espacial e o relógio com profundidade."), 13, Ui.TEXT2, 400);
        hint.setLineSpacing(0, 1.2f);
        hint.setPadding(Ui.dp(4), Ui.dp(12), Ui.dp(4), 0);
        list.addView(hint);
    }

    /** Tela cheia: a foto, uma prévia do relógio e os botões Cancelar / Aplicar. */
    void wallEditor(Bitmap src) { wallEditor(src, null); }

    /** target != null: em vez de aplicar no Android, entrega a foto enquadrada (papel de parede de uma rotina). */
    void wallEditor(Bitmap src, java.util.function.Consumer<Bitmap> target) {
        if (target == null) closeAll();
        FrameLayout l = new FrameLayout(h);
        l.setClickable(true);
        l.setBackgroundColor(0xFF000000);
        WallEdit ed = new WallEdit(h, src);
        l.addView(ed, new FrameLayout.LayoutParams(-1, -1));
        // Prévia: data e hora onde ficam na tela
        LinearLayout pv = new LinearLayout(h);
        pv.setOrientation(LinearLayout.VERTICAL);
        pv.setGravity(Gravity.CENTER_HORIZONTAL);
        java.util.Date now = new java.util.Date();
        TextView d = Ui.text(h, new java.text.SimpleDateFormat(Tr.date("EEEE, d 'de' MMMM"), Tr.loc()).format(now), 16, Ui.WHITE, 600);
        Ui.shadow(d);
        d.setGravity(Gravity.CENTER);
        pv.addView(d);
        TextView t = Ui.text(h, new java.text.SimpleDateFormat("HH:mm", Tr.loc()).format(now), 92, Ui.WHITE, 600);
        Ui.shadow(t);
        t.setGravity(Gravity.CENTER);
        pv.addView(t);
        FrameLayout.LayoutParams pl = new FrameLayout.LayoutParams(-1, -2, Gravity.TOP);
        pl.topMargin = h.topInset + Ui.dp(70);
        pv.setClickable(false);
        pv.setEnabled(false);
        l.addView(pv, pl);
        TextView hint = Ui.text(h, Tr.t("Arraste para mover · dois dedos para aproximar"), 13, Ui.WHITE, 600);
        hint.setGravity(Gravity.CENTER);
        hint.setPadding(Ui.dp(14), Ui.dp(8), Ui.dp(14), Ui.dp(8));
        hint.setBackground(Ui.rounded(0x80000000, 16));
        FrameLayout.LayoutParams hl = new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        hl.topMargin = h.topInset + Ui.dp(16);
        l.addView(hint, hl);
        LinearLayout bar = new LinearLayout(h);
        bar.setPadding(Ui.dp(20), 0, Ui.dp(20), h.bottomInset + Ui.dp(24));
        TextView cancel = h.pill(Tr.t("Cancelar"));
        cancel.setOnClickListener(v -> closeTop());
        bar.addView(cancel, new LinearLayout.LayoutParams(0, Ui.dp(48), 1));
        TextView ok = Ui.text(h, Tr.t("Aplicar"), 16, Ui.WHITE, 700);
        ok.setGravity(Gravity.CENTER);
        ok.setBackground(Ui.rounded(Ui.BLUE, 24));
        LinearLayout.LayoutParams ol = new LinearLayout.LayoutParams(0, Ui.dp(48), 1);
        ol.leftMargin = Ui.dp(12);
        bar.addView(ok, ol);
        ok.setOnClickListener(v -> {
            if (target != null) {
                try { target.accept(ed.result(h.screenW, h.screenH)); } catch (Throwable err) {
                    Toast.makeText(h, Tr.t("Não deu para aplicar"), Toast.LENGTH_SHORT).show();
                }
                closeTop();
                return;
            }
            ArrayList<Entry> e = new ArrayList<>();
            int sys = android.app.WallpaperManager.FLAG_SYSTEM, lock = android.app.WallpaperManager.FLAG_LOCK;
            e.add(new Entry(Tr.t("Tela de início"), "▦", null, Ui.TEXT, () -> setWallpaper(ed, sys)));
            e.add(new Entry(Tr.t("Tela de bloqueio"), "🔒", null, Ui.TEXT, () -> setWallpaper(ed, lock)));
            e.add(new Entry(Tr.t("As duas"), "◎", null, Ui.TEXT, () -> setWallpaper(ed, sys | lock)));
            menu(ok, e, null);
        });
        l.addView(bar, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        push(l, false);
    }

    private void setWallpaper(WallEdit ed, int which) {
        Bitmap out;
        try {
            out = ed.result(h.screenW, h.screenH);
        } catch (Throwable t) {
            Toast.makeText(h, Tr.t("Não deu para aplicar"), Toast.LENGTH_SHORT).show();
            return;
        }
        Toast.makeText(h, Tr.t("Aplicando…"), Toast.LENGTH_SHORT).show();
        closeAll();
        new Thread(() -> {
            boolean ok;
            try {
                android.app.WallpaperManager.getInstance(h).setBitmap(out, null, true, which);
                ok = true;
            } catch (Throwable t) {
                ok = false;
            }
            boolean fok = ok;
            h.runOnUiThread(() -> {
                Toast.makeText(h, fok ? Tr.t("Papel de parede aplicado") : Tr.t("Não deu para aplicar"), Toast.LENGTH_SHORT).show();
                if (fok) h.loadWallpaper(true);
            });
        }).start();
    }

    // ---------- Rotinas (como o Foco do iPhone) ----------

    private static final String[] EMOJIS = {"🎓", "📚", "💼", "😴", "🏠", "🏋️", "🚗", "🎮", "☕", "🌙", "🎧", "✈️"};

    private void routinesPage() {
        LinearLayout list = page(Tr.t("Rotinas"));
        TextView info = Ui.text(h, Tr.t("Na hora certa, a tela de início mostra só as páginas que você escolher, o Não perturbe liga e os apps que distraem ficam em silêncio até a rotina acabar."),
            14, Ui.TEXT2, 400);
        info.setLineSpacing(0, 1.2f);
        info.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(14));
        list.addView(info);
        if (!Rotinas.all.isEmpty()) {
            LinearLayout c = new LinearLayout(h);
            c.setOrientation(LinearLayout.VERTICAL);
            c.setBackground(Ui.rounded(Ui.CARD, 16));
            for (Rotinas.Rotina r : new ArrayList<>(Rotinas.all)) {
                boolean on = Rotinas.active == r;
                TextView e = Ui.text(h, r.emoji, 22, Ui.TEXT, 400);
                e.setGravity(Gravity.CENTER);
                pickRow(c, e, r.name + (on ? Tr.t("  ·  ligada") : "") + "\n" + Rotinas.summary(r), () -> routineEdit(r));
            }
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
            cl.bottomMargin = Ui.dp(14);
            list.addView(c, cl);
        }
        TextView hd = Ui.text(h, Tr.t("NOVA ROTINA"), 12, Ui.TEXT2, 700);
        hd.setPadding(Ui.dp(4), Ui.dp(4), 0, Ui.dp(8));
        list.addView(hd);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        String[][] models = {
            {"🎓", Tr.t("Aula"), Tr.t("Liga sozinha nos eventos da agenda com “Aula” no nome")},
            {"😴", Tr.t("Dormir"), Tr.t("Das 22:00 às 07:00, com Não perturbe")},
            {"💼", Tr.t("Trabalho"), Tr.t("Dias úteis, das 08:00 às 12:00")},
            {"＋", Tr.t("Personalizada"), Tr.t("Do zero")}};
        for (String[] m : models) {
            TextView e = Ui.text(h, m[0], 22, Ui.TEXT, 400);
            e.setGravity(Gravity.CENTER);
            pickRow(c, e, m[1] + "\n" + m[2], () -> {
                Rotinas.Rotina r = Rotinas.create(m[0].equals("＋") ? Tr.t("Nova rotina") : m[1], m[0].equals("＋") ? "🌙" : m[0]);
                if (m[0].equals("🎓")) { r.when = Rotinas.AGENDA; r.words = Tr.PT ? "aula" : "class, aula"; r.dnd = true; }
                else if (m[0].equals("😴")) { r.when = Rotinas.HORARIO; r.days = 0b1111111; r.start = 22 * 60; r.end = 7 * 60; r.dnd = true; }
                else if (m[0].equals("💼")) { r.when = Rotinas.HORARIO; r.days = 0b0011111; r.start = 8 * 60; r.end = 12 * 60; }
                Rotinas.save();
                Rotinas.check();
                closeTop();
                routinesPage();
                routineEdit(r);
            });
        }
        list.addView(c);
    }

    private void routineEdit(Rotinas.Rotina r) {
        LinearLayout list = page(r.emoji + "  " + r.name);
        h.model.save();         // guarda o nome fixo das páginas
        Runnable reopen = () -> { closeTop(); routineEdit(r); };
        Runnable saved = () -> { Rotinas.save(); Rotinas.check(); };

        // Ligar / desligar agora
        boolean on = Rotinas.active == r;
        TextView now = Ui.text(h, on ? Tr.t("Desligar agora") : Tr.t("Ligar agora"), 16, Ui.WHITE, 700);
        now.setGravity(Gravity.CENTER);
        now.setBackground(Ui.rounded(on ? Ui.RED : Ui.BLUE, 14));
        now.setOnClickListener(v -> {
            if (on) Rotinas.turnOff();
            else {
                long until = r.when == Rotinas.HORARIO ? Rotinas.scheduleEnd(r, System.currentTimeMillis()) : 0;
                Rotinas.turnOn(r, until);
            }
            reopen.run();
        });
        LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(-1, Ui.dp(48));
        nl.bottomMargin = Ui.dp(6);
        list.addView(now, nl);
        if (on) {
            TextView u = Ui.text(h, Rotinas.activeUntil > 0 ? Tr.t("Ligada até ") + Rotinas.hm(minuteOf(Rotinas.activeUntil)) : Tr.t("Ligada até você desligar"),
                13, Ui.TEXT2, 500);
            u.setGravity(Gravity.CENTER);
            list.addView(u, new LinearLayout.LayoutParams(-1, -2));
        }

        // Nome e emoji
        sectionTitle(list, Tr.t("NOME"));
        EditText name = searchField(Tr.t("Nome da rotina"));
        name.setText(r.name);
        name.setOnFocusChangeListener((v, f) -> {
            if (!f) { String n = name.getText().toString().trim(); if (!n.isEmpty() && !n.equals(r.name)) { r.name = n; saved.run(); } }
        });
        name.setOnEditorActionListener((v, a, e) -> { name.clearFocus(); h.hideKeyboard(); return true; });
        list.addView(name, new LinearLayout.LayoutParams(-1, Ui.dp(44)));
        LinearLayout emo = new LinearLayout(h);
        emo.setPadding(0, Ui.dp(10), 0, 0);
        android.widget.HorizontalScrollView hs = new android.widget.HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        hs.addView(emo);
        for (String e : EMOJIS) {
            TextView t = Ui.text(h, e, 22, Ui.TEXT, 400);
            t.setGravity(Gravity.CENTER);
            t.setBackground(Ui.rounded(e.equals(r.emoji) ? Ui.SEG : Ui.FILL, 12));
            t.setOnClickListener(v -> { r.emoji = e; saved.run(); reopen.run(); });
            LinearLayout.LayoutParams el = new LinearLayout.LayoutParams(Ui.dp(46), Ui.dp(46));
            el.rightMargin = Ui.dp(8);
            emo.addView(t, el);
        }
        list.addView(hs);

        // Quando liga
        sectionTitle(list, Tr.t("QUANDO LIGA"));
        option(list, Tr.t("Ligar"), r.when == Rotinas.AGENDA ? Tr.t("Liga durante os eventos da agenda que tenham uma destas palavras no título.")
                : r.when == Rotinas.HORARIO ? Tr.t("Liga e desliga sozinha neste horário.") : Tr.t("Só quando você ligar."),
            new String[]{Tr.t("À mão"), Tr.t("Horário"), Tr.t("Agenda")}, r.when, k -> { r.when = k; saved.run(); reopen.run(); });
        if (r.when == Rotinas.HORARIO) {
            LinearLayout tc = new LinearLayout(h);
            tc.setOrientation(LinearLayout.VERTICAL);
            tc.setBackground(Ui.rounded(Ui.CARD, 16));
            tc.setPadding(Ui.dp(14), Ui.dp(12), Ui.dp(14), Ui.dp(14));
            LinearLayout times = new LinearLayout(h);
            times.addView(timeButton(Tr.t("Começa"), r.start, m -> { r.start = m; saved.run(); reopen.run(); }), new LinearLayout.LayoutParams(0, -2, 1));
            View gap = new View(h);
            times.addView(gap, new LinearLayout.LayoutParams(Ui.dp(10), 1));
            times.addView(timeButton(Tr.t("Termina"), r.end, m -> { r.end = m; saved.run(); reopen.run(); }), new LinearLayout.LayoutParams(0, -2, 1));
            tc.addView(times);
            LinearLayout days = new LinearLayout(h);
            days.setPadding(0, Ui.dp(12), 0, 0);
            for (int i = 0; i < 7; i++) {
                int bit = i;
                boolean d = (r.days >> i & 1) == 1;
                TextView t = Ui.text(h, Rotinas.DAY[i].substring(0, 1).toUpperCase(), 14, d ? Ui.WHITE : Ui.TEXT, 700);
                t.setGravity(Gravity.CENTER);
                t.setBackground(Ui.rounded(d ? Ui.BLUE : Ui.FILL, 18));
                t.setOnClickListener(v -> {
                    int nd = r.days ^ (1 << bit);
                    if (nd == 0) return;
                    r.days = nd;
                    saved.run();
                    reopen.run();
                });
                LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(0, Ui.dp(36), 1);
                if (i > 0) dl.leftMargin = Ui.dp(5);
                days.addView(t, dl);
            }
            tc.addView(days);
            TextView dt = Ui.text(h, Rotinas.daysText(r.days), 13, Ui.TEXT2, 500);
            dt.setPadding(0, Ui.dp(8), 0, 0);
            tc.addView(dt);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(-1, -2);
            tl.bottomMargin = Ui.dp(10);
            list.addView(tc, tl);
        } else if (r.when == Rotinas.AGENDA) {
            EditText w = searchField(Tr.t("Palavras, separadas por vírgula"));
            w.setText(r.words);
            w.setOnFocusChangeListener((v, f) -> { if (!f) { r.words = w.getText().toString().trim(); saved.run(); } });
            w.setOnEditorActionListener((v, a, e) -> { w.clearFocus(); h.hideKeyboard(); return true; });
            LinearLayout.LayoutParams wl = new LinearLayout.LayoutParams(-1, Ui.dp(44));
            wl.bottomMargin = Ui.dp(10);
            list.addView(w, wl);
            if (!Rotinas.calendarAllowed()) {
                TextView p = Ui.text(h, Tr.t("Toque para permitir o acesso à agenda."), 14, Ui.BLUE, 600);
                p.setPadding(Ui.dp(4), 0, 0, Ui.dp(10));
                p.setOnClickListener(v -> h.requestPermissions(new String[]{Manifest.permission.READ_CALENDAR}, Home.REQ_WIDGET_PERMS));
                list.addView(p);
            }
        }

        // Páginas
        sectionTitle(list, Tr.t("TELA DE INÍCIO"));
        TextView ph = Ui.text(h, r.pages.isEmpty() ? Tr.t("Todas as páginas aparecem. Toque nas que devem ficar durante a rotina.")
            : Tr.t("Durante a rotina, só as páginas marcadas aparecem."), 13, Ui.TEXT2, 400);
        ph.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(10));
        list.addView(ph);
        int tw = (h.screenW - Ui.dp(32) - Ui.dp(20)) / 3;
        int th = Math.round(tw * h.screenH / (float) h.screenW * 0.78f);
        LinearLayout row = null;
        for (int i = 0; i < h.model.pages.size(); i++) {
            ArrayList<Item> pg = h.model.pages.get(i);
            String pid = h.model.pageId(pg);
            if (i % 3 == 0) {
                row = new LinearLayout(h);
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.bottomMargin = Ui.dp(12);
                list.addView(row, rl);
            }
            boolean sel = r.pages.contains(pid);
            FrameLayout cell = new FrameLayout(h);
            PageThumb t = new PageThumb(h, pg);
            t.setAlpha(r.pages.isEmpty() || sel ? 1f : 0.4f);
            cell.addView(t, new FrameLayout.LayoutParams(tw, th));
            TextView chk = Ui.text(h, "", 15, Ui.TEXT, 700);
            chk.setGravity(Gravity.CENTER);
            Ui.styleCheck(chk, sel ? 2 : 1);
            FrameLayout.LayoutParams kl = new FrameLayout.LayoutParams(Ui.dp(28), Ui.dp(28), Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
            kl.bottomMargin = Ui.dp(8);
            cell.addView(chk, kl);
            cell.setOnClickListener(v -> {
                if (!r.pages.remove(pid)) r.pages.add(pid);
                saved.run();
                h.refreshAll();
                reopen.run();
            });
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(tw, th);
            if (i % 3 > 0) cl.leftMargin = Ui.dp(10);
            row.addView(cell, cl);
        }

        // Aparência durante a rotina: papel de parede e dock próprios
        sectionTitle(list, Tr.t("APARÊNCIA"));
        LinearLayout ap = new LinearLayout(h);
        ap.setOrientation(LinearLayout.VERTICAL);
        ap.setBackground(Ui.rounded(Ui.CARD, 16));
        java.io.File wf = Rotinas.wallFile(h, r);
        View wi;
        if (wf.exists()) {
            ImageView wt = new ImageView(h);
            wt.setImageBitmap(Ui.thumb(wf.getPath(), Ui.dp(36)));
            wt.setScaleType(ImageView.ScaleType.CENTER_CROP);
            wt.setBackground(Ui.rounded(Ui.FILL, 8));
            wt.setClipToOutline(true);
            wi = wt;
        } else {
            TextView t = Ui.text(h, "🖼️", 20, Ui.TEXT, 400);
            t.setGravity(Gravity.CENTER);
            wi = t;
        }
        pickRow(ap, wi, Tr.t("Papel de parede") + "\n" + (wf.exists() ? Tr.t("Só na tela de início, enquanto a rotina estiver ligada. Toque para trocar ou tirar.")
            : Tr.t("O de sempre. Toque para escolher um só para esta rotina.")), () -> {
            ArrayList<Entry> e = new ArrayList<>();
            e.add(new Entry(Tr.t("Escolher uma foto"), "🖼️", null, Ui.TEXT, () -> h.pickWallpaper(bm -> {
                try (java.io.FileOutputStream o = new java.io.FileOutputStream(wf)) { bm.compress(Bitmap.CompressFormat.JPEG, 92, o); } catch (Exception ignored) { }
                h.routineWallpaperRefresh();
                reopen.run();
            })));
            if (wf.exists()) e.add(new Entry(Tr.t("Tirar o papel de parede da rotina"), "⊖", null, Ui.RED, () -> {
                wf.delete();
                h.routineWallpaperRefresh();
                reopen.run();
            }));
            menu(list, e, null);
        });
        TextView di = Ui.text(h, "▭", 20, Ui.TEXT, 400);
        di.setGravity(Gravity.CENTER);
        StringBuilder dn = new StringBuilder();
        for (String k : r.dock) { AppInfo a = h.model.app(k); if (a != null) { if (dn.length() > 0) dn.append(", "); dn.append(a.label); } }
        pickRow(ap, di, Tr.t("Dock") + "\n" + (dn.length() == 0 ? Tr.t("O de sempre. Toque para escolher até 4 apps para esta rotina.") : dn),
            () -> dockPicker(r));
        LinearLayout.LayoutParams apl = new LinearLayout.LayoutParams(-1, -2);
        apl.bottomMargin = Ui.dp(10);
        list.addView(ap, apl);

        // Notificações
        sectionTitle(list, Tr.t("NOTIFICAÇÕES"));
        option(list, Tr.t("Não perturbe"), Tr.t("Liga o Não perturbe do Android junto com a rotina e desliga quando ela acaba."),
            new String[]{Tr.t("Ligado"), Tr.t("Desligado")}, r.dnd ? 0 : 1, k -> { r.dnd = k == 0; saved.run(); });
        LinearLayout sc = new LinearLayout(h);
        sc.setOrientation(LinearLayout.VERTICAL);
        sc.setBackground(Ui.rounded(Ui.CARD, 16));
        TextView si = Ui.text(h, "🔕", 20, Ui.TEXT, 400);
        si.setGravity(Gravity.CENTER);
        StringBuilder names = new StringBuilder();
        for (String pkg : r.silenced) {
            AppInfo a = h.model.byPackage(pkg);
            if (a == null) continue;
            if (names.length() > 0) names.append(", ");
            names.append(a.label);
        }
        pickRow(sc, si, Tr.t("Silenciar apps") + "\n" + (names.length() == 0 ? Tr.t("Nenhum. As notificações deles somem e voltam quando a rotina acaba.") : names),
            () -> silencePicker(r));
        if (!Badges.connected) {
            TextView p = Ui.text(h, Tr.t("Para silenciar e ligar o Não perturbe, o Orbe Início precisa do acesso às notificações. Toque aqui."),
                13, Ui.BLUE, 600);
            p.setLineSpacing(0, 1.2f);
            p.setPadding(Ui.dp(14), 0, Ui.dp(14), Ui.dp(12));
            p.setOnClickListener(v -> h.askBadgeAccess());
            sc.addView(p);
        }
        LinearLayout.LayoutParams scl = new LinearLayout.LayoutParams(-1, -2);
        scl.bottomMargin = Ui.dp(18);
        list.addView(sc, scl);

        TextView del = Ui.text(h, Tr.t("Apagar rotina"), 16, Ui.RED, 600);
        del.setGravity(Gravity.CENTER);
        del.setBackground(Ui.rounded(Ui.CARD, 14));
        del.setOnClickListener(v -> alert(Tr.t("Apagar a rotina “") + r.name + "”?", null,
            new String[]{Tr.t("Apagar"), Tr.t("Cancelar")}, new int[]{Ui.RED, Ui.BLUE},
            new Runnable[]{() -> { Rotinas.delete(r); closeTop(); closeTop(); routinesPage(); }, null}));
        list.addView(del, new LinearLayout.LayoutParams(-1, Ui.dp(48)));
    }

    private void sectionTitle(LinearLayout list, String t) {
        TextView v = Ui.text(h, t, 12, Ui.TEXT2, 700);
        v.setPadding(Ui.dp(4), Ui.dp(18), 0, Ui.dp(8));
        list.addView(v);
    }

    private static int minuteOf(long t) {
        java.util.Calendar c = java.util.Calendar.getInstance();
        c.setTimeInMillis(t);
        return c.get(java.util.Calendar.HOUR_OF_DAY) * 60 + c.get(java.util.Calendar.MINUTE);
    }

    private View timeButton(String label, int min, java.util.function.IntConsumer pick) {
        LinearLayout b = new LinearLayout(h);
        b.setOrientation(LinearLayout.VERTICAL);
        b.setGravity(Gravity.CENTER);
        b.setBackground(Ui.rounded(Ui.FILL, 12));
        b.setPadding(0, Ui.dp(8), 0, Ui.dp(8));
        b.addView(Ui.text(h, label, 12, Ui.TEXT2, 600));
        b.addView(Ui.text(h, Rotinas.hm(min), 22, Ui.TEXT, 700));
        b.setOnClickListener(v -> new android.app.TimePickerDialog(h, (tp, hr, mi) -> pick.accept(hr * 60 + mi), min / 60, min % 60, true).show());
        return b;
    }

    /** Até 4 apps para o dock durante a rotina, na ordem em que foram marcados. */
    private void dockPicker(Rotinas.Rotina r) {
        LinearLayout sheet = sheet(Tr.t("Dock da rotina"), false);
        EditText q = searchField(Tr.t("Buscar app"));
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.bottomMargin = Ui.dp(8);
        sheet.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        Runnable fill = () -> {
            list.removeAllViews();
            String nq = Ui.norm(q.getText().toString().trim());
            for (AppInfo a : h.model.sorted()) {
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                LinearLayout rw = appRow(a);
                TextView b = Ui.text(h, "", 13, Ui.WHITE, 800);
                b.setGravity(Gravity.CENTER);
                Runnable mark = () -> {
                    int i = r.dock.indexOf(a.key);
                    b.setText(i >= 0 ? String.valueOf(i + 1) : "");
                    b.setBackground(i >= 0 ? Ui.rounded(Ui.BLUE, 13) : strokeCircle());
                };
                mark.run();
                rw.setOnClickListener(v -> {
                    if (!r.dock.remove(a.key)) {
                        if (r.dock.size() >= Model.DOCK) { Toast.makeText(h, Tr.t("O dock tem até 4 apps"), Toast.LENGTH_SHORT).show(); return; }
                        r.dock.add(a.key);
                    }
                    Rotinas.save();
                    h.refreshAll();
                    for (int i = 0; i < list.getChildCount(); i++) { Object t = list.getChildAt(i).getTag(); if (t instanceof Runnable) ((Runnable) t).run(); }
                });
                rw.setTag(mark);
                rw.addView(b, new LinearLayout.LayoutParams(Ui.dp(26), Ui.dp(26)));
                list.addView(rw, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
            }
        };
        watch(q, fill);
        fill.run();
    }

    private void silencePicker(Rotinas.Rotina r) {
        LinearLayout sheet = sheet(Tr.t("Silenciar apps"), false);
        EditText q = searchField(Tr.t("Buscar app"));
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.bottomMargin = Ui.dp(8);
        sheet.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        Runnable fill = () -> {
            list.removeAllViews();
            String nq = Ui.norm(q.getText().toString().trim());
            java.util.HashSet<String> seen = new java.util.HashSet<>();
            for (AppInfo a : h.model.sorted()) {
                if (!seen.add(a.pkg())) continue;
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                LinearLayout rw = appRow(a);
                TextView b = Ui.text(h, "", 15, Ui.WHITE, 700);
                b.setGravity(Gravity.CENTER);
                Runnable mark = () -> {
                    boolean on = r.silenced.contains(a.pkg());
                    b.setText(on ? "✓" : "");
                    b.setBackground(on ? Ui.rounded(Ui.BLUE, 13) : strokeCircle());
                };
                mark.run();
                rw.setOnClickListener(v -> {
                    if (!r.silenced.remove(a.pkg())) r.silenced.add(a.pkg());
                    Rotinas.save();
                    mark.run();
                });
                rw.addView(b, new LinearLayout.LayoutParams(Ui.dp(26), Ui.dp(26)));
                list.addView(rw, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
            }
        };
        watch(q, fill);
        fill.run();
    }

    // ---------- Ajustes (⚙) ----------

    /** Janela de Ajustes: categorias em cartões; cada uma abre a sua página. */
    void settings() {
        LinearLayout sheet = sheet(Tr.t("Ajustes"), false);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        String[][] cats = {
            {"aparencia", "🎨", Tr.t("Aparência"), Prefs.MODES[Prefs.mode()] + Tr.t(" · ícones ") + Prefs.STYLES[Ui.clamp(Prefs.style(), 0, 3)]},
            {"icones", "🔤", Tr.t("Ícones e nomes"), Prefs.iconLabel(Prefs.iconDp()) + (Prefs.labels() ? Tr.t(" · com nomes") : Tr.t(" · sem nomes"))},
            {"tela", "▦", Tr.t("Tela de Início"), Prefs.GRIDS[Prefs.grid()] + (Prefs.free() ? Tr.t(" · posição livre") : Tr.t(" · em ordem"))},
            {"vidro", "✨", Tr.t("Vidro e movimento"), Prefs.motion() ? Tr.t("Brilho que se move") : Tr.t("Vidro parado")},
            {"bolinhas", "🔴", Tr.t("Notificações"), Prefs.badges() ? Tr.t("Bolinhas ligadas") : Tr.t("Bolinhas desligadas")},
            {"organizar", "🗂️", Tr.t("Organizar"), Tr.t("Páginas, pastas, ocultos")},
            {"gestos", "✍️", Tr.t("Gestos"), Strokes.all.size() + (Strokes.all.size() == 1 ? Tr.t(" desenho ensinado") : Tr.t(" desenhos ensinados"))},
            {"papel", "🖼️", Tr.t("Papel de parede"), Tr.t("Escolher e enquadrar")},
            {"copia", "💾", Tr.t("Cópia de segurança"), Backup.list(h).isEmpty() ? Tr.t("Nenhuma cópia ainda.") : Tr.t("Última: ")
                + java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM, Tr.loc()).format(new java.util.Date(Backup.list(h).get(0).lastModified()))},
            {"rotinas", "🌙", Tr.t("Rotinas"), Rotinas.active != null ? Rotinas.active.emoji + " " + Rotinas.active.name + Tr.t(" ligada")
                : Rotinas.all.isEmpty() ? Tr.t("Foco por horário ou agenda") : Rotinas.all.size() + (Rotinas.all.size() == 1 ? Tr.t(" rotina") : Tr.t(" rotinas"))}};
        LinearLayout row = null;
        for (int i = 0; i < cats.length; i++) {
            if (i % 2 == 0) {
                row = new LinearLayout(h);
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.bottomMargin = Ui.dp(10);
                list.addView(row, rl);
            }
            String[] c = cats[i];
            LinearLayout card = new LinearLayout(h);
            card.setOrientation(LinearLayout.VERTICAL);
            card.setBackground(Ui.rounded(Ui.CARD, 18));
            card.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(14));
            TextView g = Ui.text(h, c[1], 26, Ui.TEXT, 400);
            card.addView(g);
            TextView t = Ui.text(h, c[2], 16, Ui.TEXT, 700);
            t.setPadding(0, Ui.dp(10), 0, Ui.dp(3));
            card.addView(t);
            TextView sub = Ui.text(h, c[3], 12, Ui.TEXT2, 500);
            sub.setMaxLines(2);
            card.addView(sub);
            card.setOnClickListener(v -> settingsPage(c[0]));
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, Ui.dp(124), 1);
            if (i % 2 == 1) cl.leftMargin = Ui.dp(10);
            row.addView(card, cl);
        }
    }

    /** Aplica um ajuste que muda ícones ou grade: recria a tela e volta para esta página. */
    private void apply(String page) {
        Prefs.reopen(page);
        h.applySettings();
    }

    /** Barra de tamanho dos ícones (como a de volume) com uma prévia que cresce junto. */
    private void iconSizeBar(LinearLayout list, String id) {
        LinearLayout head = new LinearLayout(h);
        head.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(6));
        TextView title = Ui.text(h, Tr.t("TAMANHO DOS ÍCONES"), 12, Ui.TEXT2, 700);
        head.addView(title, new LinearLayout.LayoutParams(0, -2, 1));
        TextView pct = Ui.text(h, Prefs.iconLabel(Prefs.iconDp()), 12, Ui.TEXT2, 700);
        head.addView(pct);
        list.addView(head);

        LinearLayout card = new LinearLayout(h);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(Ui.rounded(Ui.CARD, 16));
        card.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(14));
        // Prévia: os apps do dock no tamanho escolhido
        LinearLayout prev = new LinearLayout(h);
        prev.setGravity(Gravity.CENTER);
        prev.setMinimumHeight(Ui.dp(Prefs.ICON_MAX + 8));
        java.util.List<ImageView> imgs = new java.util.ArrayList<>();
        for (Item it : h.model.dock) {
            AppInfo a = it.key == null ? null : h.model.app(it.key);
            if (a == null || a.icon == null || imgs.size() == 4) continue;
            ImageView iv = new ImageView(h);
            iv.setImageBitmap(a.raw != null ? Icons.render(a.raw, Ui.dp(Prefs.ICON_MAX)) : a.icon);
            iv.setScaleType(ImageView.ScaleType.FIT_CENTER);
            imgs.add(iv);
            prev.addView(iv, new LinearLayout.LayoutParams(0, Ui.dp(Prefs.ICON_MAX), 1));
        }
        java.util.function.IntConsumer show = dp -> {
            for (ImageView iv : imgs) {
                float s = dp / (float) Prefs.ICON_MAX;
                iv.setScaleX(s);
                iv.setScaleY(s);
            }
            pct.setText(Prefs.iconLabel(dp));
        };
        show.accept(Prefs.iconDp());
        if (!imgs.isEmpty()) card.addView(prev, new LinearLayout.LayoutParams(-1, -2));
        Slider bar = new Slider(h, Prefs.ICON_MIN, Prefs.ICON_MAX, Prefs.iconDp());
        bar.setListener((v, done) -> {
            show.accept(v);
            if (done && v != Prefs.iconDp()) { Prefs.put("tamanhoDp", v); apply(id); }
        });
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, -2);
        bl.topMargin = imgs.isEmpty() ? 0 : Ui.dp(12);
        card.addView(bar, bl);
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
        cl.bottomMargin = Ui.dp(10);
        list.addView(card, cl);
    }

    /** Barra do vidro como no iOS 27: Mais claro ↔ Padrão ↔ Mais tingido, com prévia sobre o papel de parede. */
    private void glassBar(LinearLayout list, String id) {
        TextView gt = Ui.text(h, Tr.t("VIDRO"), 12, Ui.TEXT2, 700);
        gt.setPadding(Ui.dp(4), 0, 0, Ui.dp(6));
        list.addView(gt);
        LinearLayout card = new LinearLayout(h);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackground(Ui.rounded(Ui.CARD, 16));
        card.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(12));
        // Prévia: um pedaço do papel de parede com um botão e um mini dock de vidro
        FrameLayout prev = new FrameLayout(h);
        ImageView wall = new ImageView(h);
        wall.setScaleType(ImageView.ScaleType.CENTER_CROP);
        if (h.wallpaper != null) wall.setImageBitmap(h.wallpaper);
        else wall.setBackgroundColor(Icons.wall);
        prev.addView(wall, new FrameLayout.LayoutParams(-1, -1));
        TextView pill = Ui.text(h, Tr.t("⌕  Pesquisar"), 13, Ui.ON_GLASS, 600);
        pill.setGravity(Gravity.CENTER);
        pill.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        prev.addView(pill, new FrameLayout.LayoutParams(-2, Ui.dp(30), Gravity.CENTER_HORIZONTAL | Gravity.TOP));
        ((FrameLayout.LayoutParams) pill.getLayoutParams()).topMargin = Ui.dp(22);
        LinearLayout dock = new LinearLayout(h);
        dock.setGravity(Gravity.CENTER);
        int n = 0;
        for (Item it : h.model.dock) {
            AppInfo a = it.key == null ? null : h.model.app(it.key);
            if (a == null || a.icon == null || n++ == 4) continue;
            ImageView iv = new ImageView(h);
            iv.setImageBitmap(a.icon);
            LinearLayout.LayoutParams il = new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40));
            il.leftMargin = il.rightMargin = Ui.dp(8);
            dock.addView(iv, il);
        }
        FrameLayout.LayoutParams dl = new FrameLayout.LayoutParams(-1, Ui.dp(60), Gravity.BOTTOM);
        dl.leftMargin = dl.rightMargin = dl.bottomMargin = Ui.dp(12);
        prev.addView(dock, dl);
        // Desfoque por trás do vidro, como no dock de verdade: o papel de parede desfocado e recortado
        View[] glassViews = {pill, dock};
        ImageView[] blurs = new ImageView[2];
        if (h.wallpaper != null) for (int k = 0; k < 2; k++) {
            ImageView bv = new ImageView(h);
            bv.setImageBitmap(h.wallpaper);
            bv.setScaleType(ImageView.ScaleType.CENTER_CROP);
            bv.setRenderEffect(android.graphics.RenderEffect.createBlurEffect(Ui.dp(14), Ui.dp(14), android.graphics.Shader.TileMode.CLAMP));
            blurs[k] = bv;
            prev.addView(bv, prev.indexOfChild(glassViews[k]));
        }
        prev.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            for (int k = 0; k < 2; k++) {
                ImageView bv = blurs[k];
                View g = glassViews[k];
                if (bv == null || g.getWidth() == 0) continue;
                // A imagem tem o tamanho da prévia; o recorte mostra só a parte atrás do vidro
                bv.setLayoutParams(new FrameLayout.LayoutParams(r - l, b - t));
                bv.setClipBounds(new android.graphics.Rect(g.getLeft(), g.getTop(), g.getRight(), g.getBottom()));
                bv.setOutlineProvider(new android.view.ViewOutlineProvider() {
                    @Override public void getOutline(View vv, android.graphics.Outline o) {
                        o.setRoundRect(g.getLeft(), g.getTop(), g.getRight(), g.getBottom(), g == dock ? Ui.dp(26) : g.getHeight() / 2f);
                    }
                });
                bv.setClipToOutline(true);
            }
        });
        Ui.roundClip(prev, 14);
        card.addView(prev, new LinearLayout.LayoutParams(-1, Ui.dp(170)));
        java.util.function.IntConsumer show = v -> {
            float f = Ui.glassF;
            Ui.glassF = 0.25f + 1.5f * v / 100f;
            int base = Ui.light ? 0x80FFFFFF : 0x73121216;
            pill.setBackground(new Glass(Ui.glassy(base), Ui.dp(15)));
            dock.setBackground(new Glass(Ui.glassy(base), Ui.dp(26)));
            Ui.glassF = f;
        };
        show.accept(Prefs.glass());
        Slider bar = new Slider(h, 0, 100, Prefs.glass());
        bar.setStops(0, 50, 100);
        bar.setListener((v, done) -> {
            show.accept(v);
            if (done && v != Prefs.glass()) { Prefs.put("vidro", v); apply(id); }
        });
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, -2);
        bl.topMargin = Ui.dp(12);
        card.addView(bar, bl);
        LinearLayout marks = new LinearLayout(h);
        marks.setPadding(Ui.dp(4), Ui.dp(6), Ui.dp(4), 0);
        String[] names = {Tr.t("Mais claro"), Tr.t("Padrão"), Tr.t("Mais tingido")};
        int[] grav = {Gravity.START, Gravity.CENTER_HORIZONTAL, Gravity.END};
        for (int k = 0; k < 3; k++) {
            TextView t = Ui.text(h, names[k], 12, Ui.TEXT2, 600);
            t.setGravity(grav[k]);
            int val = k * 50;
            t.setOnClickListener(v -> { if (val != Prefs.glass()) { Prefs.put("vidro", val); apply(id); } });
            marks.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        card.addView(marks);
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
        cl.bottomMargin = Ui.dp(10);
        list.addView(card, cl);
    }

    void settingsPage(String id) {
        switch (id) {
            case "aparencia": appearance(); return;
            case "gestos": gesturesPage(); return;
            case "rotinas": routinesPage(); return;
            case "papel": wallpaperPage(); return;
            case "copia": backupPage(); return;
            case "icones": {
                LinearLayout list = page(Tr.t("Ícones e nomes"));
                iconSizeBar(list, id);
                option(list, Tr.t("Nomes dos apps"), null, new String[]{Tr.t("Mostrar"), Tr.t("Esconder")}, Prefs.labels() ? 0 : 1,
                    k -> { Prefs.put("nomes", k == 0); apply(id); });
                return;
            }
            case "tela": {
                LinearLayout list = page(Tr.t("Tela de Início"));
                option(list, Tr.t("Grade"), Tr.t("Colunas × linhas. O que não couber passa para a próxima página."), Prefs.GRIDS, Prefs.grid(),
                    k -> { Prefs.put("grade", k); apply(id); });
                option(list, Tr.t("Posição dos ícones"), Tr.t("Livre: cada app fica onde você soltar. Em ordem: tudo encostado no começo."),
                    new String[]{Tr.t("Livre"), Tr.t("Em ordem")}, Prefs.free() ? 0 : 1, k -> { Prefs.put("livre", k == 0); apply(id); });
                option(list, Tr.t("Acima do dock"), Tr.t("Como no iOS 26: o botão Pesquisar; os pontinhos aparecem ao trocar de página."),
                    new String[]{Tr.t("Pesquisar"), Tr.t("Pontinhos")}, Prefs.searchPill() ? 0 : 1, k -> { Prefs.put("pesquisar", k == 0); apply(id); });
                option(list, Tr.t("StandBy"), Tr.t("Carregando e deitado na horizontal, a tela vira um relógio grande com a agenda, o clima e a bateria. À noite fica vermelho e fraco."),
                    new String[]{Tr.t("Ligado"), Tr.t("Desligado")}, Prefs.standby() ? 0 : 1, k -> Prefs.put("standby", k == 0));
                option(list, Tr.t("Apps novos"), Tr.t("Onde aparece um app recém-instalado."),
                    new String[]{Tr.t("Tela de Início"), Tr.t("Só na Biblioteca")}, h.model.addNewToHome ? 0 : 1,
                    k -> { h.model.addNewToHome = k == 0; h.model.save(); });
                return;
            }
            case "vidro": {
                LinearLayout list = page(Tr.t("Vidro e movimento"));
                option(list, Tr.t("Brilho do vidro"), Tr.t("A borda do dock, das pastas e dos botões brilha do lado da luz quando você inclina o celular."),
                    new String[]{Tr.t("Se move"), Tr.t("Parado")}, Prefs.motion() ? 0 : 1, k -> { Prefs.put("brilho", k == 0); apply(id); });
                glassBar(list, id);
                option(list, Tr.t("Escurecer no modo escuro"), Tr.t("À noite (ou no modo Escuro) o papel de parede fica um pouco mais escuro e os ícones aparecem melhor."),
                    new String[]{Tr.t("Ligado"), Tr.t("Desligado")}, Prefs.dim() ? 0 : 1, k -> { Prefs.put("escurecer", k == 0); apply(id); });
                option(list, Tr.t("Cena espacial"), Tr.t("O papel de parede ganha profundidade: o que está na frente do céu se mexe separado do fundo quando você inclina o celular."),
                    new String[]{Tr.t("Ligada"), Tr.t("Desligada")}, Prefs.spatial() ? 0 : 1, k -> { Prefs.put("cena", k == 0); apply(id); });
                option(list, Tr.t("Animação ao voltar de um app"), null, new String[]{Tr.t("Ligada"), Tr.t("Desligada")}, Prefs.anim() ? 0 : 1,
                    k -> Prefs.put("animacao", k == 0));
                return;
            }
            case "bolinhas": {
                LinearLayout list = page(Tr.t("Notificações"));
                boolean need = Prefs.badges() && !Badges.connected;
                option(list, Tr.t("Bolinhas nos ícones"), need ? Tr.t("Falta permitir: toque em Ligadas para abrir a permissão do Android.") : null,
                    new String[]{Tr.t("Ligadas"), Tr.t("Desligadas")}, Prefs.badges() ? 0 : 1, k -> {
                        Prefs.put("bolinhas", k == 0);
                        if (k == 0 && !Badges.connected) h.askBadgeAccess();
                        h.refreshBadges();
                    });
                return;
            }
            case "organizar": {
                LinearLayout list = page(Tr.t("Organizar"));
                LinearLayout org = card();
                org.setBackground(Ui.rounded(Ui.CARD, 16));
                list.addView(org);
                TextView i1 = Ui.text(h, "▦", 18, Ui.TEXT, 600); i1.setGravity(Gravity.CENTER);
                pickRow(org, i1, Tr.t("Editar Páginas"), () -> { closeAll(); h.setEditing(true); pages(); });
                TextView i2 = Ui.text(h, "✦", 18, Ui.TEXT, 600); i2.setGravity(Gravity.CENTER);
                pickRow(org, i2, Tr.t("Organizar em pastas por categoria"), () -> { closeAll(); h.autoOrganize(); });
                TextView i3 = Ui.text(h, "🔒", 16, Ui.TEXT, 600); i3.setGravity(Gravity.CENTER);
                pickRow(org, i3, Tr.t("Apps Ocultos"), () -> { closeAll(); h.openHidden(); });
            }
        }
    }

    private LinearLayout page(String title) {
        LinearLayout sheet = sheet(title, false);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        return list;
    }

    // ---------- Aparência: modo e estilo dos ícones, com prévias ----------

    private void appearance() {
        LinearLayout list = page(Tr.t("Aparência"));
        TextView m = Ui.text(h, Tr.t("MODO"), 12, Ui.TEXT2, 700);
        m.setPadding(Ui.dp(4), 0, 0, Ui.dp(8));
        list.addView(m);
        LinearLayout modes = new LinearLayout(h);
        list.addView(modes);
        for (int k = 0; k < 3; k++) {
            int kk = k;
            boolean light = k == 1 || (k == 0 && Ui.light);
            View card = previewCard(Prefs.MODES[k], k == Prefs.mode(), modeMock(light, k == 0));
            card.setOnClickListener(v -> { if (kk != Prefs.mode()) { Prefs.put("modo", kk); apply("aparencia"); } });
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(0, -2, 1);
            if (k > 0) l.leftMargin = Ui.dp(8);
            modes.addView(card, l);
        }
        TextView st = Ui.text(h, Tr.t("ÍCONES"), 12, Ui.TEXT2, 700);
        st.setPadding(Ui.dp(4), Ui.dp(22), 0, Ui.dp(8));
        list.addView(st);
        LinearLayout styles = new LinearLayout(h);
        list.addView(styles);
        for (int k = 0; k < 4; k++) {
            int kk = k;
            View card = previewCard(Prefs.STYLES[k], k == Prefs.style(), iconsMock(k));
            card.setOnClickListener(v -> { if (kk != Prefs.style()) { Prefs.put("estilo", kk); apply("aparencia"); } });
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(0, -2, 1);
            if (k > 0) l.leftMargin = Ui.dp(6);
            styles.addView(card, l);
        }
        if (Prefs.style() == 2) {
            // Tingido: escolher a cor (ou a do papel de parede) e a intensidade
            TextView ct = Ui.text(h, Tr.t("COR DO TINGIDO"), 12, Ui.TEXT2, 700);
            ct.setPadding(Ui.dp(4), Ui.dp(22), 0, Ui.dp(8));
            list.addView(ct);
            android.widget.HorizontalScrollView hs = new android.widget.HorizontalScrollView(h);
            hs.setHorizontalScrollBarEnabled(false);
            LinearLayout sw = new LinearLayout(h);
            hs.addView(sw);
            for (int c : Prefs.TINTS) {
                TextView dot = Ui.text(h, c == 0 ? "◐" : Prefs.tint() == c ? "✓" : "", 15, Ui.WHITE, 800);
                dot.setGravity(Gravity.CENTER);
                GradientDrawable g = new GradientDrawable();
                g.setShape(GradientDrawable.OVAL);
                g.setColor(c == 0 ? Icons.wall : c);
                if (Prefs.tint() == c) g.setStroke(Ui.dp(3), Ui.TEXT);
                dot.setBackground(g);
                dot.setOnClickListener(v -> { Prefs.put("cor", c); apply("aparencia"); });
                LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40));
                dl.rightMargin = Ui.dp(10);
                sw.addView(dot, dl);
            }
            list.addView(hs);
            // Cor escolhida no conta-gotas (fora da lista)
            boolean custom = Prefs.tint() != 0 && java.util.Arrays.stream(Prefs.TINTS).noneMatch(x -> x == Prefs.tint());
            TextView drop = Ui.text(h, (custom ? "●  " : "") + Tr.t("Conta-gotas: pegar a cor do papel de parede"), 15, Ui.WHITE, 700);
            if (custom) drop.setText(android.text.Html.fromHtml("<font color='#" + String.format("%06X", Prefs.tint() & 0xFFFFFF)
                + Tr.t("'>●</font>  Conta-gotas: pegar a cor do papel de parede"), 0));
            drop.setGravity(Gravity.CENTER);
            drop.setBackground(Ui.rounded(Ui.BLUE, 14));
            drop.setOnClickListener(v -> eyedropper());
            LinearLayout.LayoutParams dpl = new LinearLayout.LayoutParams(-1, Ui.dp(44));
            dpl.topMargin = Ui.dp(12);
            list.addView(drop, dpl);
            TextView hint = Ui.text(h, Tr.t("◐ = a cor do seu papel de parede"), 12, Ui.TEXT2, 500);
            hint.setPadding(Ui.dp(4), Ui.dp(6), 0, 0);
            list.addView(hint);
            TextView it = Ui.text(h, Tr.t("INTENSIDADE"), 12, Ui.TEXT2, 700);
            it.setPadding(Ui.dp(4), Ui.dp(18), 0, Ui.dp(4));
            list.addView(it);
            android.widget.SeekBar sb = new android.widget.SeekBar(h);
            sb.setMax(100);
            sb.setProgress(Prefs.intensity());
            sb.setOnSeekBarChangeListener(new android.widget.SeekBar.OnSeekBarChangeListener() {
                @Override public void onProgressChanged(android.widget.SeekBar s, int p, boolean u) { }
                @Override public void onStartTrackingTouch(android.widget.SeekBar s) { }
                @Override public void onStopTrackingTouch(android.widget.SeekBar s) { Prefs.put("intensidade", s.getProgress()); apply("aparencia"); }
            });
            list.addView(sb, new LinearLayout.LayoutParams(-1, Ui.dp(40)));
        }
        TextView dh = Ui.text(h, Tr.t("TELA HOJE"), 12, Ui.TEXT2, 700);
        dh.setPadding(Ui.dp(4), Ui.dp(22), 0, Ui.dp(8));
        list.addView(dh);
        option(list, Tr.t("Relógio"), Tr.t("Pequeno: a hora fica ao lado da data, no alto, e sobra espaço para a agenda e os widgets (iOS 27)."),
            new String[]{Tr.t("Grande"), Tr.t("Pequeno")}, Prefs.smallClock() ? 1 : 0, k -> {
                Prefs.put("relogioPequeno", k == 1);
                h.today.tick();
            });
        option(list, Tr.t("Relógio com profundidade"), Tr.t("A montanha (ou o que estiver na frente do céu no papel de parede) passa por cima dos números."),
            new String[]{Tr.t("Ligado"), Tr.t("Desligado")}, Prefs.depth() ? 0 : 1, k -> {
                Prefs.put("profundidade", k == 0);
                h.today.time.requestLayout();
                h.today.tick();
                h.today.time.invalidate();
            });
        if (Prefs.style() == 3) {
            TextView ct = Ui.text(h, Tr.t("Transparente segue o modo: vidro claro no Claro, vidro escuro no Escuro. Os widgets do Orbe também viram vidro."),
                13, Ui.TEXT2, 500);
            ct.setLineSpacing(0, 1.2f);
            ct.setPadding(Ui.dp(4), Ui.dp(16), Ui.dp(4), 0);
            list.addView(ct);
        }
    }

    /** Conta-gotas: o papel de parede em tela cheia; arraste e solte para escolher a cor do Tingido. */
    private void eyedropper() {
        Bitmap wp = h.wallpaper;
        if (wp == null) { Toast.makeText(h, Tr.t("Não consegui ler o papel de parede"), Toast.LENGTH_SHORT).show(); return; }
        FrameLayout l = new FrameLayout(h);
        l.setClickable(true);
        ImageView iv = new ImageView(h);
        iv.setScaleType(ImageView.ScaleType.FIT_XY);
        iv.setImageBitmap(wp);
        l.addView(iv, new FrameLayout.LayoutParams(-1, -1));
        TextView hint = Ui.text(h, Tr.t("Arraste o dedo e solte na cor que quiser"), 15, Ui.WHITE, 700);
        hint.setGravity(Gravity.CENTER);
        hint.setPadding(Ui.dp(16), Ui.dp(10), Ui.dp(16), Ui.dp(10));
        hint.setBackground(Ui.rounded(0x99000000, 20));
        FrameLayout.LayoutParams hl = new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        hl.topMargin = h.topInset + Ui.dp(16);
        l.addView(hint, hl);
        View loupe = new View(h);
        int ls = Ui.dp(72);
        loupe.setVisibility(View.INVISIBLE);
        l.addView(loupe, new FrameLayout.LayoutParams(ls, ls));
        int[] picked = {0};
        l.setOnTouchListener((v, e) -> {
            int x = Ui.clamp((int) (e.getX() / v.getWidth() * wp.getWidth()), 0, wp.getWidth() - 1);
            int y = Ui.clamp((int) (e.getY() / v.getHeight() * wp.getHeight()), 0, wp.getHeight() - 1);
            picked[0] = wp.getPixel(x, y) | 0xFF000000;
            GradientDrawable g = new GradientDrawable();
            g.setShape(GradientDrawable.OVAL);
            g.setColor(picked[0]);
            g.setStroke(Ui.dp(4), Ui.WHITE);
            loupe.setBackground(g);
            loupe.setElevation(Ui.dp(8));
            loupe.setX(e.getX() - ls / 2f);
            loupe.setY(e.getY() - ls * 1.6f);       // acima do dedo, para dar para ver
            loupe.setVisibility(View.VISIBLE);
            if (e.getActionMasked() == MotionEvent.ACTION_UP) {
                Prefs.put("cor", picked[0]);
                apply("aparencia");
            }
            return true;
        });
        push(l, false);
    }

    /** Cartão de prévia com o nome embaixo; o escolhido ganha borda. */
    private View previewCard(String name, boolean on, View mock) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setGravity(Gravity.CENTER_HORIZONTAL);
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(Ui.dp(16));
        g.setColor(Ui.CARD);
        if (on) g.setStroke(Ui.dp(2.5f), Ui.BLUE);
        c.setBackground(g);
        c.setPadding(Ui.dp(6), Ui.dp(8), Ui.dp(6), Ui.dp(10));
        c.addView(mock);
        TextView t = Ui.text(h, name, name.length() > 9 ? 11 : 13, on ? Ui.BLUE : Ui.TEXT, 700);
        t.setSingleLine();
        t.setPadding(0, Ui.dp(8), 0, 0);
        c.addView(t);
        return c;
    }

    /** Mini celular: o papel de parede, dois ícones e um dock de vidro no modo claro ou escuro. */
    private View modeMock(boolean light, boolean auto) {
        FrameLayout f = new FrameLayout(h);
        ImageView wp = new ImageView(h);
        wp.setScaleType(ImageView.ScaleType.CENTER_CROP);
        if (h.wallpaper != null) wp.setImageBitmap(h.wallpaper);
        else wp.setBackgroundColor(0xFF3A3F55);
        f.addView(wp, new FrameLayout.LayoutParams(-1, -1));
        View sheetMock = new View(h);
        sheetMock.setBackground(Ui.rounded(light ? 0xF2F2F2F7 : 0xF0232326, 6));
        FrameLayout.LayoutParams sl = new FrameLayout.LayoutParams(-1, Ui.dp(38), Gravity.TOP);
        sl.setMargins(Ui.dp(8), Ui.dp(10), Ui.dp(8), 0);
        f.addView(sheetMock, sl);
        View line1 = new View(h);
        line1.setBackground(Ui.rounded(light ? 0x59000000 : 0x8CFFFFFF, 2));
        FrameLayout.LayoutParams l1 = new FrameLayout.LayoutParams(Ui.dp(40), Ui.dp(4), Gravity.TOP);
        l1.setMargins(Ui.dp(16), Ui.dp(20), 0, 0);
        f.addView(line1, l1);
        View line2 = new View(h);
        line2.setBackground(Ui.rounded(light ? 0x33000000 : 0x4DFFFFFF, 2));
        FrameLayout.LayoutParams l2 = new FrameLayout.LayoutParams(Ui.dp(28), Ui.dp(4), Gravity.TOP);
        l2.setMargins(Ui.dp(16), Ui.dp(30), 0, 0);
        f.addView(line2, l2);
        View dockM = new View(h);
        dockM.setBackground(Ui.rounded(light ? 0x99FFFFFF : 0x40FFFFFF, 8));
        FrameLayout.LayoutParams dl = new FrameLayout.LayoutParams(-1, Ui.dp(18), Gravity.BOTTOM);
        dl.setMargins(Ui.dp(6), 0, Ui.dp(6), Ui.dp(6));
        f.addView(dockM, dl);
        if (auto) {
            TextView a = Ui.text(h, "◐", 16, Ui.WHITE, 700);
            a.setShadowLayer(Ui.dp(3), 0, 0, 0x99000000);
            f.addView(a, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        }
        Ui.roundClip(f, 10);
        f.setLayoutParams(new LinearLayout.LayoutParams(-1, Ui.dp(118)));
        return f;
    }

    /** Três apps seus desenhados no estilo k (sobre o papel de parede, como na tela). */
    private View iconsMock(int k) {
        FrameLayout f = new FrameLayout(h);
        ImageView wp = new ImageView(h);
        wp.setScaleType(ImageView.ScaleType.CENTER_CROP);
        if (h.wallpaper != null) wp.setImageBitmap(h.wallpaper);
        else wp.setBackgroundColor(0xFF3A3F55);
        f.addView(wp, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER);
        int old = Icons.style;
        Icons.style = k;
        int s = Ui.dp(26), n = 0;
        List<AppInfo> sample = h.model.mostUsed(4);
        if (sample.size() < 4) sample = h.model.sorted().subList(0, Math.min(4, h.model.sorted().size()));
        LinearLayout r = null;
        for (AppInfo a : sample) {
            if (a.raw == null) continue;
            if (n % 2 == 0) { r = new LinearLayout(h); col.addView(r); }
            ImageView iv = new ImageView(h);
            iv.setImageBitmap(Icons.render(a.raw, s));
            LinearLayout.LayoutParams il = new LinearLayout.LayoutParams(s, s);
            il.setMargins(Ui.dp(3), Ui.dp(3), Ui.dp(3), Ui.dp(3));
            r.addView(iv, il);
            if (++n == 4) break;
        }
        Icons.style = old;
        f.addView(col, new FrameLayout.LayoutParams(-1, -1));
        Ui.roundClip(f, 10);
        f.setLayoutParams(new LinearLayout.LayoutParams(-1, Ui.dp(82)));
        return f;
    }

    /** Linha de ajuste: título, explicação opcional e as opções em pílulas. */
    private void option(LinearLayout list, String title, String hint, String[] opts, int sel, java.util.function.IntConsumer pick) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(Ui.CARD, 16));
        c.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(14));
        TextView t = Ui.text(h, title, 16, Ui.TEXT, 600);
        c.addView(t);
        if (hint != null) {
            TextView hv = Ui.text(h, hint, 13, Ui.TEXT2, 400);
            hv.setPadding(0, Ui.dp(6), 0, 0);
            hv.setLineSpacing(0, 1.15f);
            c.addView(hv);
        }
        LinearLayout seg = new LinearLayout(h);
        seg.setBackground(Ui.rounded(Ui.FILL, 10));
        seg.setPadding(Ui.dp(3), Ui.dp(3), Ui.dp(3), Ui.dp(3));
        TextView[] tv = new TextView[opts.length];
        int[] cur = {sel};
        for (int k = 0; k < opts.length; k++) {
            tv[k] = Ui.text(h, opts[k], 14, Ui.TEXT, 600);
            tv[k].setGravity(Gravity.CENTER);
            tv[k].setBackground(k == sel ? Ui.rounded(Ui.SEG, 8) : null);
            int kk = k;
            tv[k].setOnClickListener(v -> {
                if (kk == cur[0]) return;
                cur[0] = kk;
                for (int m = 0; m < tv.length; m++) tv[m].setBackground(m == kk ? Ui.rounded(Ui.SEG, 8) : null);
                pick.accept(kk);
            });
            seg.addView(tv[k], new LinearLayout.LayoutParams(0, Ui.dp(34), 1));
        }
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(-1, -2);
        sl.topMargin = Ui.dp(12);
        c.addView(seg, sl);
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
        cl.bottomMargin = Ui.dp(10);
        list.addView(c, cl);
    }

    /** O "+" do modo de edição. */
    void add() {
        h.pendingStack = null;
        boolean today = h.pager.page == 0;
        LinearLayout sheet = sheet(today ? Tr.t("Adicionar em Hoje") : Tr.t("Adicionar"), false);
        FrameLayout content = new FrameLayout(h);
        String[] tabs = today ? new String[]{Tr.t("Widgets")} : new String[]{Tr.t("Widgets"), Tr.t("Apps"), Tr.t("Pasta")};
        LinearLayout seg = new LinearLayout(h);
        seg.setBackground(Ui.rounded(Ui.FILL, 10));
        seg.setPadding(Ui.dp(3), Ui.dp(3), Ui.dp(3), Ui.dp(3));
        TextView[] tv = new TextView[tabs.length];
        for (int k = 0; k < tabs.length; k++) {
            tv[k] = Ui.text(h, tabs[k], 14, Ui.TEXT, 600);
            tv[k].setGravity(Gravity.CENTER);
            int kk = k;
            tv[k].setOnClickListener(v -> {
                for (int m = 0; m < tv.length; m++) {
                    tv[m].setBackground(m == kk ? Ui.rounded(Ui.SEG, 8) : null);
                }
                content.removeAllViews();
                if (kk == 0) content.addView(widgetList(null));
                else if (kk == 1) content.addView(appPicker());
                else content.addView(folderMaker());
            });
            seg.addView(tv[k], new LinearLayout.LayoutParams(0, Ui.dp(32), 1));
        }
        LinearLayout.LayoutParams gl = new LinearLayout.LayoutParams(-1, -2);
        gl.leftMargin = gl.rightMargin = Ui.dp(16);
        gl.bottomMargin = Ui.dp(10);
        if (tabs.length > 1) sheet.addView(seg, gl);
        sheet.addView(content, new LinearLayout.LayoutParams(-1, -1));
        tv[0].performClick();
    }

    /** Escolher um widget para empilhar sobre este (stack != null) ou só a lista de widgets. */
    void widgets(Item stack) {
        LinearLayout sheet = sheet(stack != null ? Tr.t("Empilhar Widget") : Tr.t("Widgets"), false);
        sheet.addView(widgetList(stack), new LinearLayout.LayoutParams(-1, -1));
    }

    private View widgetList(Item stack) {
        LinearLayout list = new LinearLayout(h);
        ScrollView sv = scroller(list);
        if (stack != null) {
            TextView hint = Ui.text(h, Tr.t("O widget escolhido entra na pilha, no mesmo tamanho. Na tela, deslize para cima ou para baixo para trocar."),
                13, Ui.TEXT2, 400);
            hint.setLineSpacing(0, 1.2f);
            hint.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(6));
            list.addView(hint);
        } else {
            TextView hint = Ui.text(h, Tr.t("Dica: arraste um widget para cima de outro do mesmo tamanho para empilhar."),
                13, Ui.TEXT2, 400);
            hint.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(6));
            list.addView(hint);
        }
        if (stack == null) orbeSection(list);
        TreeMap<String, List<AppWidgetProviderInfo>> byApp = new TreeMap<>(h.model::compareLabels);
        for (UserHandle u : h.model.um.getUserProfiles())
            for (AppWidgetProviderInfo info : h.awm.getInstalledProvidersForProfile(u)) {
                String pkg = info.provider.getPackageName();
                AppInfo a = h.model.byPackage(pkg);
                String name = a != null ? a.label : pkg;
                byApp.computeIfAbsent(name, k -> new ArrayList<>()).add(info);
            }
        PackageManager pm = h.getPackageManager();
        for (Map.Entry<String, List<AppWidgetProviderInfo>> e : byApp.entrySet()) {
            LinearLayout ah = new LinearLayout(h);
            ah.setGravity(Gravity.CENTER_VERTICAL);
            ah.setPadding(Ui.dp(4), Ui.dp(18), 0, Ui.dp(8));
            AppInfo a = h.model.byPackage(e.getValue().get(0).provider.getPackageName());
            if (a != null && a.icon != null) {
                ImageView ic = new ImageView(h);
                ic.setImageBitmap(a.icon);
                ah.addView(ic, new LinearLayout.LayoutParams(Ui.dp(28), Ui.dp(28)));
            }
            TextView an = Ui.text(h, e.getKey(), 18, Ui.TEXT, 600);
            an.setPadding(Ui.dp(10), 0, 0, 0);
            ah.addView(an);
            list.addView(ah);
            for (AppWidgetProviderInfo info : e.getValue()) list.addView(widgetCard(info, pm, stack));
        }
        return sv;
    }

    /** Os widgets do Orbe, no topo da lista. */
    private void orbeSection(LinearLayout list) {
        TextView hd = Ui.text(h, Tr.t("✦  Orbe"), 18, Ui.TEXT, 700);
        hd.setPadding(Ui.dp(4), Ui.dp(14), 0, Ui.dp(8));
        list.addView(hd);
        for (String k : OrbeWidgets.KINDS) {
            LinearLayout c = new LinearLayout(h);
            c.setOrientation(LinearLayout.VERTICAL);
            c.setBackground(Ui.rounded(Ui.CARD, 18));
            c.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(12));
            LinearLayout top = new LinearLayout(h);
            top.setGravity(Gravity.CENTER_VERTICAL);
            TextView g = Ui.text(h, OrbeWidgets.glyph(k), 26, Ui.TEXT, 400);
            g.setGravity(Gravity.CENTER);
            g.setBackground(Ui.rounded(Ui.FILL, 12));
            top.addView(g, new LinearLayout.LayoutParams(Ui.dp(48), Ui.dp(48)));
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            tx.setPadding(Ui.dp(12), 0, 0, 0);
            tx.addView(Ui.text(h, OrbeWidgets.title(k), 16, Ui.TEXT, 600));
            TextView ab = Ui.text(h, OrbeWidgets.about(k), 13, Ui.TEXT2, 400);
            ab.setPadding(0, Ui.dp(3), 0, 0);
            ab.setLineSpacing(0, 1.1f);
            tx.addView(ab);
            top.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            c.addView(top);
            LinearLayout chips = new LinearLayout(h);
            chips.setPadding(0, Ui.dp(12), 0, 0);
            int[] sz = OrbeWidgets.sizes(k);
            for (int i = 0; i < sz.length; i++) {
                int[] d = dims(sz[i]);
                TextView chip = Ui.text(h, WIDGET_SIZES[sz[i]], 14, i == 1 || sz.length == 1 ? Ui.SEL_FG : Ui.TEXT, 600);
                chip.setGravity(Gravity.CENTER);
                chip.setBackground(Ui.rounded(i == 1 || sz.length == 1 ? Ui.SEL_BG : Ui.FILL, 15));
                chip.setOnClickListener(v -> h.addOrbeWidget(k, d[0], d[1]));
                LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(0, Ui.dp(34), 1);
                if (i > 0) pl.leftMargin = Ui.dp(8);
                chips.addView(chip, pl);
            }
            c.addView(chips);
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
            cl.bottomMargin = Ui.dp(10);
            list.addView(c, cl);
        }
        TextView hd2 = Ui.text(h, Tr.t("Dos apps"), 18, Ui.TEXT, 700);
        hd2.setPadding(Ui.dp(4), Ui.dp(14), 0, 0);
        list.addView(hd2);
    }

    /** Lista de todos os apps com "+" para pôr na página à mostra. */
    private View appPicker() {
        LinearLayout wrap = new LinearLayout(h);
        wrap.setOrientation(LinearLayout.VERTICAL);
        EditText q = searchField(Tr.t("Buscar app"));
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.bottomMargin = Ui.dp(8);
        wrap.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        wrap.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        Runnable fill = () -> {
            list.removeAllViews();
            String nq = Ui.norm(q.getText().toString().trim());
            for (AppInfo a : h.model.sorted()) {
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                LinearLayout r = appRow(a);
                boolean has = h.model.onHome(a.key);
                TextView b = Ui.text(h, has ? "✓" : "+", has ? 16 : 22, has ? Ui.TEXT2 : Ui.WHITE, 600);
                b.setGravity(Gravity.CENTER);
                b.setBackground(Ui.rounded(has ? Ui.FILL : Ui.BLUE, 15));
                b.setOnClickListener(v -> {
                    h.addToPage(Item.app(a.key));
                    b.setText("✓");
                    b.setTextSize(16);
                    b.setBackground(Ui.rounded(Ui.FILL, 15));
                    Toast.makeText(h, a.label + Tr.t(" adicionado"), Toast.LENGTH_SHORT).show();
                });
                r.addView(b, new LinearLayout.LayoutParams(Ui.dp(30), Ui.dp(30)));
                list.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
            }
        };
        watch(q, fill);
        fill.run();
        return wrap;
    }

    /** Nova pasta: nome, marcar os apps e "Criar". */
    private View folderMaker() {
        LinearLayout wrap = new LinearLayout(h);
        wrap.setOrientation(LinearLayout.VERTICAL);
        EditText name = searchField(Tr.t("Nome da pasta"));
        name.setText(Tr.t("Nova Pasta"));
        LinearLayout top = new LinearLayout(h);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.addView(name, new LinearLayout.LayoutParams(0, Ui.dp(40), 1));
        TextView create = Ui.text(h, Tr.t("Criar"), 15, Ui.WHITE, 700);
        create.setGravity(Gravity.CENTER);
        create.setBackground(Ui.rounded(Ui.BLUE, 20));
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(Ui.dp(92), Ui.dp(40));
        cl.leftMargin = Ui.dp(10);
        top.addView(create, cl);
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(-1, -2);
        tl.leftMargin = tl.rightMargin = Ui.dp(16);
        wrap.addView(top, tl);
        // Tamanho da pasta já na criação
        int[] size = {1};
        LinearLayout sz = new LinearLayout(h);
        for (int k = 0; k < 2; k++) {
            TextView c = Ui.text(h, k == 0 ? Tr.t("Pasta normal") : Tr.t("Pasta grande (2×2)"), 13, Ui.TEXT, 600);
            c.setGravity(Gravity.CENTER);
            sz.addView(c, new LinearLayout.LayoutParams(0, Ui.dp(32), 1));
        }
        Runnable paint = () -> {
            for (int k = 0; k < 2; k++) {
                TextView c = (TextView) sz.getChildAt(k);
                boolean on = (k + 1) == size[0];
                c.setTextColor(on ? Ui.SEL_FG : Ui.TEXT);
                c.setBackground(Ui.rounded(on ? Ui.SEL_BG : Ui.FILL, 9));
            }
        };
        for (int k = 0; k < 2; k++) {
            int kk = k;
            sz.getChildAt(k).setOnClickListener(v -> { size[0] = kk + 1; paint.run(); });
            if (k > 0) ((LinearLayout.LayoutParams) sz.getChildAt(k).getLayoutParams()).leftMargin = Ui.dp(8);
        }
        paint.run();
        LinearLayout.LayoutParams zl = new LinearLayout.LayoutParams(-1, -2);
        zl.leftMargin = zl.rightMargin = Ui.dp(16);
        zl.topMargin = Ui.dp(10);
        wrap.addView(sz, zl);
        EditText q = searchField(Tr.t("Buscar app"));
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.topMargin = Ui.dp(10);
        ql.bottomMargin = Ui.dp(8);
        wrap.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        wrap.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        ArrayList<String> chosen = new ArrayList<>();
        Runnable count = () -> create.setText(chosen.isEmpty() ? Tr.t("Criar") : Tr.t("Criar (") + chosen.size() + ")");
        Runnable fill = () -> {
            list.removeAllViews();
            String nq = Ui.norm(q.getText().toString().trim());
            for (AppInfo a : h.model.sorted()) {
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                LinearLayout r = appRow(a);
                TextView b = Ui.text(h, "", 15, Ui.WHITE, 700);
                b.setGravity(Gravity.CENTER);
                Runnable mark = () -> {
                    boolean on = chosen.contains(a.key);
                    b.setText(on ? "✓" : "");
                    b.setBackground(on ? Ui.rounded(Ui.BLUE, 13) : strokeCircle());
                };
                mark.run();
                r.setOnClickListener(v -> {
                    if (!chosen.remove(a.key)) chosen.add(a.key);
                    mark.run();
                    count.run();
                });
                r.addView(b, new LinearLayout.LayoutParams(Ui.dp(26), Ui.dp(26)));
                list.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
            }
        };
        watch(q, fill);
        fill.run();
        create.setOnClickListener(v -> {
            if (chosen.isEmpty()) {
                Toast.makeText(h, Tr.t("Marque os apps da pasta"), Toast.LENGTH_SHORT).show();
                return;
            }
            String n = name.getText().toString().trim();
            Item f = chosen.size() == 1 ? Item.app(chosen.get(0)) : Item.folder(n.isEmpty() ? Tr.t("Pasta") : n, chosen);
            if (f.type == Item.FOLDER) { f.w = size[0]; f.h = size[0]; }
            closeAll();
            h.addToPage(f);
        });
        return wrap;
    }

    private GradientDrawable strokeCircle() {
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setStroke(Ui.dp(1.5f), Ui.TEXT2);
        return g;
    }

    private EditText searchField(String hint) {
        EditText q = new EditText(h);
        q.setHint(hint);
        q.setHintTextColor(Ui.TEXT2);
        q.setTextColor(Ui.TEXT);
        q.setTextSize(16);
        q.setSingleLine();
        q.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        q.setBackground(Ui.rounded(Ui.FILL, 10));
        q.setPadding(Ui.dp(12), 0, Ui.dp(12), 0);
        return q;
    }

    private void watch(EditText q, Runnable r) {
        q.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void afterTextChanged(Editable s) { r.run(); }
        });
    }

    private LinearLayout appRow(AppInfo a) {
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(4), 0, Ui.dp(4), 0);
        ImageView iv = new ImageView(h);
        iv.setImageBitmap(a.icon);
        r.addView(iv, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40)));
        TextView t = Ui.text(h, a.label, 16, Ui.TEXT, 400);
        t.setSingleLine();
        t.setEllipsize(TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
        tl.leftMargin = Ui.dp(14);
        r.addView(t, tl);
        return r;
    }

    private View widgetCard(AppWidgetProviderInfo info, PackageManager pm, Item stack) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(Ui.CARD, 18));
        c.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(12));
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, -2);
        cl.bottomMargin = Ui.dp(10);
        c.setLayoutParams(cl);
        ImageView prev = new ImageView(h);
        prev.setScaleType(ImageView.ScaleType.FIT_CENTER);
        c.addView(prev, new LinearLayout.LayoutParams(-1, Ui.dp(120)));
        h.bg.execute(() -> {
            Drawable d = null;
            try { d = info.loadPreviewImage(h, 0); } catch (Exception ignored) { }
            if (d == null) try { d = info.loadIcon(h, 0); } catch (Exception ignored) { }
            Drawable fd = d;
            h.ui.post(() -> prev.setImageDrawable(fd));
        });
        TextView n = Ui.text(h, info.loadLabel(pm), 15, Ui.TEXT, 500);
        n.setPadding(0, Ui.dp(10), 0, Ui.dp(8));
        c.addView(n);
        int cw = h.cellW(), ch = h.cellH();
        int needW = info.targetCellWidth > 0 ? info.targetCellWidth : (int) Math.ceil(info.minWidth / (double) cw);
        int needH = info.targetCellHeight > 0 ? info.targetCellHeight : (int) Math.ceil(info.minHeight / (double) ch);
        int def = needW <= 2 && needH <= 2 ? 0 : needH <= 2 ? 1 : 2;
        if (stack != null) {
            // Na pilha o tamanho é o da pilha
            TextView add = Ui.text(h, Tr.t("Empilhar aqui"), 14, Ui.WHITE, 600);
            add.setGravity(Gravity.CENTER);
            add.setBackground(Ui.rounded(Ui.BLUE, 15));
            add.setOnClickListener(v -> { h.pendingStack = stack; h.addWidget(info, stack.w, stack.h); });
            c.addView(add, new LinearLayout.LayoutParams(-1, Ui.dp(34)));
            return c;
        }
        LinearLayout chips = new LinearLayout(h);
        String[] names = {Tr.t("Pequeno"), Tr.t("Médio"), Tr.t("Grande")};
        int[][] sizes = {{2, 2}, {4, 2}, {4, 4}};
        for (int i = 0; i < 3; i++) {
            TextView chip = Ui.text(h, names[i], 14, i == def ? Ui.SEL_FG : Ui.TEXT, 600);
            chip.setGravity(Gravity.CENTER);
            chip.setBackground(Ui.rounded(i == def ? Ui.SEL_BG : Ui.FILL, 15));
            int[] s = sizes[i];
            chip.setOnClickListener(v -> { h.pendingStack = null; h.addWidget(info, s[0], s[1]); });
            LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(0, Ui.dp(34), 1);
            if (i > 0) pl.leftMargin = Ui.dp(8);
            chips.addView(chip, pl);
        }
        c.addView(chips);
        return c;
    }

    static ViewGroup.LayoutParams wrap() { return new ViewGroup.LayoutParams(-2, -2); }
}
