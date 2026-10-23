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
        if (v == folderLayer) commitFolderName();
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
            Entry e = new Entry(null, null, null, Ui.WHITE, null);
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

    static final String[] ICON_SIZES = {"Normal", "Grande"};
    static final String[] WIDGET_SIZES = {"Pequeno", "Médio", "Grande"};
    static final int[][] WIDGET_DIMS = {{2, 2}, {4, 2}, {4, 4}};

    static int widgetSizeIndex(Item it) { return it.w <= 2 ? 0 : it.h <= 2 ? 1 : 2; }

    void itemMenu(View anchor, Item it, List<Item> list) {
        ArrayList<Entry> e = new ArrayList<>();
        boolean onPage = list != h.model.dock && list != h.model.today;
        if (it.type == Item.APP) {
            AppInfo a = h.model.app(it.key);
            if (a == null) return;
            if (onPage) e.add(Entry.sizes(ICON_SIZES, it.big() ? 1 : 0, k -> h.resize(it, k + 1, k + 1)));
            addShortcuts(e, a);
            e.add(new Entry("Editar Tela de Início", "✎", null, Ui.WHITE, () -> h.setEditing(true)));
            e.add(new Entry("Informações do App", "ⓘ", null, Ui.WHITE, () -> h.appDetails(a)));
            e.add(new Entry("Ocultar App", "◌", null, Ui.WHITE, () -> h.hideApp(a)));
            e.add(new Entry("Remover App", "⊖", null, Ui.RED, () -> h.askRemove(it)));
        } else if (it.type == Item.FOLDER) {
            if (onPage) e.add(Entry.sizes(ICON_SIZES, it.big() ? 1 : 0, k -> h.resize(it, k + 1, k + 1)));
            e.add(new Entry("Abrir e Renomear", "✎", null, Ui.WHITE, () -> folder(it, anchor)));
            e.add(new Entry("Editar Tela de Início", "▦", null, Ui.WHITE, () -> h.setEditing(true)));
            e.add(new Entry("Remover Pasta", "⊖", null, Ui.RED, () -> h.askRemove(it)));
        } else if (it.widgetLike()) {
            e.add(Entry.sizes(WIDGET_SIZES, widgetSizeIndex(it), k -> h.resize(it, WIDGET_DIMS[k][0], WIDGET_DIMS[k][1])));
            if (it.appWidget()) e.add(new Entry(it.type == Item.STACK ? "Adicionar Widget à Pilha" : "Empilhar Outro Widget", "❐", null, Ui.WHITE,
                () -> widgets(it)));
            if (it.type == Item.STACK) {
                e.add(new Entry("Tirar Este da Pilha", "⇱", null, Ui.WHITE, () -> h.unstack(it)));
                e.add(new Entry(it.rotate ? "Rotação Inteligente: Ligada" : "Rotação Inteligente: Desligada", "↻", null, Ui.WHITE, () -> {
                    it.rotate = !it.rotate;
                    h.model.save();
                    android.widget.Toast.makeText(h, it.rotate ? "A pilha troca sozinha a cada 20 min" : "A pilha só troca quando você desliza",
                        android.widget.Toast.LENGTH_SHORT).show();
                }));
            }
            if (onPage) e.add(new Entry("Editar Tela de Início", "▦", null, Ui.WHITE, () -> h.setEditing(true)));
            e.add(new Entry(it.type == Item.STACK ? "Remover Pilha" : "Remover Widget", "⊖", null, Ui.RED, () -> h.askRemove(it)));
        }
        boolean lifted = anchor instanceof IconView && !it.big();
        Bitmap lift = lifted ? ((IconView) anchor).iconBitmap() : null;
        menu(lifted ? ((IconView) anchor).img : anchor, e, lift);
    }

    void libraryMenu(View anchor, AppInfo a) {
        ArrayList<Entry> e = new ArrayList<>();
        addShortcuts(e, a);
        if (!h.model.onHome(a.key)) e.add(new Entry("Adicionar à Tela de Início", "⊕", null, Ui.WHITE, () -> h.addAppToHome(a)));
        e.add(new Entry("Informações do App", "ⓘ", null, Ui.WHITE, () -> h.appDetails(a)));
        if (h.model.isHidden(a)) e.add(new Entry("Mostrar App", "◉", null, Ui.WHITE, () -> { closeAll(); h.unhideApp(a); }));
        else e.add(new Entry("Ocultar App", "◌", null, Ui.WHITE, () -> { closeAll(); h.hideApp(a); }));
        e.add(new Entry("Excluir App", "⊖", null, Ui.RED, () -> h.uninstall(a)));
        menu(anchor, e, a.icon);
    }

    private void addShortcuts(List<Entry> e, AppInfo a) {
        List<ShortcutInfo> sc = h.shortcuts(a);
        for (ShortcutInfo s : sc) {
            Drawable d = null;
            try { d = h.la.getShortcutIconDrawable(s, 0); } catch (Exception ignored) { }
            CharSequence t = s.getShortLabel() != null ? s.getShortLabel() : s.getLongLabel();
            e.add(new Entry(String.valueOf(t), null, d, Ui.WHITE, () -> h.startShortcut(s)));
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
        panel.setBackground(Ui.rounded(Ui.SHEET, 16));
        panel.setElevation(Ui.dp(16));
        Ui.roundClip(panel, 16);
        for (int i = 0; i < entries.size(); i++) {
            Entry en = entries.get(i);
            if (en.chips != null) {
                LinearLayout cr = new LinearLayout(h);
                cr.setPadding(Ui.dp(10), Ui.dp(10), Ui.dp(10), Ui.dp(10));
                for (int k = 0; k < en.chips.length; k++) {
                    boolean on = k == en.sel;
                    TextView c = Ui.text(h, en.chips[k], 14, on ? 0xFF000000 : Ui.WHITE, 600);
                    c.setGravity(Gravity.CENTER);
                    c.setBackground(Ui.rounded(on ? 0xFFE5E5EA : 0x29FFFFFF, 10));
                    int kk = k;
                    c.setOnClickListener(v -> { closeTop(); if (kk != en.sel) en.pick.accept(kk); });
                    LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, Ui.dp(36), 1);
                    if (k > 0) cl.leftMargin = Ui.dp(6);
                    cr.addView(c, cl);
                }
                panel.addView(cr);
                if (i < entries.size() - 1) {
                    View div = new View(h);
                    div.setBackgroundColor(0x40000000);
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
                div.setBackgroundColor(en.groupEnd ? 0x40000000 : 0x26FFFFFF);
                panel.addView(div, new LinearLayout.LayoutParams(-1, en.groupEnd ? Ui.dp(7) : Math.max(1, Ui.dp(0.5f))));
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
        TextView t = Ui.text(h, title, 17, Ui.WHITE, 600);
        t.setGravity(Gravity.CENTER);
        t.setPadding(Ui.dp(18), Ui.dp(20), Ui.dp(18), msg == null ? Ui.dp(18) : Ui.dp(6));
        card.addView(t);
        if (msg != null) {
            TextView m = Ui.text(h, msg, 13, 0xCCFFFFFF, 400);
            m.setGravity(Gravity.CENTER);
            m.setLineSpacing(0, 1.2f);
            m.setPadding(Ui.dp(18), 0, Ui.dp(18), Ui.dp(18));
            card.addView(m);
        }
        for (int i = 0; i < labels.length; i++) {
            View div = new View(h);
            div.setBackgroundColor(0x33FFFFFF);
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
        e.add(new Entry("Tirar da Pasta", "⇱", null, Ui.WHITE, () -> {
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
        e.add(new Entry("Informações do App", "ⓘ", null, Ui.WHITE, () -> h.appDetails(a)));
        e.add(new Entry("Excluir App", "⊖", null, Ui.RED, () -> h.uninstall(a)));
        menu(iv.img, e, a.icon);
    }

    // ---------- Busca (deslizar para baixo) ----------

    private View spotlight;
    private EditText field;
    private LinearLayout results;
    private ScrollView resultsScroll;
    private Runnable firstAction;

    static final String[][] SETTINGS = {
        {"Wi-Fi", Settings.ACTION_WIFI_SETTINGS, "wifi internet rede"},
        {"Bluetooth", Settings.ACTION_BLUETOOTH_SETTINGS, "fone relogio"},
        {"Rede e internet", Settings.ACTION_WIRELESS_SETTINGS, "dados moveis chip sim 5g roteador hotspot ponto de acesso"},
        {"Bateria", Intent.ACTION_POWER_USAGE_SUMMARY, "energia carga"},
        {"Tela", Settings.ACTION_DISPLAY_SETTINGS, "brilho modo escuro fonte"},
        {"Som e vibração", Settings.ACTION_SOUND_SETTINGS, "volume toque vibrar"},
        {"Notificações", "android.settings.NOTIFICATION_SETTINGS", "avisos"},
        {"Não perturbe", "android.settings.ZEN_MODE_SETTINGS", "silencio foco"},
        {"Apps", Settings.ACTION_APPLICATION_SETTINGS, "aplicativos"},
        {"Apps padrão", Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS, "navegador padrao"},
        {"Tela inicial padrão", Settings.ACTION_HOME_SETTINGS, "launcher"},
        {"Armazenamento", Settings.ACTION_INTERNAL_STORAGE_SETTINGS, "espaco memoria"},
        {"Localização", Settings.ACTION_LOCATION_SOURCE_SETTINGS, "gps"},
        {"Segurança", Settings.ACTION_SECURITY_SETTINGS, "senha bloqueio digital"},
        {"Privacidade", Settings.ACTION_PRIVACY_SETTINGS, "permissoes"},
        {"Contas", Settings.ACTION_SYNC_SETTINGS, "google sincronizar"},
        {"Acessibilidade", Settings.ACTION_ACCESSIBILITY_SETTINGS, ""},
        {"Idiomas", Settings.ACTION_LOCALE_SETTINGS, "idioma lingua"},
        {"Teclado", Settings.ACTION_INPUT_METHOD_SETTINGS, ""},
        {"Data e hora", Settings.ACTION_DATE_SETTINGS, "relogio fuso"},
        {"Modo avião", Settings.ACTION_AIRPLANE_MODE_SETTINGS, "aviao"},
        {"NFC", Settings.ACTION_NFC_SETTINGS, "pagamento aproximacao"},
        {"Uso de dados", Settings.ACTION_DATA_USAGE_SETTINGS, "consumo"},
        {"Papel de parede", Intent.ACTION_SET_WALLPAPER, "fundo tema"},
        {"Opções do desenvolvedor", Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS, "dev usb depuracao"},
        {"Sobre o telefone", Settings.ACTION_DEVICE_INFO_SETTINGS, "versao android"},
        {"Configurações", Settings.ACTION_SETTINGS, "ajustes"},
    };

    void spotlight() {
        if (spotlight != null) return;
        FrameLayout l = layer(0x47000000);
        LinearLayout col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(14), h.topInset + Ui.dp(10), Ui.dp(14), 0);
        LinearLayout bar = new LinearLayout(h);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        field = new EditText(h);
        field.setHint("Pesquisar");
        field.setHintTextColor(0xA6FFFFFF);
        field.setTextColor(Ui.WHITE);
        field.setTextSize(17);
        field.setSingleLine();
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        field.setImeOptions(EditorInfo.IME_ACTION_GO);
        field.setBackground(Ui.glass(12));
        field.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        field.setCompoundDrawablePadding(Ui.dp(8));
        bar.addView(field, new LinearLayout.LayoutParams(0, Ui.dp(42), 1));
        TextView cancel = Ui.text(h, "Cancelar", 16, Ui.WHITE, 500);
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
            section("Sugestões de Apps");
            results.addView(appGrid(sug));
            return;
        }
        Double calc = Calc.eval(q);
        if (calc != null) {
            String r = Calc.format(calc);
            section("Calculadora");
            LinearLayout c = card();
            TextView expr = Ui.text(h, q, 14, 0xB3FFFFFF, 400);
            expr.setPadding(Ui.dp(16), Ui.dp(14), Ui.dp(16), Ui.dp(2));
            TextView val = Ui.text(h, "= " + r, 30, Ui.WHITE, 600);
            val.setPadding(Ui.dp(16), Ui.dp(4), Ui.dp(16), Ui.dp(14));
            c.addView(expr);
            c.addView(val);
            Runnable copy = () -> {
                h.getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("resultado", r));
                Toast.makeText(h, "Resultado copiado", Toast.LENGTH_SHORT).show();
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
            section("Apps");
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
                    if (c == null) { section("Contatos"); c = card(); results.addView(c); }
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
        // Configurações
        LinearLayout sc = null;
        int ns = 0;
        for (String[] s : SETTINGS) {
            if (ns >= 4) break;
            if (!Ui.norm(s[0]).contains(nq) && !Ui.norm(s[2]).contains(nq)) continue;
            if (sc == null) { section("Configurações"); sc = card(); results.addView(sc); }
            ns++;
            String action = s[1];
            row(sc, "⚙", s[0], () -> {
                closeAll();
                try { h.startActivity(new Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); } catch (Exception e) {
                    Toast.makeText(h, "Não disponível neste celular", Toast.LENGTH_SHORT).show();
                }
            });
        }
        // Web e Play Store
        section("Mais");
        LinearLayout w = card();
        results.addView(w);
        Runnable web = () -> {
            closeAll();
            Intent i = new Intent(Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, q);
            try { h.startActivity(i); } catch (Exception e) {
                h.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(q))));
            }
        };
        row(w, "⌕", "Pesquisar na web: “" + q + "”", web);
        row(w, "▶", "Buscar “" + q + "” na Play Store", () -> {
            closeAll();
            try { h.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("market://search?q=" + Uri.encode(q)))); } catch (Exception ignored) { }
        });
        if (h.checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED)
            row(w, "☺", "Buscar também nos contatos", () -> h.requestPermissions(new String[]{Manifest.permission.READ_CONTACTS}, Home.REQ_CONTACTS));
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
        TextView t = Ui.text(h, title, 15, 0xE6FFFFFF, 700);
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
            d.setBackgroundColor(0x26FFFFFF);
            LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f)));
            dl.leftMargin = Ui.dp(60);
            card.addView(d, dl);
        }
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(12), 0, Ui.dp(14), 0);
        r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
        TextView g = Ui.text(h, glyph, 15, Ui.WHITE, 600);
        g.setGravity(Gravity.CENTER);
        g.setBackground(Ui.rounded(0x40FFFFFF, 17));
        r.addView(g, new LinearLayout.LayoutParams(Ui.dp(34), Ui.dp(34)));
        TextView t = Ui.text(h, text, 16, Ui.WHITE, 400);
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
        g.setColor(0xF71C1C1E);
        float r = Ui.dp(28);
        g.setCornerRadii(new float[]{r, r, r, r, 0, 0, 0, 0});
        sheet.setBackground(g);
        sheet.setClickable(true);
        LinearLayout head = new LinearLayout(h);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(Ui.dp(22), Ui.dp(20), Ui.dp(16), Ui.dp(10));
        TextView t = Ui.text(h, title, 26, Ui.WHITE, 700);
        head.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView x = Ui.text(h, "✕", 17, 0xCCFFFFFF, 600);
        x.setGravity(Gravity.CENTER);
        x.setBackground(Ui.rounded(0x33FFFFFF, 16));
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
            alert("Nenhum app oculto", "Para ocultar, segure um app e toque em Ocultar App.", new String[]{"OK"},
                new int[]{Ui.BLUE}, new Runnable[]{null});
            return;
        }
        open("Apps Ocultos", apps, null);
    }

    // ---------- Mover selecionados ----------

    void move() {
        int n = h.selected.size();
        LinearLayout sheet = sheet(n == 1 ? "Mover 1 item" : "Mover " + n + " itens", false);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        // Pasta nova
        LinearLayout nf = new LinearLayout(h);
        nf.setGravity(Gravity.CENTER_VERTICAL);
        EditText name = searchField("Nome da pasta nova");
        name.setText("Nova Pasta");
        nf.addView(name, new LinearLayout.LayoutParams(0, Ui.dp(42), 1));
        TextView mk = Ui.text(h, "Criar pasta", 14, Ui.WHITE, 700);
        mk.setGravity(Gravity.CENTER);
        mk.setBackground(Ui.rounded(Ui.BLUE, 20));
        mk.setOnClickListener(v -> {
            String s = name.getText().toString().trim();
            closeAll();
            h.moveSelected(null, s.isEmpty() ? "Pasta" : s, null);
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
            TextView t = Ui.text(h, "Para uma pasta", 15, 0xB3FFFFFF, 700);
            t.setPadding(Ui.dp(4), Ui.dp(20), 0, Ui.dp(8));
            list.addView(t);
            LinearLayout c = card();
            list.addView(c);
            for (Item f : folders) {
                ImageView ic = new ImageView(h);
                ic.setImageBitmap(Icons.folder(h.model, f, h.iconPx));
                pickRow(c, ic, f.name + "  ·  " + f.apps.size() + " apps", () -> { closeAll(); h.moveSelected(f, null, null); });
            }
        }
        // Páginas
        TextView t = Ui.text(h, "Para uma página", 15, 0xB3FFFFFF, 700);
        t.setPadding(Ui.dp(4), Ui.dp(20), 0, Ui.dp(8));
        list.addView(t);
        LinearLayout c = card();
        list.addView(c);
        List<ArrayList<Item>> vis = h.model.visiblePages();
        for (int i = 0; i < vis.size(); i++) {
            ArrayList<Item> pg = vis.get(i);
            TextView num = Ui.text(h, String.valueOf(i + 1), 16, Ui.WHITE, 700);
            num.setGravity(Gravity.CENTER);
            num.setBackground(Ui.rounded(0x40FFFFFF, 10));
            pickRow(c, num, "Página " + (i + 1) + "  ·  " + pg.size() + " itens", () -> { closeAll(); h.moveSelected(null, null, pg); });
        }
        TextView plus = Ui.text(h, "+", 20, Ui.WHITE, 700);
        plus.setGravity(Gravity.CENTER);
        plus.setBackground(Ui.rounded(Ui.BLUE, 10));
        pickRow(c, plus, "Página nova", () -> {
            closeAll();
            ArrayList<Item> pg = new ArrayList<>();
            h.model.pages.add(pg);
            h.moveSelected(null, null, pg);
        });
    }

    private void pickRow(LinearLayout card, View icon, String text, Runnable run) {
        if (card.getChildCount() > 0) {
            View d = new View(h);
            d.setBackgroundColor(0x26FFFFFF);
            LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.5f)));
            dl.leftMargin = Ui.dp(62);
            card.addView(d, dl);
        }
        LinearLayout r = new LinearLayout(h);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(Ui.dp(12), 0, Ui.dp(14), 0);
        r.setBackground(h.getDrawable(android.R.drawable.list_selector_background));
        r.addView(icon, new LinearLayout.LayoutParams(Ui.dp(36), Ui.dp(36)));
        TextView t = Ui.text(h, text, 16, Ui.WHITE, 400);
        t.setSingleLine();
        t.setEllipsize(TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
        tl.leftMargin = Ui.dp(14);
        r.addView(t, tl);
        r.setOnClickListener(v -> run.run());
        card.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(56)));
    }

    // ---------- Editar Páginas (toque nos pontinhos no modo de edição) ----------

    void pages() {
        LinearLayout sheet = sheet("Editar Páginas", true);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        fillPages(list);
    }

    private void fillPages(LinearLayout list) {
        list.removeAllViews();
        TextView hint = Ui.text(h, "Desmarque para esconder uma página (os apps continuam na Biblioteca). As setas mudam a ordem.",
            13, 0xB3FFFFFF, 400);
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
            TextView left = Ui.text(h, "◀", 15, i > 0 ? Ui.WHITE : 0x40FFFFFF, 600);
            left.setGravity(Gravity.CENTER);
            left.setOnClickListener(v -> { if (idx > 0) { java.util.Collections.swap(h.model.pages, idx, idx - 1); pagesChanged(list); } });
            TextView chk = Ui.text(h, "", 15, Ui.WHITE, 700);
            chk.setGravity(Gravity.CENTER);
            Ui.styleCheck(chk, shown ? 2 : 1);
            chk.setOnClickListener(v -> {
                if (shown) {
                    if (h.model.visiblePages().size() <= 1) {
                        Toast.makeText(h, "Pelo menos uma página fica à mostra", Toast.LENGTH_SHORT).show();
                        return;
                    }
                    h.model.hiddenPages.add(pg);
                } else h.model.hiddenPages.remove(pg);
                pagesChanged(list);
            });
            TextView right = Ui.text(h, "▶", 15, i < h.model.pages.size() - 1 ? Ui.WHITE : 0x40FFFFFF, 600);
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
            TextView del = Ui.text(h, "Apagar página", 13, Ui.RED, 600);
            del.setPadding(0, Ui.dp(6), 0, 0);
            del.setGravity(Gravity.CENTER);
            del.setOnClickListener(v -> alert("Apagar a página " + (idx + 1) + "?",
                "Os apps continuam instalados, na Biblioteca de Apps. Widgets desta página são removidos.",
                new String[]{"Apagar", "Cancelar"}, new int[]{Ui.RED, Ui.BLUE},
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

    // ---------- Ajustes (⚙) ----------

    void settings() {
        LinearLayout sheet = sheet("Ajustes", false);
        LinearLayout list = new LinearLayout(h);
        sheet.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        LinearLayout org = card();
        org.setBackground(Ui.rounded(0xFF2C2C2E, 16));
        list.addView(org);
        TextView i1 = Ui.text(h, "▦", 18, Ui.WHITE, 600); i1.setGravity(Gravity.CENTER);
        pickRow(org, i1, "Editar Páginas", () -> { closeAll(); h.setEditing(true); pages(); });
        TextView i2 = Ui.text(h, "✦", 18, Ui.WHITE, 600); i2.setGravity(Gravity.CENTER);
        pickRow(org, i2, "Organizar em pastas por categoria", () -> { closeAll(); h.autoOrganize(); });
        TextView i3 = Ui.text(h, "🔒", 16, Ui.WHITE, 600); i3.setGravity(Gravity.CENTER);
        pickRow(org, i3, "Apps Ocultos", () -> { closeAll(); h.openHidden(); });
        View sp = new View(h);
        list.addView(sp, new LinearLayout.LayoutParams(1, Ui.dp(10)));
        option(list, "Estilo dos ícones", "Escuro e Tingido (na cor do papel de parede) como no iOS 18.",
            Prefs.STYLES, Prefs.style(), k -> { Prefs.put("estilo", k); h.applySettings(); });
        option(list, "Tamanho dos ícones", null, Prefs.SIZES, Prefs.size(), k -> { Prefs.put("tamanho", k); h.applySettings(); });
        option(list, "Grade da Tela de Início", "Colunas × linhas. O que não couber passa para a próxima página.",
            Prefs.GRIDS, Prefs.grid(), k -> { Prefs.put("grade", k); h.applySettings(); });
        option(list, "Posição dos ícones", "Livre: cada app fica onde você soltar, com espaços vazios. Em ordem: tudo encostado no começo.",
            new String[]{"Livre", "Em ordem"}, Prefs.free() ? 0 : 1, k -> { Prefs.put("livre", k == 0); h.applySettings(); });
        option(list, "Nomes dos apps", null, new String[]{"Mostrar", "Esconder"}, Prefs.labels() ? 0 : 1,
            k -> { Prefs.put("nomes", k == 0); h.applySettings(); });
        boolean need = Prefs.badges() && !Badges.connected;
        option(list, "Bolinhas de notificação", need ? "Falta permitir: toque em Ligadas para abrir a permissão do Android." : null,
            new String[]{"Ligadas", "Desligadas"}, Prefs.badges() ? 0 : 1, k -> {
                Prefs.put("bolinhas", k == 0);
                if (k == 0 && !Badges.connected) h.askBadgeAccess();
                h.refreshBadges();
            });
        option(list, "Animação ao voltar de um app", null, new String[]{"Ligada", "Desligada"}, Prefs.anim() ? 0 : 1,
            k -> Prefs.put("animacao", k == 0));
        option(list, "Apps novos", "Onde aparece um app recém-instalado.",
            new String[]{"Tela de Início", "Só na Biblioteca"}, h.model.addNewToHome ? 0 : 1, k -> {
                h.model.addNewToHome = k == 0;
                h.model.save();
            });
    }

    /** Linha de ajuste: título, explicação opcional e as opções em pílulas. */
    private void option(LinearLayout list, String title, String hint, String[] opts, int sel, java.util.function.IntConsumer pick) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.rounded(0xFF2C2C2E, 16));
        c.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(14));
        TextView t = Ui.text(h, title, 16, Ui.WHITE, 600);
        c.addView(t);
        if (hint != null) {
            TextView hv = Ui.text(h, hint, 13, 0x99FFFFFF, 400);
            hv.setPadding(0, Ui.dp(6), 0, 0);
            hv.setLineSpacing(0, 1.15f);
            c.addView(hv);
        }
        LinearLayout seg = new LinearLayout(h);
        seg.setBackground(Ui.rounded(0x29FFFFFF, 10));
        seg.setPadding(Ui.dp(3), Ui.dp(3), Ui.dp(3), Ui.dp(3));
        TextView[] tv = new TextView[opts.length];
        int[] cur = {sel};
        for (int k = 0; k < opts.length; k++) {
            tv[k] = Ui.text(h, opts[k], 14, Ui.WHITE, 600);
            tv[k].setGravity(Gravity.CENTER);
            tv[k].setBackground(k == sel ? Ui.rounded(0xFF636366, 8) : null);
            int kk = k;
            tv[k].setOnClickListener(v -> {
                if (kk == cur[0]) return;
                cur[0] = kk;
                for (int m = 0; m < tv.length; m++) tv[m].setBackground(m == kk ? Ui.rounded(0xFF636366, 8) : null);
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
        LinearLayout sheet = sheet(today ? "Adicionar em Hoje" : "Adicionar", false);
        FrameLayout content = new FrameLayout(h);
        String[] tabs = today ? new String[]{"Widgets"} : new String[]{"Widgets", "Apps", "Pasta"};
        LinearLayout seg = new LinearLayout(h);
        seg.setBackground(Ui.rounded(0x29FFFFFF, 10));
        seg.setPadding(Ui.dp(3), Ui.dp(3), Ui.dp(3), Ui.dp(3));
        TextView[] tv = new TextView[tabs.length];
        for (int k = 0; k < tabs.length; k++) {
            tv[k] = Ui.text(h, tabs[k], 14, Ui.WHITE, 600);
            tv[k].setGravity(Gravity.CENTER);
            int kk = k;
            tv[k].setOnClickListener(v -> {
                for (int m = 0; m < tv.length; m++) {
                    tv[m].setBackground(m == kk ? Ui.rounded(0xFF636366, 8) : null);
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
        LinearLayout sheet = sheet(stack != null ? "Empilhar Widget" : "Widgets", false);
        sheet.addView(widgetList(stack), new LinearLayout.LayoutParams(-1, -1));
    }

    private View widgetList(Item stack) {
        LinearLayout list = new LinearLayout(h);
        ScrollView sv = scroller(list);
        if (stack != null) {
            TextView hint = Ui.text(h, "O widget escolhido entra na pilha, no mesmo tamanho. Na tela, deslize para cima ou para baixo para trocar.",
                13, 0xB3FFFFFF, 400);
            hint.setLineSpacing(0, 1.2f);
            hint.setPadding(Ui.dp(4), 0, Ui.dp(4), Ui.dp(6));
            list.addView(hint);
        } else {
            TextView hint = Ui.text(h, "Dica: arraste um widget para cima de outro do mesmo tamanho para empilhar.",
                13, 0xB3FFFFFF, 400);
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
            TextView an = Ui.text(h, e.getKey(), 18, Ui.WHITE, 600);
            an.setPadding(Ui.dp(10), 0, 0, 0);
            ah.addView(an);
            list.addView(ah);
            for (AppWidgetProviderInfo info : e.getValue()) list.addView(widgetCard(info, pm, stack));
        }
        return sv;
    }

    /** Os widgets do Orbe, no topo da lista. */
    private void orbeSection(LinearLayout list) {
        TextView hd = Ui.text(h, "✦  Orbe", 18, Ui.WHITE, 700);
        hd.setPadding(Ui.dp(4), Ui.dp(14), 0, Ui.dp(8));
        list.addView(hd);
        for (String k : OrbeWidgets.KINDS) {
            LinearLayout c = new LinearLayout(h);
            c.setOrientation(LinearLayout.VERTICAL);
            c.setBackground(Ui.rounded(0xFF2C2C2E, 18));
            c.setPadding(Ui.dp(14), Ui.dp(14), Ui.dp(14), Ui.dp(12));
            LinearLayout top = new LinearLayout(h);
            top.setGravity(Gravity.CENTER_VERTICAL);
            TextView g = Ui.text(h, OrbeWidgets.glyph(k), 26, Ui.WHITE, 400);
            g.setGravity(Gravity.CENTER);
            g.setBackground(Ui.rounded(0x29FFFFFF, 12));
            top.addView(g, new LinearLayout.LayoutParams(Ui.dp(48), Ui.dp(48)));
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            tx.setPadding(Ui.dp(12), 0, 0, 0);
            tx.addView(Ui.text(h, OrbeWidgets.title(k), 16, Ui.WHITE, 600));
            TextView ab = Ui.text(h, OrbeWidgets.about(k), 13, 0x99FFFFFF, 400);
            ab.setPadding(0, Ui.dp(3), 0, 0);
            ab.setLineSpacing(0, 1.1f);
            tx.addView(ab);
            top.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            c.addView(top);
            LinearLayout chips = new LinearLayout(h);
            chips.setPadding(0, Ui.dp(12), 0, 0);
            int[] sz = OrbeWidgets.sizes(k);
            for (int i = 0; i < sz.length; i++) {
                int[] d = WIDGET_DIMS[sz[i]];
                TextView chip = Ui.text(h, WIDGET_SIZES[sz[i]], 14, i == 1 || sz.length == 1 ? 0xFF000000 : Ui.WHITE, 600);
                chip.setGravity(Gravity.CENTER);
                chip.setBackground(Ui.rounded(i == 1 || sz.length == 1 ? 0xFFE5E5EA : 0x33FFFFFF, 15));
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
        TextView hd2 = Ui.text(h, "Dos apps", 18, Ui.WHITE, 700);
        hd2.setPadding(Ui.dp(4), Ui.dp(14), 0, 0);
        list.addView(hd2);
    }

    /** Lista de todos os apps com "+" para pôr na página à mostra. */
    private View appPicker() {
        LinearLayout wrap = new LinearLayout(h);
        wrap.setOrientation(LinearLayout.VERTICAL);
        EditText q = searchField("Buscar app");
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
                TextView b = Ui.text(h, has ? "✓" : "+", has ? 16 : 22, has ? 0xB3FFFFFF : Ui.WHITE, 600);
                b.setGravity(Gravity.CENTER);
                b.setBackground(Ui.rounded(has ? 0x1FFFFFFF : Ui.BLUE, 15));
                b.setOnClickListener(v -> {
                    h.addToPage(Item.app(a.key));
                    b.setText("✓");
                    b.setTextSize(16);
                    b.setBackground(Ui.rounded(0x1FFFFFFF, 15));
                    Toast.makeText(h, a.label + " adicionado", Toast.LENGTH_SHORT).show();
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
        EditText name = searchField("Nome da pasta");
        name.setText("Nova Pasta");
        LinearLayout top = new LinearLayout(h);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.addView(name, new LinearLayout.LayoutParams(0, Ui.dp(40), 1));
        TextView create = Ui.text(h, "Criar", 15, Ui.WHITE, 700);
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
            TextView c = Ui.text(h, k == 0 ? "Pasta normal" : "Pasta grande (2×2)", 13, Ui.WHITE, 600);
            c.setGravity(Gravity.CENTER);
            sz.addView(c, new LinearLayout.LayoutParams(0, Ui.dp(32), 1));
        }
        Runnable paint = () -> {
            for (int k = 0; k < 2; k++) {
                TextView c = (TextView) sz.getChildAt(k);
                boolean on = (k + 1) == size[0];
                c.setTextColor(on ? 0xFF000000 : Ui.WHITE);
                c.setBackground(Ui.rounded(on ? 0xFFE5E5EA : 0x29FFFFFF, 9));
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
        EditText q = searchField("Buscar app");
        LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, Ui.dp(40));
        ql.leftMargin = ql.rightMargin = Ui.dp(16);
        ql.topMargin = Ui.dp(10);
        ql.bottomMargin = Ui.dp(8);
        wrap.addView(q, ql);
        LinearLayout list = new LinearLayout(h);
        wrap.addView(scroller(list), new LinearLayout.LayoutParams(-1, -1));
        ArrayList<String> chosen = new ArrayList<>();
        Runnable count = () -> create.setText(chosen.isEmpty() ? "Criar" : "Criar (" + chosen.size() + ")");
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
                Toast.makeText(h, "Marque os apps da pasta", Toast.LENGTH_SHORT).show();
                return;
            }
            String n = name.getText().toString().trim();
            Item f = chosen.size() == 1 ? Item.app(chosen.get(0)) : Item.folder(n.isEmpty() ? "Pasta" : n, chosen);
            if (f.type == Item.FOLDER) { f.w = size[0]; f.h = size[0]; }
            closeAll();
            h.addToPage(f);
        });
        return wrap;
    }

    private GradientDrawable strokeCircle() {
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setStroke(Ui.dp(1.5f), 0x80FFFFFF);
        return g;
    }

    private EditText searchField(String hint) {
        EditText q = new EditText(h);
        q.setHint(hint);
        q.setHintTextColor(0x99FFFFFF);
        q.setTextColor(Ui.WHITE);
        q.setTextSize(16);
        q.setSingleLine();
        q.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        q.setBackground(Ui.rounded(0x29FFFFFF, 10));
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
        TextView t = Ui.text(h, a.label, 16, Ui.WHITE, 400);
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
        c.setBackground(Ui.rounded(0xFF2C2C2E, 18));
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
        TextView n = Ui.text(h, info.loadLabel(pm), 15, Ui.WHITE, 500);
        n.setPadding(0, Ui.dp(10), 0, Ui.dp(8));
        c.addView(n);
        int cw = h.cellW(), ch = h.cellH();
        int needW = info.targetCellWidth > 0 ? info.targetCellWidth : (int) Math.ceil(info.minWidth / (double) cw);
        int needH = info.targetCellHeight > 0 ? info.targetCellHeight : (int) Math.ceil(info.minHeight / (double) ch);
        int def = needW <= 2 && needH <= 2 ? 0 : needH <= 2 ? 1 : 2;
        if (stack != null) {
            // Na pilha o tamanho é o da pilha
            TextView add = Ui.text(h, "Empilhar aqui", 14, Ui.WHITE, 600);
            add.setGravity(Gravity.CENTER);
            add.setBackground(Ui.rounded(Ui.BLUE, 15));
            add.setOnClickListener(v -> { h.pendingStack = stack; h.addWidget(info, stack.w, stack.h); });
            c.addView(add, new LinearLayout.LayoutParams(-1, Ui.dp(34)));
            return c;
        }
        LinearLayout chips = new LinearLayout(h);
        String[] names = {"Pequeno", "Médio", "Grande"};
        int[][] sizes = {{2, 2}, {4, 2}, {4, 4}};
        for (int i = 0; i < 3; i++) {
            TextView chip = Ui.text(h, names[i], 14, i == def ? 0xFF000000 : Ui.WHITE, 600);
            chip.setGravity(Gravity.CENTER);
            chip.setBackground(Ui.rounded(i == def ? 0xFFE5E5EA : 0x33FFFFFF, 15));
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
