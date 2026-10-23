package dev.orbe.ratio;

import android.Manifest;
import android.content.ContentUris;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.provider.AlarmClock;
import android.provider.CalendarContract;
import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

/** Root: o essencial do celular a um toque — fixados, agenda, clima, tarefas, notas, contas, moedas, timer e busca. */
final class RootPanel extends FrameLayout {
    static final Locale BR = new Locale("pt", "BR");
    final Ratio r;
    private final ScrollView sv;
    private final LinearLayout col;
    private final SharedPreferences sp;
    private final TextView date;
    private final LinearLayout pins, agenda, weather, todos, notes, music;
    static final String[] IDS = {"fixados", "agenda", "clima", "musica", "tarefas", "notas", "calculadora", "moedas", "timer", "busca"};
    static final java.util.Set<String> PINNABLE = new java.util.HashSet<>(java.util.Arrays.asList("fixados", "agenda", "clima", "musica", "tarefas", "notas"));
    private final java.util.Map<String, View> blocks = new java.util.HashMap<>();
    private final java.util.Map<String, String> titles = new java.util.HashMap<>();
    private static JSONObject rates;
    private static long ratesAt;

    RootPanel(Ratio r) {
        super(r);
        this.r = r;
        sp = r.getSharedPreferences("root", 0);
        sv = new ScrollView(r);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        addView(sv, new LayoutParams(-1, -1));
        col = new LinearLayout(r);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(18), 0, Ui.dp(18), 0);
        sv.addView(col);
        col.addView(Ui.text(r, "Root", 36, Ui.fg, 800));
        date = Ui.text(r, "", 15, Ui.dim, 600);
        date.setPadding(0, Ui.dp(4), 0, Ui.dp(6));
        col.addView(date);

        pins = section("fixados", "Fixados", "+", () -> r.sheet.prompt("Fixar", "Algo importante para ver sempre", null, true, s -> {
            JSONArray a = arr("fixados");
            a.put(s);
            put("fixados", a);
            refresh();
        }));
        agenda = section("agenda", "Agenda", "↗", () -> {
            try { r.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("content://com.android.calendar/time/" + System.currentTimeMillis()))); }
            catch (Exception ignored) { }
        });
        weather = section("clima", "Clima", "↻", () -> Weather.refresh(r, true, this::refresh));
        todos = section("tarefas", "Tarefas", "+", () -> r.sheet.prompt("Nova tarefa", "O que precisa fazer", null, false, s -> {
            JSONArray a = arr("tarefas");
            try { a.put(new JSONObject().put("t", s).put("f", false)); } catch (Exception ignored) { }
            put("tarefas", a);
            refresh();
        }));
        music = section("musica", "Música", null, null);
        notes = section("notas", "Notas", "+", () -> r.sheet.prompt("Nova nota", "Escreva…", null, true, s -> {
            JSONArray a = arr("notas");
            JSONArray n = new JSONArray();
            n.put(s);
            for (int i = 0; i < a.length(); i++) n.put(a.optString(i));
            put("notas", n);
            refresh();
        }));
        calculator();
        currency();
        timer();
        searchBox();
        arrange();
        initMedia();
    }

    void setInsets(int top, int bottom, int ime) { sv.setPadding(0, top + Ui.dp(14), 0, bottom + Ui.dp(16) + ime); }

    // ---------- Montagem ----------

    /** Título da seção, um botão à direita, o "⋯" (fixar, mover, esconder) e o cartão (devolvido). */
    private LinearLayout section(String id, String title, String action, Runnable onAction) {
        LinearLayout wrap = new LinearLayout(r);
        wrap.setOrientation(LinearLayout.VERTICAL);
        LinearLayout hdr = new LinearLayout(r);
        hdr.setGravity(Gravity.CENTER_VERTICAL);
        hdr.setPadding(Ui.dp(4), Ui.dp(18), 0, Ui.dp(8));
        TextView t = Ui.text(r, title.toUpperCase(), 12, Ui.dim, 700);
        t.setLetterSpacing(0.12f);
        hdr.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        if (action != null) {
            TextView a = Ui.text(r, action, 18, Ui.fg, 600);
            a.setGravity(Gravity.CENTER);
            a.setOnClickListener(v -> onAction.run());
            hdr.addView(a, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(28)));
        }
        TextView more = Ui.text(r, "⋯", 18, Ui.dim, 700);
        more.setGravity(Gravity.CENTER);
        more.setOnClickListener(v -> sectionMenu(id));
        hdr.addView(more, new LinearLayout.LayoutParams(Ui.dp(36), Ui.dp(28)));
        wrap.addView(hdr);
        LinearLayout c = new LinearLayout(r);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(Ui.card(20));
        c.setPadding(Ui.dp(16), Ui.dp(12), Ui.dp(16), Ui.dp(12));
        wrap.addView(c);
        blocks.put(id, wrap);
        titles.put(id, title);
        col.addView(wrap);
        return c;
    }

    private java.util.List<String> order() {
        java.util.ArrayList<String> l = new java.util.ArrayList<>();
        for (String s : sp.getString("ordem", "").split(",")) if (blocks.containsKey(s) && !l.contains(s)) l.add(s);
        for (String id : IDS) if (!l.contains(id)) l.add(id);
        return l;
    }

    private java.util.Set<String> set(String k) { return new java.util.HashSet<>(sp.getStringSet(k, new java.util.HashSet<>())); }

    /** Coloca as seções na ordem escolhida, sem as escondidas. */
    private void arrange() {
        java.util.Set<String> hid = set("ocultos");
        for (View v : blocks.values()) col.removeView(v);
        View end = col.findViewWithTag("fim");
        if (end != null) col.removeView(end);
        for (String id : order()) if (!hid.contains(id)) col.addView(blocks.get(id));
        View e = new View(r);
        e.setTag("fim");
        col.addView(e, new LinearLayout.LayoutParams(1, Ui.dp(24)));
    }

    private void sectionMenu(String id) {
        java.util.Set<String> home = set("noInicio");
        boolean pinned = home.contains(id);
        java.util.ArrayList<String> items = new java.util.ArrayList<>();
        java.util.ArrayList<Runnable> acts = new java.util.ArrayList<>();
        if (PINNABLE.contains(id)) {
            items.add(pinned ? "Tirar da tela principal" : "Fixar na tela principal (acima dos drawers)");
            acts.add(() -> {
                java.util.Set<String> h = set("noInicio");
                if (pinned) h.remove(id); else h.add(id);
                sp.edit().putStringSet("noInicio", h).apply();
                r.tiles.tick();
            });
        }
        items.add("Mover para cima");
        acts.add(() -> shift(id, -1));
        items.add("Mover para baixo");
        acts.add(() -> shift(id, 1));
        items.add("✕ Esconder");
        acts.add(() -> {
            java.util.Set<String> h = set("ocultos");
            h.add(id);
            sp.edit().putStringSet("ocultos", h).apply();
            arrange();
        });
        r.sheet.menu(titles.get(id), items.toArray(new String[0]), acts.toArray(new Runnable[0]));
    }

    private void shift(String id, int dir) {
        java.util.List<String> o = order();
        int i = o.indexOf(id), j = i + dir;
        if (j < 0 || j >= o.size()) return;
        java.util.Collections.swap(o, i, j);
        sp.edit().putString("ordem", String.join(",", o)).apply();
        arrange();
    }

    /** Ajustes › Widgets do Root: volta a mostrar os escondidos. */
    void showHidden() {
        java.util.Set<String> hid = set("ocultos");
        if (hid.isEmpty()) { android.widget.Toast.makeText(r, "Nenhum widget escondido", android.widget.Toast.LENGTH_SHORT).show(); return; }
        java.util.ArrayList<String> ids = new java.util.ArrayList<>(hid);
        String[] items = new String[ids.size()];
        Runnable[] acts = new Runnable[ids.size()];
        for (int i = 0; i < ids.size(); i++) {
            String id = ids.get(i);
            items[i] = "Mostrar " + titles.get(id);
            acts[i] = () -> {
                java.util.Set<String> h = set("ocultos");
                h.remove(id);
                sp.edit().putStringSet("ocultos", h).apply();
                arrange();
            };
        }
        r.sheet.menu("Widgets escondidos", items, acts);
    }

    private TextView line(LinearLayout c, String s, float sp, int color, int weight) {
        TextView t = Ui.text(r, s, sp, color, weight);
        t.setPadding(0, Ui.dp(5), 0, Ui.dp(5));
        t.setLineSpacing(0, 1.15f);
        c.addView(t);
        return t;
    }

    private void divider(LinearLayout c) {
        View d = new View(r);
        d.setBackgroundColor(Ui.line);
        c.addView(d, new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.6f))));
    }

    private JSONArray arr(String k) {
        try { return new JSONArray(sp.getString(k, "[]")); } catch (Exception e) { return new JSONArray(); }
    }

    private void put(String k, JSONArray a) { sp.edit().putString(k, a.toString()).apply(); }

    private static JSONArray without(JSONArray a, int idx) {
        JSONArray n = new JSONArray();
        for (int i = 0; i < a.length(); i++) if (i != idx) n.put(a.opt(i));
        return n;
    }

    // ---------- Atualização ----------

    void refresh() {
        String d = new SimpleDateFormat("EEEE, d 'de' MMMM · HH:mm", BR).format(new Date());
        date.setText(d.substring(0, 1).toUpperCase() + d.substring(1));
        fillPins();
        fillAgenda();
        fillWeather();
        fillTodos();
        fillNotes();
        fillMusic(music, false);
    }

    private void fillPins() {
        pins.removeAllViews();
        JSONArray a = arr("fixados");
        if (a.length() == 0) {
            line(pins, "Fixe aqui o que precisa ver sempre (um endereço, um código, a lista do mercado).", 14, Ui.faint, 500);
            return;
        }
        for (int i = 0; i < a.length(); i++) {
            if (i > 0) divider(pins);
            int idx = i;
            String s = a.optString(i);
            TextView t = line(pins, s, 16, Ui.fg, 600);
            t.setOnLongClickListener(v -> {
                Ui.haptic(v);
                r.sheet.menu("Fixado", new String[]{"Editar", "✕ Desafixar"}, new Runnable[]{
                    () -> r.sheet.prompt("Editar", null, s, true, n -> {
                        try { JSONArray b = arr("fixados"); b.put(idx, n); put("fixados", b); } catch (Exception ignored) { }
                        refresh();
                    }),
                    () -> { put("fixados", without(arr("fixados"), idx)); refresh(); }});
                return true;
            });
        }
    }

    private void fillAgenda() {
        agenda.removeAllViews();
        if (r.checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) {
            TextView t = line(agenda, "Toque para ver seus compromissos", 14, Ui.fg, 600);
            t.setOnClickListener(v -> r.requestPermissions(new String[]{Manifest.permission.READ_CALENDAR}, Ratio.REQ_PERMS));
            return;
        }
        long now = System.currentTimeMillis();
        Uri.Builder b = CalendarContract.Instances.CONTENT_URI.buildUpon();
        ContentUris.appendId(b, now - 3600_000L);
        ContentUris.appendId(b, now + 2 * 86_400_000L);
        int n = 0;
        SimpleDateFormat hm = new SimpleDateFormat("HH:mm", BR);
        try (Cursor c = r.getContentResolver().query(b.build(), new String[]{CalendarContract.Instances.EVENT_ID,
                CalendarContract.Instances.BEGIN, CalendarContract.Instances.END, CalendarContract.Instances.TITLE,
                CalendarContract.Instances.ALL_DAY}, CalendarContract.Instances.VISIBLE + "=1", null,
            CalendarContract.Instances.BEGIN + " ASC")) {
            Calendar today = Calendar.getInstance();
            while (c != null && c.moveToNext() && n < 5) {
                long end = c.getLong(2);
                if (end < now && c.getInt(4) == 0) continue;
                Calendar bc = Calendar.getInstance();
                bc.setTimeInMillis(c.getLong(1));
                boolean isToday = bc.get(Calendar.DAY_OF_YEAR) == today.get(Calendar.DAY_OF_YEAR);
                String when = c.getInt(4) == 1 ? "dia inteiro" : hm.format(new Date(c.getLong(1)));
                if (n > 0) divider(agenda);
                long id = c.getLong(0);
                TextView t = line(agenda, (isToday ? "" : "amanhã · ") + when + "   " + c.getString(3), 15, Ui.fg, 600);
                t.setSingleLine();
                t.setEllipsize(TextUtils.TruncateAt.END);
                t.setOnClickListener(v -> {
                    try { r.startActivity(new Intent(Intent.ACTION_VIEW, ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id))); }
                    catch (Exception ignored) { }
                });
                n++;
            }
        } catch (Exception ignored) {
        }
        if (n == 0) line(agenda, "Nada marcado para hoje e amanhã", 14, Ui.faint, 500);
    }

    private void fillWeather() {
        weather.removeAllViews();
        Weather.refresh(r, false, this::fillWeather);
        if (!Weather.ok) {
            TextView t = line(weather, Weather.needPermission ? "Toque para permitir a localização aproximada" : "Buscando a previsão…", 14, Ui.fg, 600);
            if (Weather.needPermission)
                t.setOnClickListener(v -> r.requestPermissions(new String[]{Manifest.permission.ACCESS_COARSE_LOCATION}, Ratio.REQ_PERMS));
            return;
        }
        LinearLayout top = new LinearLayout(r);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.addView(Ui.text(r, Weather.temp + "°", 40, Ui.fg, 300));
        LinearLayout tx = new LinearLayout(r);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(14), 0, 0, 0);
        tx.addView(Ui.text(r, Weather.city + " · " + Weather.text(Weather.code), 15, Ui.fg, 600));
        tx.addView(Ui.text(r, "Máx " + Weather.hi + "°   Mín " + Weather.lo + "°", 13, Ui.dim, 500));
        top.addView(tx);
        weather.addView(top);
        LinearLayout hrs = new LinearLayout(r);
        hrs.setPadding(0, Ui.dp(10), 0, 0);
        for (Weather.Hour h : Weather.hours) {
            TextView t = Ui.text(r, h.time + "\n" + h.temp + "°", 12, Ui.dim, 600);
            t.setGravity(Gravity.CENTER);
            t.setLineSpacing(0, 1.3f);
            hrs.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        weather.addView(hrs);
    }

    private void fillTodos() {
        todos.removeAllViews();
        JSONArray a = arr("tarefas");
        if (a.length() == 0) { line(todos, "Nenhuma tarefa. Toque em + para anotar.", 14, Ui.faint, 500); return; }
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o == null) continue;
            if (i > 0) divider(todos);
            boolean done = o.optBoolean("f");
            int idx = i;
            LinearLayout row = new LinearLayout(r);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(0, Ui.dp(4), 0, Ui.dp(4));
            TextView box = Ui.text(r, done ? "✓" : "", 13, Ui.bg, 800);
            box.setGravity(Gravity.CENTER);
            box.setBackground(done ? Ui.rounded(Ui.fg, 6) : Ui.outline(6));
            row.addView(box, new LinearLayout.LayoutParams(Ui.dp(22), Ui.dp(22)));
            TextView t = Ui.text(r, o.optString("t"), 16, done ? Ui.faint : Ui.fg, 500);
            if (done) t.setPaintFlags(t.getPaintFlags() | android.graphics.Paint.STRIKE_THRU_TEXT_FLAG);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
            tl.leftMargin = Ui.dp(12);
            row.addView(t, tl);
            row.setOnClickListener(v -> {
                try { JSONArray b = arr("tarefas"); b.getJSONObject(idx).put("f", !done); put("tarefas", b); } catch (Exception ignored) { }
                refresh();
            });
            row.setOnLongClickListener(v -> {
                Ui.haptic(v);
                r.sheet.menu(o.optString("t"), new String[]{"✕ Apagar tarefa", "✕ Apagar todas as feitas"}, new Runnable[]{
                    () -> { put("tarefas", without(arr("tarefas"), idx)); refresh(); },
                    () -> {
                        JSONArray b = arr("tarefas"), n = new JSONArray();
                        for (int k = 0; k < b.length(); k++) if (!b.optJSONObject(k).optBoolean("f")) n.put(b.opt(k));
                        put("tarefas", n);
                        refresh();
                    }});
                return true;
            });
            todos.addView(row);
        }
    }

    private void fillNotes() {
        notes.removeAllViews();
        JSONArray a = arr("notas");
        if (a.length() == 0) { line(notes, "Nenhuma nota. Toque em + para escrever.", 14, Ui.faint, 500); return; }
        for (int i = 0; i < Math.min(5, a.length()); i++) {
            if (i > 0) divider(notes);
            String s = a.optString(i);
            int idx = i;
            TextView t = line(notes, s, 15, Ui.fg, 500);
            t.setMaxLines(3);
            t.setEllipsize(TextUtils.TruncateAt.END);
            t.setOnClickListener(v -> r.sheet.prompt("Nota", null, s, true, n -> {
                try { JSONArray b = arr("notas"); b.put(idx, n); put("notas", b); } catch (Exception ignored) { }
                refresh();
            }));
            t.setOnLongClickListener(v -> {
                Ui.haptic(v);
                boolean onLock = s.equals(sp.getString("bloqueio", null));
                r.sheet.menu("Nota", new String[]{"Fixar no topo", onLock ? "Tirar da tela de bloqueio" : "Mostrar na tela de bloqueio",
                        "✕ Apagar nota"}, new Runnable[]{
                    () -> { JSONArray p = arr("fixados"); p.put(s); put("fixados", p); refresh(); },
                    () -> lockNote(onLock ? null : s),
                    () -> { if (onLock) lockNote(null); put("notas", without(arr("notas"), idx)); refresh(); }});
                return true;
            });
        }
        if (a.length() > 5) line(notes, "+ " + (a.length() - 5) + " notas", 13, Ui.dim, 600);
    }

    // ---------- Nota na tela de bloqueio ----------

    /** Uma nota fica numa notificação fixa e visível na tela de bloqueio (só leitura, como na Ratio 4). */
    void lockNote(String text) {
        android.app.NotificationManager nm = r.getSystemService(android.app.NotificationManager.class);
        sp.edit().putString("bloqueio", text).apply();
        if (text == null) { nm.cancel(77); return; }
        if (r.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
            r.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, Ratio.REQ_PERMS);
        android.app.NotificationChannel ch = new android.app.NotificationChannel("bloqueio", "Nota na tela de bloqueio",
            android.app.NotificationManager.IMPORTANCE_LOW);
        ch.setLockscreenVisibility(android.app.Notification.VISIBILITY_PUBLIC);
        ch.setShowBadge(false);
        nm.createNotificationChannel(ch);
        String first = text.split("\n")[0];
        android.app.Notification n = new android.app.Notification.Builder(r, "bloqueio")
            .setSmallIcon(android.R.drawable.ic_menu_edit)
            .setContentTitle(first)
            .setContentText(text.contains("\n") ? text.substring(text.indexOf('\n') + 1) : null)
            .setStyle(new android.app.Notification.BigTextStyle().bigText(text))
            .setOngoing(true)
            .setVisibility(android.app.Notification.VISIBILITY_PUBLIC)
            .build();
        nm.notify(77, n);
        android.widget.Toast.makeText(r, "Nota na tela de bloqueio", android.widget.Toast.LENGTH_SHORT).show();
    }

    // ---------- Música ----------

    private android.media.session.MediaController media;
    private android.media.session.MediaController.Callback mediaCb;

    private void initMedia() {
        try {
            android.media.session.MediaSessionManager msm = r.getSystemService(android.media.session.MediaSessionManager.class);
            android.content.ComponentName cn = new android.content.ComponentName(r, TreeListener.class);
            msm.addOnActiveSessionsChangedListener(l -> { pickMedia(l); refreshMusic(); }, cn, r.ui);
            pickMedia(msm.getActiveSessions(cn));
        } catch (Exception ignored) {
        }
    }

    private void pickMedia(java.util.List<android.media.session.MediaController> list) {
        android.media.session.MediaController best = null;
        if (list != null) for (android.media.session.MediaController m : list) {
            android.media.session.PlaybackState s = m.getPlaybackState();
            boolean playing = s != null && s.getState() == android.media.session.PlaybackState.STATE_PLAYING;
            if (best == null || playing) best = m;
            if (playing) break;
        }
        if (media != null && mediaCb != null) try { media.unregisterCallback(mediaCb); } catch (Exception ignored) { }
        media = best;
        if (media != null) {
            mediaCb = new android.media.session.MediaController.Callback() {
                @Override public void onPlaybackStateChanged(android.media.session.PlaybackState s) { refreshMusic(); }
                @Override public void onMetadataChanged(android.media.MediaMetadata m) { refreshMusic(); }
            };
            media.registerCallback(mediaCb);
        }
    }

    private void refreshMusic() {
        fillMusic(music, false);
        r.tiles.tick();
    }

    private boolean playing() {
        android.media.session.PlaybackState s = media != null ? media.getPlaybackState() : null;
        return s != null && s.getState() == android.media.session.PlaybackState.STATE_PLAYING;
    }

    /** Título, artista e controles (compact = versão fixada na tela principal). */
    void fillMusic(LinearLayout c, boolean compact) {
        c.removeAllViews();
        android.media.MediaMetadata md = media != null ? media.getMetadata() : null;
        if (md == null) {
            line(c, TreeStore.connected ? "Nada tocando" : "Permita o acesso às notificações para ver a música", 14, Ui.faint, 500);
            return;
        }
        String t = md.getString(android.media.MediaMetadata.METADATA_KEY_TITLE);
        String a = md.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST);
        LinearLayout row = new LinearLayout(r);
        row.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout tx = new LinearLayout(r);
        tx.setOrientation(LinearLayout.VERTICAL);
        TextView tt = Ui.text(r, t == null ? "" : t, 16, Ui.fg, 700);
        tt.setSingleLine();
        tt.setEllipsize(TextUtils.TruncateAt.END);
        tx.addView(tt);
        TextView at = Ui.text(r, a == null ? "" : a, 13, Ui.dim, 500);
        at.setSingleLine();
        at.setEllipsize(TextUtils.TruncateAt.END);
        at.setPadding(0, Ui.dp(3), 0, 0);
        tx.addView(at);
        row.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        android.media.session.MediaController.TransportControls tc = media.getTransportControls();
        String[] g = compact ? new String[]{playing() ? "⏸" : "▶"} : new String[]{"⏮", playing() ? "⏸" : "▶", "⏭"};
        for (String s : g) {
            TextView b = Ui.text(r, s, 20, Ui.fg, 400);
            b.setGravity(Gravity.CENTER);
            b.setOnClickListener(v -> {
                if (s.equals("⏮")) tc.skipToPrevious();
                else if (s.equals("⏭")) tc.skipToNext();
                else if (playing()) tc.pause();
                else tc.play();
            });
            row.addView(b, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40)));
        }
        c.addView(row);
    }

    // ---------- Fixados na tela principal ----------

    void fillPinned(LinearLayout box) {
        box.removeAllViews();
        java.util.Set<String> home = set("noInicio");
        for (String id : order()) {
            if (!home.contains(id)) continue;
            LinearLayout c = new LinearLayout(r);
            c.setOrientation(LinearLayout.VERTICAL);
            c.setBackground(Ui.card(18));
            c.setPadding(Ui.dp(14), Ui.dp(8), Ui.dp(14), Ui.dp(8));
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-1, -2);
            l.topMargin = Ui.dp(8);
            box.addView(c, l);
            c.setOnClickListener(v -> r.panels.snapTo(0, true));
            switch (id) {
                case "fixados": {
                    JSONArray a = arr("fixados");
                    if (a.length() == 0) line(c, "Nada fixado", 14, Ui.faint, 500);
                    for (int i = 0; i < a.length(); i++) line(c, a.optString(i), 15, Ui.fg, 700);
                    break;
                }
                case "clima":
                    if (Weather.ok) line(c, Weather.temp + "°  " + Weather.city + " · " + Weather.text(Weather.code)
                        + "   ↑" + Weather.hi + "° ↓" + Weather.lo + "°", 15, Ui.fg, 600);
                    else line(c, "Clima", 14, Ui.faint, 500);
                    break;
                case "musica":
                    fillMusic(c, true);
                    break;
                case "notas": {
                    JSONArray a = arr("notas");
                    TextView t = line(c, a.length() == 0 ? "Sem notas" : a.optString(0), 15, a.length() == 0 ? Ui.faint : Ui.fg, 500);
                    t.setMaxLines(3);
                    t.setEllipsize(TextUtils.TruncateAt.END);
                    break;
                }
                case "tarefas": {
                    JSONArray a = arr("tarefas");
                    int n = 0;
                    for (int i = 0; i < a.length() && n < 3; i++) {
                        JSONObject o = a.optJSONObject(i);
                        if (o != null && !o.optBoolean("f")) { line(c, "○  " + o.optString("t"), 15, Ui.fg, 500); n++; }
                    }
                    if (n == 0) line(c, "Nenhuma tarefa pendente", 14, Ui.faint, 500);
                    break;
                }
                case "agenda":
                    // mostra os próximos compromissos (reaproveita o cartão do Root)
                    for (int i = 0; i < Math.min(2, agenda.getChildCount()); i++) {
                        View v = agenda.getChildAt(i);
                        if (v instanceof TextView) line(c, ((TextView) v).getText().toString(), 14, Ui.fg, 600);
                    }
                    break;
            }
        }
    }

    // ---------- Ferramentas ----------

    private EditText input(String hint, int type) {
        EditText e = new EditText(r);
        e.setHint(hint);
        e.setHintTextColor(Ui.faint);
        e.setTextColor(Ui.fg);
        e.setTextSize(18);
        e.setSingleLine();
        e.setInputType(type);
        e.setImeOptions(EditorInfo.IME_ACTION_DONE);
        e.setBackground(null);
        e.setPadding(0, Ui.dp(6), 0, Ui.dp(6));
        return e;
    }

    private void calculator() {
        LinearLayout c = section("calculadora", "Calculadora", null, null);
        EditText e = input("12,5 × 3", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        c.addView(e);
        TextView out = Ui.text(r, "", 26, Ui.fg, 300);
        c.addView(out);
        e.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c2) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c2) { }
            @Override public void afterTextChanged(Editable s) {
                Double v = Calc.eval(s.toString());
                out.setText(v == null ? "" : "= " + Calc.format(v));
            }
        });
    }

    private void currency() {
        LinearLayout c = section("moedas", "Moedas", null, null);
        EditText e = input("Valor em reais (ou 10 USD, 5 EUR)", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        c.addView(e);
        TextView out = Ui.text(r, "", 15, Ui.fg, 600);
        out.setLineSpacing(0, 1.3f);
        c.addView(out);
        Runnable calc = () -> {
            String s = e.getText().toString().trim().toUpperCase().replace(',', '.');
            if (s.isEmpty()) { out.setText(""); return; }
            String from = "BRL";
            for (String code : new String[]{"USD", "EUR", "GBP", "BRL", "ARS", "JPY"})
                if (s.contains(code)) { from = code; s = s.replace(code, "").trim(); }
            double v;
            try { v = Double.parseDouble(s); } catch (Exception ex) { out.setText(""); return; }
            if (rates == null) { out.setText("Buscando cotações…"); return; }
            double inUsd = v / rates.optDouble(from, 1);
            StringBuilder sb = new StringBuilder();
            for (String to : new String[]{"BRL", "USD", "EUR", "GBP"}) {
                if (to.equals(from)) continue;
                sb.append(String.format(BR, "%s  %,.2f\n", to, inUsd * rates.optDouble(to, 1)));
            }
            out.setText(sb.toString().trim());
        };
        e.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c2) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c2) { }
            @Override public void afterTextChanged(Editable s) {
                calc.run();
                if (rates == null || System.currentTimeMillis() - ratesAt > 6 * 3600_000L) loadRates(calc);
            }
        });
    }

    /** Cotações do dia (open.er-api.com, sem conta). */
    private void loadRates(Runnable done) {
        r.bg.execute(() -> {
            try {
                HttpURLConnection con = (HttpURLConnection) new URL("https://open.er-api.com/v6/latest/USD").openConnection();
                con.setConnectTimeout(8000);
                con.setReadTimeout(8000);
                try (InputStream in = con.getInputStream()) {
                    rates = new JSONObject(new String(in.readAllBytes(), StandardCharsets.UTF_8)).getJSONObject("rates");
                    ratesAt = System.currentTimeMillis();
                }
            } catch (Exception ignored) {
            }
            r.ui.post(done);
        });
    }

    private void timer() {
        LinearLayout c = section("timer", "Timer", null, null);
        LinearLayout row = new LinearLayout(r);
        int[] mins = {1, 5, 10, 25, 45};
        for (int i = 0; i < mins.length; i++) {
            int m = mins[i];
            TextView t = Ui.text(r, m + " min", 14, Ui.fg, 700);
            t.setGravity(Gravity.CENTER);
            t.setBackground(Ui.outline(16));
            t.setOnClickListener(v -> {
                Intent it = new Intent(AlarmClock.ACTION_SET_TIMER).putExtra(AlarmClock.EXTRA_LENGTH, m * 60)
                    .putExtra(AlarmClock.EXTRA_MESSAGE, "Orbe Ratio").putExtra(AlarmClock.EXTRA_SKIP_UI, true);
                try { r.startActivity(it); android.widget.Toast.makeText(r, "Timer de " + m + " min", android.widget.Toast.LENGTH_SHORT).show(); }
                catch (Exception ex) { android.widget.Toast.makeText(r, "Nenhum app de relógio", android.widget.Toast.LENGTH_SHORT).show(); }
            });
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(0, Ui.dp(38), 1);
            if (i > 0) l.leftMargin = Ui.dp(6);
            row.addView(t, l);
        }
        row.setPadding(0, Ui.dp(4), 0, Ui.dp(4));
        c.addView(row);
    }

    private void searchBox() {
        LinearLayout c = section("busca", "Busca", null, null);
        EditText e = input("Pesquisar na web", InputType.TYPE_CLASS_TEXT);
        e.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        e.setOnEditorActionListener((v, a, ev) -> {
            String q = e.getText().toString().trim();
            if (q.isEmpty()) return true;
            Intent i = new Intent(Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, q);
            try { r.startActivity(i); } catch (Exception ex) {
                r.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(q))));
            }
            e.setText("");
            return true;
        });
        c.addView(e);
    }
}
