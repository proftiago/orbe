package dev.orbe.home;

import android.Manifest;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothClass;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothManager;
import android.content.ComponentName;
import android.content.ContentUris;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.drawable.GradientDrawable;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.net.Uri;
import android.os.BatteryManager;
import android.provider.CalendarContract;
import android.provider.MediaStore;
import android.text.TextUtils;
import android.util.Size;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.WeakHashMap;

/** Widgets próprios do Orbe: Clima, Agenda, Baterias, Tocando Agora, Fotos e Pilha Inteligente. */
final class OrbeWidgets {
    static final String[] KINDS = {"dia", "inteligente", "conversas", "clima", "agenda", "musica", "bateria", "fotos"};
    static final Locale BR = Tr.loc();
    static boolean clear;           // ícones Transparentes: os widgets também ficam de vidro (iOS 26)

    static String title(String k) {
        switch (k) {
            case "dia": return Tr.t("Meu Dia");
            case "conversas": return Tr.t("Conversas");
            case "clima": return Tr.t("Clima");
            case "agenda": return Tr.t("Agenda");
            case "bateria": return Tr.t("Baterias");
            case "musica": return Tr.t("Tocando Agora");
            case "fotos": return Tr.t("Fotos");
            default: return Tr.t("Pilha Inteligente");
        }
    }

    static String about(String k) {
        switch (k) {
            case "conversas": return Tr.t("As mensagens de todos os apps juntas (WhatsApp, Telegram…), com resposta direta.");
            case "clima": return Tr.t("Temperatura agora, próximas horas e os próximos dias.");
            case "agenda": return Tr.t("Seus próximos compromissos e aulas do dia.");
            case "bateria": return Tr.t("Celular, fones e relógio conectados.");
            case "musica": return Tr.t("A música tocando agora, com os controles.");
            case "fotos": return Tr.t("Uma lembrança deste dia em anos anteriores.");
            case "dia": return Tr.t("Data, clima e as aulas de hoje e amanhã juntos. No tamanho Página ocupa a tela toda (iOS 27).");
            default: return Tr.t("Mostra sozinha o widget certo: agenda de manhã, música quando toca, clima e fotos.");
        }
    }

    static String glyph(String k) {
        switch (k) {
            case "dia": return "🗓️";
            case "conversas": return "💬";
            case "clima": return "⛅";
            case "agenda": return "📅";
            case "bateria": return "🔋";
            case "musica": return "🎵";
            case "fotos": return "🖼️";
            default: return "✨";
        }
    }

    /** Tamanhos que cada widget aceita: índices de Sheets.WIDGET_DIMS (0 pequeno, 1 médio, 2 grande). */
    static int[] sizes(String k) {
        if (k.equals("dia")) return new int[]{2, 3};
        if (k.equals("agenda") || k.equals("clima")) return new int[]{0, 1, 2, 3};
        return k.equals("bateria") || k.equals("musica") ? new int[]{0, 1} : new int[]{0, 1, 2};
    }

    /** Permissões que o widget usa (pedidas ao colocar). */
    static String[] perms(String k) {
        switch (k) {
            case "clima": return new String[]{Manifest.permission.ACCESS_COARSE_LOCATION};
            case "agenda": return new String[]{Manifest.permission.READ_CALENDAR};
            case "dia": return new String[]{Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.READ_CALENDAR};
            case "bateria": return new String[]{Manifest.permission.BLUETOOTH_CONNECT};
            case "fotos": return new String[]{Manifest.permission.READ_MEDIA_IMAGES};
            case "inteligente": return new String[]{Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.READ_CALENDAR,
                Manifest.permission.READ_MEDIA_IMAGES};
            default: return new String[0];
        }
    }

    // ---------- Atualização ----------

    interface Live { void refresh(); }

    private static final Set<Live> live = Collections.newSetFromMap(new WeakHashMap<>());

    static void refreshAll() { for (Live l : new ArrayList<>(live)) l.refresh(); }

    static View create(Home h, Item it) {
        boolean small = it.w <= 2, large = it.h >= 4;
        switch (it.name == null ? "" : it.name) {
            case "dia": return new DayCard(h, it.h >= Model.ROWS);
            case "clima": return new WeatherCard(h, small, large);
            case "agenda": return new AgendaCard(h, small, large);
            case "bateria": return new BatteryCard(h, small);
            case "musica": return new MusicCard(h, small);
            case "fotos": return new PhotoCard(h, small);
            case "conversas": return new ChatCard(h, small, large);
            default: return new SmartCard(h, it, small, large);
        }
    }

    /** Base: cartão que se registra para ser atualizado enquanto estiver na tela. */
    abstract static class Card extends FrameLayout implements Live {
        final Home h;
        final boolean small, large;

        Card(Home h, boolean small, boolean large) {
            super(h);
            this.h = h;
            this.small = small;
            this.large = large;
        }

        @Override protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            live.add(this);
            refresh();
        }

        @Override protected void onDetachedFromWindow() {
            super.onDetachedFromWindow();
            live.remove(this);
        }

        TextView t(String s, float sp, int color, int weight) {
            TextView v = Ui.text(h, s, sp, color, weight);
            v.setSingleLine();
            v.setEllipsize(TextUtils.TruncateAt.END);
            return v;
        }

        LinearLayout col() {
            LinearLayout l = new LinearLayout(h);
            l.setOrientation(LinearLayout.VERTICAL);
            return l;
        }

        LinearLayout row() {
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            return l;
        }

        /** Fundo do cartão: vidro no modo Transparente, senão o fundo próprio do widget. */
        void bg(android.graphics.drawable.Drawable normal) {
            setBackground(clear ? new Glass(Ui.glassy(Ui.light ? 0x59FFFFFF : 0x33000000), Ui.dp(22)) : normal);
        }

        static GradientDrawable grad(int top, int bottom) {
            return new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{top, bottom});
        }
    }

    // ---------- Clima ----------

    static final class WeatherCard extends Card {
        WeatherCard(Home h, boolean small, boolean large) {
            super(h, small, large);
            setOnClickListener(v -> {
                if (Weather.needPermission) h.requestPermissions(perms("clima"), Home.REQ_WIDGET_PERMS);
                else Weather.refresh(h, true, OrbeWidgets::refreshAll);
            });
        }

        @Override public void refresh() {
            Weather.refresh(h, false, OrbeWidgets::refreshAll);
            removeAllViews();
            boolean d = Weather.day;
            int c = Weather.code;
            boolean rain = c >= 51;
            bg(d ? (rain ? grad(0xFF5B7290, 0xFF34465E) : c >= 2 ? grad(0xFF5E8AC0, 0xFF3D6699) : grad(0xFF3D8FE0, 0xFF2563C4))
                : grad(0xFF16213E, 0xFF0B1022));
            LinearLayout root = col();
            int p = Ui.dp(14);
            root.setPadding(p, p, p, p);
            addView(root, new LayoutParams(-1, -1));
            if (!Weather.ok) {
                root.addView(t(Weather.needPermission ? Tr.t("Clima") : Tr.t("Carregando…"), 15, Ui.WHITE, 700));
                TextView m = Ui.text(h, Weather.needPermission ? Tr.t("Toque para permitir a localização aproximada.") : Tr.t("Buscando a previsão…"),
                    13, 0xCCFFFFFF, 400);
                m.setPadding(0, Ui.dp(8), 0, 0);
                root.addView(m);
                return;
            }
            LinearLayout top = row();
            top.setGravity(Gravity.TOP);
            LinearLayout left = col();
            left.addView(t(Weather.city.isEmpty() ? Tr.t("Agora") : Weather.city + " ➤", 14, Ui.WHITE, 700));
            left.addView(t(Weather.temp + "°", small ? 42 : 46, Ui.WHITE, 300));
            top.addView(left, new LinearLayout.LayoutParams(0, -2, 1));
            if (!small) {
                LinearLayout right = col();
                right.setGravity(Gravity.END);
                right.addView(t(Weather.icon(c, d), 20, Ui.WHITE, 400));
                right.addView(t(Weather.text(c), 13, Ui.WHITE, 600));
                right.addView(t(Tr.t("Máx ") + Weather.hi + Tr.t("°  Mín ") + Weather.lo + "°", 13, 0xE6FFFFFF, 500));
                top.addView(right);
            }
            root.addView(top);
            if (small) {
                View sp = new View(h);
                root.addView(sp, new LinearLayout.LayoutParams(1, 0, 1));
                root.addView(t(Weather.icon(c, d), 18, Ui.WHITE, 400));
                root.addView(t(Weather.text(c), 13, Ui.WHITE, 600));
                root.addView(t(Tr.t("Máx ") + Weather.hi + Tr.t("°  Mín ") + Weather.lo + "°", 12, 0xE6FFFFFF, 500));
                return;
            }
            View sp = new View(h);
            root.addView(sp, new LinearLayout.LayoutParams(1, 0, 1));
            LinearLayout hrs = row();
            for (Weather.Hour x : Weather.hours) {
                LinearLayout cl = col();
                cl.setGravity(Gravity.CENTER_HORIZONTAL);
                cl.addView(t(x.time, 12, 0xE6FFFFFF, 600));
                TextView ic = t(Weather.icon(x.code, x.day), 17, Ui.WHITE, 400);
                ic.setPadding(0, Ui.dp(4), 0, Ui.dp(4));
                cl.addView(ic);
                cl.addView(t(x.temp + "°", 14, Ui.WHITE, 600));
                hrs.addView(cl, new LinearLayout.LayoutParams(0, -2, 1));
            }
            root.addView(hrs);
            if (large) {
                View div = new View(h);
                div.setBackgroundColor(0x40FFFFFF);
                LinearLayout.LayoutParams dl = new LinearLayout.LayoutParams(-1, 1);
                dl.topMargin = dl.bottomMargin = Ui.dp(10);
                root.addView(div, dl);
                for (Weather.Day x : Weather.days) {
                    LinearLayout r = row();
                    r.addView(t(x.name, 14, Ui.WHITE, 600), new LinearLayout.LayoutParams(0, -2, 1));
                    r.addView(t(Weather.icon(x.code, true), 16, Ui.WHITE, 400), new LinearLayout.LayoutParams(0, -2, 1));
                    TextView tt = t(x.lo + "°   " + x.hi + "°", 14, Ui.WHITE, 600);
                    tt.setGravity(Gravity.END);
                    r.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
                    root.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(26)));
                }
            }
        }
    }

    // ---------- Agenda ----------

    static final class Event { long id, begin, end; String title; int color; boolean allDay; }

    static List<Event> events(Home h, int max) {
        ArrayList<Event> out = new ArrayList<>();
        if (h.checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) return null;
        long now = System.currentTimeMillis();
        Uri.Builder b = CalendarContract.Instances.CONTENT_URI.buildUpon();
        ContentUris.appendId(b, now - 3600_000L);
        ContentUris.appendId(b, now + 2 * 86_400_000L);
        try (Cursor c = h.getContentResolver().query(b.build(), new String[]{CalendarContract.Instances.EVENT_ID,
                CalendarContract.Instances.BEGIN, CalendarContract.Instances.END, CalendarContract.Instances.TITLE,
                CalendarContract.Instances.DISPLAY_COLOR, CalendarContract.Instances.ALL_DAY},
            CalendarContract.Instances.VISIBLE + "=1", null, CalendarContract.Instances.BEGIN + " ASC")) {
            while (c != null && c.moveToNext() && out.size() < max) {
                Event e = new Event();
                e.id = c.getLong(0);
                e.begin = c.getLong(1);
                e.end = c.getLong(2);
                e.title = c.getString(3);
                e.color = c.getInt(4);
                e.allDay = c.getInt(5) == 1;
                if (e.end < now && !e.allDay) continue;
                if (e.allDay) {   // dia inteiro vem em UTC: corrige para o dia local
                    Calendar u = Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC"));
                    u.setTimeInMillis(e.begin);
                    Calendar l = Calendar.getInstance();
                    l.set(u.get(Calendar.YEAR), u.get(Calendar.MONTH), u.get(Calendar.DAY_OF_MONTH), 0, 0, 0);
                    e.begin = l.getTimeInMillis();
                    if (e.begin + 86_400_000L < now) continue;
                }
                out.add(e);
            }
        } catch (Exception ignored) {
        }
        return out;
    }

    static boolean sameDay(long a, long b) {
        Calendar x = Calendar.getInstance(), y = Calendar.getInstance();
        x.setTimeInMillis(a);
        y.setTimeInMillis(b);
        return x.get(Calendar.YEAR) == y.get(Calendar.YEAR) && x.get(Calendar.DAY_OF_YEAR) == y.get(Calendar.DAY_OF_YEAR);
    }

    static final class AgendaCard extends Card {
        AgendaCard(Home h, boolean small, boolean large) {
            super(h, small, large);
            setOnClickListener(v -> {
                if (events(h, 1) == null) { h.requestPermissions(perms("agenda"), Home.REQ_WIDGET_PERMS); return; }
                Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse("content://com.android.calendar/time/" + System.currentTimeMillis()));
                try { h.startActivity(i); } catch (Exception ignored) { }
            });
        }

        @Override public void refresh() {
            removeAllViews();
            bg(new android.graphics.drawable.ColorDrawable(Color.WHITE));
            int ink = clear ? Ui.WHITE : 0xFF1C1C1E, ink2 = clear ? 0xB3FFFFFF : 0xFF8E8E93;
            Date now = new Date();
            String wd = new SimpleDateFormat("EEEE", BR).format(now).toUpperCase(BR);
            LinearLayout root = small ? col() : row();
            root.setGravity(Gravity.TOP);
            int p = Ui.dp(14);
            root.setPadding(p, p, p, p);
            addView(root, new LayoutParams(-1, -1));
            LinearLayout date = col();
            date.addView(t(wd.length() > 9 ? wd.substring(0, 3) : wd, 12, 0xFFFF3B30, 700));
            date.addView(t(new SimpleDateFormat("d", BR).format(now), small ? 32 : 40, ink, 400));
            root.addView(date, small ? new LinearLayout.LayoutParams(-1, -2) : new LinearLayout.LayoutParams(Ui.dp(98), -2));
            LinearLayout list = col();
            root.addView(list, small ? new LinearLayout.LayoutParams(-1, -2) : new LinearLayout.LayoutParams(0, -2, 1));
            List<Event> ev = events(h, large ? 8 : small ? 2 : 3);
            if (ev == null) {
                list.addView(t(Tr.t("Toque para ver sua agenda"), 13, ink2, 500));
                return;
            }
            if (ev.isEmpty()) {
                TextView n = Ui.text(h, Tr.t("Nada marcado para hoje e amanhã"), 13, ink2, 500);
                n.setPadding(0, Ui.dp(small ? 4 : 18), 0, 0);
                list.addView(n);
                return;
            }
            SimpleDateFormat hm = new SimpleDateFormat("HH:mm", BR);
            boolean tomorrowShown = false;
            for (Event e : ev) {
                if (!sameDay(e.begin, now.getTime()) && !tomorrowShown) {
                    tomorrowShown = true;
                    TextView tm = t(Tr.t("AMANHÃ"), 11, ink2, 700);
                    tm.setPadding(0, Ui.dp(6), 0, Ui.dp(2));
                    list.addView(tm);
                }
                LinearLayout r = row();
                r.setGravity(Gravity.TOP);
                View bar = new View(h);
                bar.setBackground(Ui.rounded(e.color != 0 ? e.color : 0xFF0A84FF, 2));
                LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(Ui.dp(4), Ui.dp(32));
                bl.rightMargin = Ui.dp(8);
                r.addView(bar, bl);
                LinearLayout tx = col();
                tx.addView(t(e.title == null ? Tr.t("(sem título)") : e.title, 13, ink, 700));
                String when = e.allDay ? Tr.t("Dia inteiro") : hm.format(new Date(e.begin)) + " – " + hm.format(new Date(e.end));
                tx.addView(t(when, 12, ink2, 500));
                r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                long id = e.id;
                r.setOnClickListener(v -> {
                    Intent i = new Intent(Intent.ACTION_VIEW, ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id));
                    try { h.startActivity(i); } catch (Exception ignored) { }
                });
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.topMargin = Ui.dp(6);
                list.addView(r, rl);
            }
        }
    }

    // ---------- Meu Dia (pensado para o tamanho Página, como os widgets XL do iOS 27) ----------

    static final class DayCard extends Card {
        final boolean xl;

        DayCard(Home h, boolean xl) {
            super(h, false, true);
            this.xl = xl;
        }

        @Override public void refresh() {
            Weather.refresh(h, false, OrbeWidgets::refreshAll);
            removeAllViews();
            boolean d = Weather.day;
            int c = Weather.code;
            bg(Weather.ok && d ? grad(c >= 51 ? 0xFF4A5D78 : 0xFF3A6EA8, 0xFF1C2638) : grad(0xFF1A2036, 0xFF0B0E19));
            LinearLayout root = col();
            int p = Ui.dp(xl ? 20 : 16);
            root.setPadding(p, p, p, p);
            addView(root, new LayoutParams(-1, -1));
            Date now = new Date();

            // Cabeçalho: dia da semana e data à esquerda, clima à direita
            LinearLayout top = row();
            top.setGravity(Gravity.TOP);
            LinearLayout date = col();
            date.addView(t(new SimpleDateFormat("EEEE", BR).format(now).toUpperCase(BR), 12, 0xFFFF6961, 700));
            date.addView(t(new SimpleDateFormat(Tr.date("d 'de' MMMM"), BR).format(now), xl ? 30 : 24, Ui.WHITE, 600));
            top.addView(date, new LinearLayout.LayoutParams(0, -2, 1));
            LinearLayout wx = col();
            wx.setGravity(Gravity.END);
            if (Weather.ok) {
                wx.addView(t(Weather.icon(c, d) + " " + Weather.temp + "°", xl ? 28 : 22, Ui.WHITE, 400));
                wx.addView(t(Tr.t("Máx ") + Weather.hi + Tr.t("°  Mín ") + Weather.lo + "°", 12, 0xCCFFFFFF, 500));
            } else wx.addView(t(Weather.needPermission ? Tr.t("Toque para o clima") : "…", 12, 0xCCFFFFFF, 500));
            wx.setOnClickListener(v -> {
                if (Weather.needPermission) h.requestPermissions(perms("dia"), Home.REQ_WIDGET_PERMS);
                else Weather.refresh(h, true, OrbeWidgets::refreshAll);
            });
            top.addView(wx);
            root.addView(top);

            // Próximas horas (só no tamanho Página)
            if (xl && Weather.ok && !Weather.hours.isEmpty()) {
                LinearLayout hrs = row();
                hrs.setBackground(Ui.rounded(0x1FFFFFFF, 16));
                hrs.setPadding(Ui.dp(6), Ui.dp(10), Ui.dp(6), Ui.dp(10));
                for (Weather.Hour x : Weather.hours) {
                    LinearLayout cl = col();
                    cl.setGravity(Gravity.CENTER_HORIZONTAL);
                    cl.addView(t(x.time, 12, 0xCCFFFFFF, 600));
                    TextView ic = t(Weather.icon(x.code, x.day), 17, Ui.WHITE, 400);
                    ic.setPadding(0, Ui.dp(3), 0, Ui.dp(3));
                    cl.addView(ic);
                    cl.addView(t(x.temp + "°", 14, Ui.WHITE, 600));
                    hrs.addView(cl, new LinearLayout.LayoutParams(0, -2, 1));
                }
                LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-1, -2);
                hl.topMargin = Ui.dp(16);
                root.addView(hrs, hl);
            }

            // Linha do tempo: hoje e amanhã
            LinearLayout list = col();
            LinearLayout.LayoutParams ll = new LinearLayout.LayoutParams(-1, 0, 1);
            ll.topMargin = Ui.dp(xl ? 18 : 12);
            root.addView(list, ll);
            List<Event> ev = events(h, xl ? 9 : 4);
            if (ev == null) {
                TextView m = t(Tr.t("Toque para ver sua agenda"), 14, 0xCCFFFFFF, 500);
                m.setOnClickListener(v -> h.requestPermissions(perms("dia"), Home.REQ_WIDGET_PERMS));
                list.addView(m);
                return;
            }
            long nowMs = now.getTime();
            SimpleDateFormat hm = new SimpleDateFormat("HH:mm", BR);
            boolean today = false, tomorrow = false, nextMarked = false;
            for (Event e : ev) {
                boolean isToday = sameDay(e.begin, nowMs) || (e.begin < nowMs && e.end > nowMs);
                if (!isToday && !sameDay(e.begin, nowMs + 86_400_000L)) continue;   // depois de amanhã fica de fora
                if (isToday && !today) { today = true; list.addView(section(Tr.t("HOJE"))); }
                if (!isToday && !tomorrow) {
                    if (!today) { today = true; list.addView(section(Tr.t("HOJE"))); list.addView(t(Tr.t("Nada mais hoje"), 14, 0xB3FFFFFF, 500)); }
                    tomorrow = true;
                    list.addView(section(Tr.t("AMANHÃ")));
                }
                boolean live = !e.allDay && e.begin <= nowMs && e.end > nowMs;
                boolean next = !live && !nextMarked && isToday && !e.allDay && e.begin > nowMs;
                if (next) nextMarked = true;
                LinearLayout r = row();
                r.setPadding(Ui.dp(10), Ui.dp(8), Ui.dp(10), Ui.dp(8));
                if (live) r.setBackground(Ui.rounded(0x26FFFFFF, 14));
                TextView tm = t(e.allDay ? Tr.t("Dia") : hm.format(new Date(e.begin)), 13, 0xCCFFFFFF, 600);
                r.addView(tm, new LinearLayout.LayoutParams(Ui.dp(48), -2));
                View bar = new View(h);
                bar.setBackground(Ui.rounded(e.color != 0 ? e.color | 0xFF000000 : 0xFF0A84FF, 2));
                LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(Ui.dp(4), Ui.dp(34));
                bl.rightMargin = Ui.dp(10);
                r.addView(bar, bl);
                LinearLayout tx = col();
                tx.addView(t(e.title == null ? Tr.t("(sem título)") : e.title, 15, Ui.WHITE, 600));
                String sub = e.allDay ? Tr.t("Dia inteiro") : hm.format(new Date(e.begin)) + " – " + hm.format(new Date(e.end));
                if (live) sub = Tr.t("Agora · até ") + hm.format(new Date(e.end));
                else if (next) {
                    long mins = (e.begin - nowMs) / 60000;
                    if (mins < 60) sub = Tr.t("Em ") + Math.max(1, mins) + " min";
                    else if (mins < 180) sub = Tr.t("Em ") + mins / 60 + " h" + (mins % 60 >= 5 ? " " + mins % 60 + " min" : "");
                }
                tx.addView(t(sub, 12, live || next ? 0xFFFFD60A : 0xB3FFFFFF, live || next ? 700 : 500));
                if (live) {
                    // Barra de progresso da aula em andamento
                    FrameLayout pb = new FrameLayout(h);
                    pb.setBackground(Ui.rounded(0x33FFFFFF, 2));
                    View done = new View(h);
                    done.setBackground(Ui.rounded(0xFFFFD60A, 2));
                    float f = (nowMs - e.begin) / (float) Math.max(1, e.end - e.begin);
                    pb.addOnLayoutChangeListener((v, l, tp, rt, b, ol, ot, or, ob) -> {
                        int w = Math.round((rt - l) * f);
                        if (done.getLayoutParams().width != w) { done.getLayoutParams().width = w; done.post(done::requestLayout); }
                    });
                    pb.addView(done, new FrameLayout.LayoutParams(0, -1));
                    LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(-1, Ui.dp(4));
                    pl.topMargin = Ui.dp(6);
                    tx.addView(pb, pl);
                }
                r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                long id = e.id;
                r.setOnClickListener(v -> {
                    Intent i = new Intent(Intent.ACTION_VIEW, ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id));
                    try { h.startActivity(i); } catch (Exception ignored) { }
                });
                list.addView(r, new LinearLayout.LayoutParams(-1, -2));
            }
            if (!today && !tomorrow) {
                list.addView(section(Tr.t("HOJE")));
                list.addView(t(Tr.t("Nada marcado para hoje e amanhã"), 14, 0xB3FFFFFF, 500));
            }
            if (xl) week(root);
        }

        /** Próximos dias, embaixo (tamanho Página): dia, ícone e uma barrinha da mínima à máxima. */
        private void week(LinearLayout root) {
            if (!Weather.ok || Weather.days.isEmpty()) return;
            int lo = Integer.MAX_VALUE, hi = Integer.MIN_VALUE;
            for (Weather.Day x : Weather.days) { lo = Math.min(lo, x.lo); hi = Math.max(hi, x.hi); }
            float span = Math.max(1, hi - lo);
            LinearLayout box = col();
            box.setBackground(Ui.rounded(0x1FFFFFFF, 16));
            box.setPadding(Ui.dp(14), Ui.dp(6), Ui.dp(14), Ui.dp(6));
            for (Weather.Day x : Weather.days) {
                LinearLayout r = row();
                r.addView(t(x.name, 14, Ui.WHITE, 600), new LinearLayout.LayoutParams(Ui.dp(64), -2));
                r.addView(t(Weather.icon(x.code, true), 16, Ui.WHITE, 400), new LinearLayout.LayoutParams(Ui.dp(32), -2));
                TextView l = t(x.lo + "°", 14, 0xB3FFFFFF, 600);
                l.setGravity(Gravity.END);
                r.addView(l, new LinearLayout.LayoutParams(Ui.dp(36), -2));
                // Barrinha: a faixa do dia dentro da faixa da semana
                FrameLayout track = new FrameLayout(h);
                track.setBackground(Ui.rounded(0x26FFFFFF, 3));
                View band = new View(h);
                band.setBackground(grad(0xFFFFD60A, 0xFFFF9F0A));
                ((GradientDrawable) band.getBackground()).setOrientation(GradientDrawable.Orientation.LEFT_RIGHT);
                ((GradientDrawable) band.getBackground()).setCornerRadius(Ui.dp(3));
                float a = (x.lo - lo) / span, b = (x.hi - lo) / span;
                track.addOnLayoutChangeListener((v, l2, t2, r2, b2, o1, o2, o3, o4) -> {
                    int w = r2 - l2;
                    FrameLayout.LayoutParams bp = (FrameLayout.LayoutParams) band.getLayoutParams();
                    int nl = Math.round(w * a), nw = Math.max(Ui.dp(6), Math.round(w * (b - a)));
                    if (bp.leftMargin != nl || bp.width != nw) { bp.leftMargin = nl; bp.width = nw; band.post(band::requestLayout); }
                });
                track.addView(band, new FrameLayout.LayoutParams(0, -1));
                LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, Ui.dp(5), 1);
                tl.leftMargin = tl.rightMargin = Ui.dp(10);
                r.addView(track, tl);
                TextView hh = t(x.hi + "°", 14, Ui.WHITE, 600);
                r.addView(hh, new LinearLayout.LayoutParams(Ui.dp(36), -2));
                box.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(32)));
            }
            LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, -2);
            bl.topMargin = Ui.dp(12);
            root.addView(box, bl);
        }

        private TextView section(String s) {
            TextView v = t(s, 11, 0x99FFFFFF, 700);
            v.setLetterSpacing(0.08f);
            v.setPadding(Ui.dp(10), Ui.dp(10), 0, Ui.dp(4));
            return v;
        }
    }

    // ---------- Baterias ----------

    static final class Batt { String name, glyph; int pct; boolean charging; }

    static List<Batt> batteries(Home h) {
        ArrayList<Batt> out = new ArrayList<>();
        Intent bi = h.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        Batt me = new Batt();
        me.name = Tr.t("Este celular");
        me.glyph = "📱";
        if (bi != null) {
            int lv = bi.getIntExtra(BatteryManager.EXTRA_LEVEL, 0), sc = bi.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
            me.pct = Math.round(lv * 100f / Math.max(1, sc));
            int st = bi.getIntExtra(BatteryManager.EXTRA_STATUS, 0);
            me.charging = st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL;
        }
        out.add(me);
        if (h.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) return out;
        try {
            BluetoothAdapter ad = h.getSystemService(BluetoothManager.class).getAdapter();
            if (ad == null || !ad.isEnabled()) return out;
            for (BluetoothDevice d : ad.getBondedDevices()) {
                boolean conn = (boolean) d.getClass().getMethod("isConnected").invoke(d);
                if (!conn) continue;
                int lv = (int) d.getClass().getMethod("getBatteryLevel").invoke(d);
                Batt b = new Batt();
                b.name = d.getAlias() != null ? d.getAlias() : d.getName();
                BluetoothClass bc = d.getBluetoothClass();
                int major = bc != null ? bc.getMajorDeviceClass() : 0;
                b.glyph = major == BluetoothClass.Device.Major.AUDIO_VIDEO ? "🎧" : major == BluetoothClass.Device.Major.WEARABLE ? "⌚"
                    : major == BluetoothClass.Device.Major.COMPUTER ? "💻" : "🔵";
                b.pct = lv;
                out.add(b);
            }
        } catch (Throwable ignored) {
        }
        return out;
    }

    /** Anel de bateria (verde; amarelo abaixo de 20%). */
    static final class Ring extends View {
        int pct;
        boolean charging;
        String glyph;
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG), tp = new Paint(Paint.ANTI_ALIAS_FLAG);

        Ring(Home h) {
            super(h);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeCap(Paint.Cap.ROUND);
            tp.setTextAlign(Paint.Align.CENTER);
        }

        @Override protected void onDraw(Canvas c) {
            float s = Math.min(getWidth(), getHeight()), sw = s * 0.09f;
            RectF r = new RectF(sw, sw, s - sw, s - sw);
            r.offset((getWidth() - s) / 2f, (getHeight() - s) / 2f);
            p.setStrokeWidth(sw);
            p.setColor(0x33FFFFFF);
            c.drawArc(r, 0, 360, false, p);
            if (pct >= 0) {
                p.setColor(pct <= 20 && !charging ? 0xFFFFD60A : 0xFF30D158);
                c.drawArc(r, -90, 360f * pct / 100f, false, p);
            }
            tp.setTextSize(s * 0.36f);
            Paint.FontMetrics fm = tp.getFontMetrics();
            c.drawText(glyph == null ? "" : glyph, r.centerX(), r.centerY() - (fm.ascent + fm.descent) / 2, tp);
        }
    }

    static final class BatteryCard extends Card {
        BatteryCard(Home h, boolean small) {
            super(h, small, false);
            setOnClickListener(v -> {
                if (h.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED)
                    h.requestPermissions(perms("bateria"), Home.REQ_WIDGET_PERMS);
            });
        }

        @Override public void refresh() {
            removeAllViews();
            bg(new android.graphics.drawable.ColorDrawable(0xFF1C1C1E));
            List<Batt> l = batteries(h);
            int p = Ui.dp(14);
            if (small) {
                // 2×2 anéis com a porcentagem embaixo
                FrameLayout g = new FrameLayout(h);
                g.setPadding(p, p, p, p);
                addView(g, new LayoutParams(-1, -1));
                LinearLayout grid = col();
                g.addView(grid, new LayoutParams(-1, -1));
                LinearLayout r = null;
                for (int i = 0; i < 4; i++) {
                    if (i % 2 == 0) { r = row(); grid.addView(r, new LinearLayout.LayoutParams(-1, 0, 1)); }
                    LinearLayout cell = col();
                    cell.setGravity(Gravity.CENTER);
                    Ring ring = new Ring(h);
                    if (i < l.size()) {
                        ring.pct = l.get(i).pct;
                        ring.charging = l.get(i).charging;
                        ring.glyph = l.get(i).glyph;
                    } else ring.pct = -1;
                    cell.addView(ring, new LinearLayout.LayoutParams(-1, 0, 1));
                    TextView pc = t(i < l.size() ? (l.get(i).pct >= 0 ? l.get(i).pct + "%" : "—") : "", 12, Ui.WHITE, 600);
                    pc.setGravity(Gravity.CENTER);
                    cell.addView(pc, new LinearLayout.LayoutParams(-1, -2));
                    r.addView(cell, new LinearLayout.LayoutParams(0, -1, 1));
                }
                return;
            }
            LinearLayout list = col();
            list.setPadding(p, Ui.dp(10), p, Ui.dp(10));
            addView(list, new LayoutParams(-1, -1));
            for (int i = 0; i < Math.min(4, l.size()); i++) {
                Batt b = l.get(i);
                LinearLayout r = row();
                Ring ring = new Ring(h);
                ring.pct = b.pct;
                ring.charging = b.charging;
                ring.glyph = b.glyph;
                r.addView(ring, new LinearLayout.LayoutParams(Ui.dp(34), Ui.dp(34)));
                TextView n = t(b.name + (b.charging ? "  ⚡" : ""), 14, Ui.WHITE, 600);
                LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(0, -2, 1);
                nl.leftMargin = Ui.dp(12);
                r.addView(n, nl);
                r.addView(t(b.pct >= 0 ? b.pct + "%" : "—", 15, Ui.WHITE, 700));
                list.addView(r, new LinearLayout.LayoutParams(-1, 0, 1));
            }
            if (l.size() == 1) {
                TextView m = t(h.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
                    ? Tr.t("Toque para ver fones e relógio") : Tr.t("Nenhum fone ou relógio conectado"), 13, 0x99FFFFFF, 500);
                list.addView(m, new LinearLayout.LayoutParams(-1, 0, 1));
            }
        }
    }

    // ---------- Tocando agora ----------

    static MediaController media;
    private static MediaController.Callback mediaCb;

    /** Liga o acompanhamento de música (usa o acesso às notificações das bolinhas). */
    static void initMedia(Home h) {
        try {
            MediaSessionManager msm = h.getSystemService(MediaSessionManager.class);
            ComponentName cn = new ComponentName(h, Badges.class);
            MediaSessionManager.OnActiveSessionsChangedListener l = list -> { pick(list); refreshAll(); };
            msm.addOnActiveSessionsChangedListener(l, cn, h.ui);
            pick(msm.getActiveSessions(cn));
        } catch (Exception ignored) {
        }
    }

    private static void pick(List<MediaController> list) {
        MediaController best = null;
        if (list != null) for (MediaController m : list) {
            PlaybackState s = m.getPlaybackState();
            if (best == null || (s != null && s.getState() == PlaybackState.STATE_PLAYING)) best = m;
            if (s != null && s.getState() == PlaybackState.STATE_PLAYING) break;
        }
        if (media != null && mediaCb != null) try { media.unregisterCallback(mediaCb); } catch (Exception ignored) { }
        media = best;
        if (media != null) {
            mediaCb = new MediaController.Callback() {
                @Override public void onPlaybackStateChanged(PlaybackState s) { refreshAll(); }
                @Override public void onMetadataChanged(MediaMetadata m) { refreshAll(); }
            };
            media.registerCallback(mediaCb);
        }
    }

    static boolean playing() {
        PlaybackState s = media != null ? media.getPlaybackState() : null;
        return s != null && s.getState() == PlaybackState.STATE_PLAYING;
    }

    static final class MusicCard extends Card {
        MusicCard(Home h, boolean small) { super(h, small, false); }

        @Override public void refresh() {
            removeAllViews();
            MediaMetadata md = media != null ? media.getMetadata() : null;
            Bitmap art = null;
            if (md != null) {
                art = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
                if (art == null) art = md.getBitmap(MediaMetadata.METADATA_KEY_ART);
                if (art == null) art = md.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
            }
            bg(new android.graphics.drawable.ColorDrawable(0xFF2C2C2E));
            if (art != null) {
                ImageView bgv = new ImageView(h);
                bgv.setScaleType(ImageView.ScaleType.CENTER_CROP);
                bgv.setImageBitmap(art);
                bgv.setRenderEffect(RenderEffect.createBlurEffect(Ui.dp(30), Ui.dp(30), Shader.TileMode.CLAMP));
                addView(bgv, new LayoutParams(-1, -1));
                View dim = new View(h);
                dim.setBackgroundColor(0x73000000);
                addView(dim, new LayoutParams(-1, -1));
            }
            LinearLayout root = col();
            int p = Ui.dp(14);
            root.setPadding(p, p, p, p);
            addView(root, new LayoutParams(-1, -1));
            if (md == null) {
                root.addView(t("🎵", 28, Ui.WHITE, 400));
                View sp = new View(h);
                root.addView(sp, new LinearLayout.LayoutParams(1, 0, 1));
                root.addView(t(Tr.t("Nada tocando"), 15, Ui.WHITE, 700));
                root.addView(t(Tr.t("Abra um app de música"), 12, 0x99FFFFFF, 500));
                return;
            }
            String title = md.getString(MediaMetadata.METADATA_KEY_TITLE);
            String artist = md.getString(MediaMetadata.METADATA_KEY_ARTIST);
            if (artist == null) artist = md.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST);
            LinearLayout top = row();
            ImageView cover = new ImageView(h);
            cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
            if (art != null) cover.setImageBitmap(art);
            else cover.setBackground(Ui.rounded(0x40FFFFFF, 10));
            Ui.roundClip(cover, 10);
            int cs = small ? Ui.dp(56) : Ui.dp(64);
            top.addView(cover, new LinearLayout.LayoutParams(cs, cs));
            if (!small) {
                LinearLayout tx = col();
                tx.setPadding(Ui.dp(12), 0, 0, 0);
                tx.addView(t(title == null ? "" : title, 15, Ui.WHITE, 700));
                tx.addView(t(artist == null ? "" : artist, 13, 0xCCFFFFFF, 500));
                top.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            }
            root.addView(top);
            View sp = new View(h);
            root.addView(sp, new LinearLayout.LayoutParams(1, 0, 1));
            if (small) {
                root.addView(t(title == null ? "" : title, 14, Ui.WHITE, 700));
                root.addView(t(artist == null ? "" : artist, 12, 0xCCFFFFFF, 500));
            }
            LinearLayout ctl = row();
            ctl.setGravity(Gravity.CENTER);
            MediaController.TransportControls tc = media.getTransportControls();
            String[] g = small ? new String[]{"⏯"} : new String[]{"⏮", playing() ? "⏸" : "▶", "⏭"};
            for (String s : g) {
                TextView b = Ui.text(h, s, small ? 20 : 24, Ui.WHITE, 400);
                b.setGravity(Gravity.CENTER);
                b.setOnClickListener(v -> {
                    if (s.equals("⏮")) tc.skipToPrevious();
                    else if (s.equals("⏭")) tc.skipToNext();
                    else if (playing()) tc.pause();
                    else tc.play();
                });
                ctl.addView(b, new LinearLayout.LayoutParams(0, Ui.dp(40), 1));
            }
            root.addView(ctl, new LinearLayout.LayoutParams(-1, -2));
            String pkg = media.getPackageName();
            setOnClickListener(v -> {
                Intent i = h.getPackageManager().getLaunchIntentForPackage(pkg);
                if (i != null) h.startActivity(i);
            });
        }
    }

    // ---------- Fotos (lembranças) ----------

    static final class PhotoCard extends Card {
        static boolean hasPhoto;          // a Pilha Inteligente pula as Fotos quando não há nenhuma
        private long shownDay = -1;
        private Uri uri;
        private String label = "";
        private Bitmap bmp;

        PhotoCard(Home h, boolean small) {
            super(h, small, false);
            setOnClickListener(v -> {
                if (h.checkSelfPermission(Manifest.permission.READ_MEDIA_IMAGES) != PackageManager.PERMISSION_GRANTED) {
                    h.requestPermissions(perms("fotos"), Home.REQ_WIDGET_PERMS);
                    return;
                }
                if (uri == null) return;
                Intent i = new Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                try { h.startActivity(i); } catch (Exception ignored) { }
            });
        }

        @Override public void refresh() {
            long hour = System.currentTimeMillis() / 3600_000L;   // troca a foto a cada hora
            if (hour != shownDay && h.checkSelfPermission(Manifest.permission.READ_MEDIA_IMAGES) == PackageManager.PERMISSION_GRANTED) {
                shownDay = hour;
                h.bg.execute(this::load);
            }
            draw();
        }

        private void load() {
            Uri found = null;
            String lab = "";
            Calendar now = Calendar.getInstance();
            // Mesmo dia em anos anteriores (até 12 anos)
            for (int y = 1; y <= 12 && found == null; y++) {
                Calendar a = (Calendar) now.clone();
                a.add(Calendar.YEAR, -y);
                a.set(Calendar.HOUR_OF_DAY, 0);
                a.set(Calendar.MINUTE, 0);
                long from = a.getTimeInMillis();
                found = pickOne(from, from + 86_400_000L);
                if (found != null) lab = y == 1 ? Tr.t("Há 1 ano") : Tr.t("Há ") + y + Tr.t(" anos");
            }
            if (found == null) {
                found = pickOne(System.currentTimeMillis() - 30 * 86_400_000L, System.currentTimeMillis());
                lab = Tr.t("Recentes");
            }
            Bitmap b = null;
            if (found != null) try { b = h.getContentResolver().loadThumbnail(found, new Size(720, 720), null); } catch (Exception ignored) { }
            Uri fu = found;
            String fl = lab;
            Bitmap fb = b;
            h.ui.post(() -> { uri = fu; label = fl; bmp = fb; hasPhoto = fb != null; draw(); });
        }

        private Uri pickOne(long from, long to) {
            try (Cursor c = h.getContentResolver().query(MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                new String[]{MediaStore.Images.Media._ID},
                MediaStore.Images.Media.DATE_TAKEN + ">=? AND " + MediaStore.Images.Media.DATE_TAKEN + "<? AND "
                    + MediaStore.Images.Media.RELATIVE_PATH + " LIKE ?",
                new String[]{String.valueOf(from), String.valueOf(to), "%DCIM%"}, null)) {
                if (c == null || c.getCount() == 0) return null;
                c.moveToPosition((int) (Math.random() * c.getCount()));
                return ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, c.getLong(0));
            } catch (Exception e) {
                return null;
            }
        }

        private void draw() {
            removeAllViews();
            setBackground(grad(0xFF3A3A3C, 0xFF1C1C1E));
            if (bmp != null) {
                ImageView iv = new ImageView(h);
                iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
                iv.setImageBitmap(bmp);
                addView(iv, new LayoutParams(-1, -1));
                View g = new View(h);
                g.setBackground(grad(0x00000000, 0x99000000));
                addView(g, new LayoutParams(-1, -1));
            }
            LinearLayout root = col();
            root.setGravity(Gravity.BOTTOM);
            int p = Ui.dp(14);
            root.setPadding(p, p, p, p);
            addView(root, new LayoutParams(-1, -1));
            if (h.checkSelfPermission(Manifest.permission.READ_MEDIA_IMAGES) != PackageManager.PERMISSION_GRANTED) {
                root.addView(t(Tr.t("🖼️  Fotos"), 15, Ui.WHITE, 700));
                root.addView(t(Tr.t("Toque para permitir"), 12, 0xCCFFFFFF, 500));
                return;
            }
            if (bmp == null) {
                root.addView(t(Tr.t("🖼️  Fotos"), 15, Ui.WHITE, 700));
                TextView m = Ui.text(h, Tr.t("As fotos tiradas com a câmera deste celular aparecem aqui."), 12, 0xCCFFFFFF, 500);
                m.setPadding(0, Ui.dp(4), 0, 0);
                root.addView(m);
                return;
            }
            root.addView(t(label, 15, Ui.WHITE, 700));
            root.addView(t(new SimpleDateFormat(Tr.date("d 'de' MMMM"), BR).format(new Date()), 12, 0xE6FFFFFF, 500));
        }
    }

    // ---------- Conversas (Tree) ----------

    static final class ChatCard extends Card {
        ChatCard(Home h, boolean small, boolean large) {
            super(h, small, large);
            setOnClickListener(v -> h.sheets.conversations());
        }

        @Override public void refresh() {
            removeAllViews();
            bg(Ui.rounded(Ui.light ? 0xFFFFFFFF : 0xFF1C1C1E, 22));
            int ink = clear || !Ui.light ? Ui.WHITE : 0xFF1C1C1E, ink2 = clear || !Ui.light ? 0x99FFFFFF : 0xFF8E8E93;
            LinearLayout root = col();
            int p = Ui.dp(14);
            root.setPadding(p, Ui.dp(12), p, Ui.dp(10));
            addView(root, new LayoutParams(-1, -1));
            List<TreeStore.Conv> l = TreeStore.list(null, false);
            int unread = 0;
            for (TreeStore.Conv c : l) unread += c.unread;
            LinearLayout head = row();
            head.addView(t(Tr.t("💬  Conversas"), 14, ink, 700), new LinearLayout.LayoutParams(0, -2, 1));
            if (unread > 0) {
                TextView u = t(String.valueOf(Math.min(99, unread)), 12, Ui.WHITE, 800);
                u.setGravity(Gravity.CENTER);
                u.setMinWidth(Ui.dp(22));
                u.setPadding(Ui.dp(6), 0, Ui.dp(6), 0);
                u.setBackground(Ui.rounded(0xFFFF3B30, 11));
                head.addView(u, new LinearLayout.LayoutParams(-2, Ui.dp(22)));
            }
            root.addView(head);
            if (!Badges.connected && l.isEmpty()) {
                TextView m = Ui.text(h, Tr.t("Permita o acesso às notificações (Ajustes › Notificações)."), 13, ink2, 500);
                m.setPadding(0, Ui.dp(8), 0, 0);
                root.addView(m);
                return;
            }
            if (l.isEmpty()) {
                TextView m = Ui.text(h, Tr.t("As mensagens novas aparecem aqui."), 13, ink2, 500);
                m.setPadding(0, Ui.dp(8), 0, 0);
                root.addView(m);
                return;
            }
            int max = large ? 7 : small ? 2 : 3;
            for (int i = 0; i < Math.min(max, l.size()); i++) {
                TreeStore.Conv c = l.get(i);
                LinearLayout r = row();
                r.setPadding(0, Ui.dp(small ? 6 : 8), 0, 0);
                AppInfo a = h.model.byPackage(c.pkg);
                if (!small && a != null) {
                    ImageView ic = new ImageView(h);
                    ic.setImageBitmap(a.icon);
                    LinearLayout.LayoutParams il = new LinearLayout.LayoutParams(Ui.dp(30), Ui.dp(30));
                    il.rightMargin = Ui.dp(10);
                    r.addView(ic, il);
                }
                LinearLayout tx = col();
                LinearLayout top = row();
                top.addView(t(c.title, small ? 13 : 14, ink, c.unread > 0 ? 800 : 600), new LinearLayout.LayoutParams(0, -2, 1));
                if (c.unread > 0) {
                    View d = new View(h);
                    d.setBackground(Ui.rounded(Ui.BLUE, 4));
                    top.addView(d, new LinearLayout.LayoutParams(Ui.dp(8), Ui.dp(8)));
                }
                tx.addView(top);
                TreeStore.Msg m = c.msgs.isEmpty() ? null : c.msgs.get(c.msgs.size() - 1);
                tx.addView(t(m == null ? "" : (m.mine ? Tr.t("Você: ") : c.group && m.sender != null ? m.sender + ": " : "") + m.text, 12, ink2, 500));
                r.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                r.setOnClickListener(v -> h.sheets.conversation(c));
                root.addView(r);
            }
        }
    }

    // ---------- Pilha Inteligente ----------

    /** Escolhe sozinha o que mostrar; deslizar para cima/baixo troca (e segura a escolha por 10 min). */
    static final class SmartCard extends Card {
        private static final String[] ORDER = {"clima", "agenda", "musica", "bateria", "fotos", "conversas"};
        private final Item item;
        private final View[] views = new View[ORDER.length];
        private final FrameLayout box;
        private final LinearLayout dots;
        private int cur = -1;
        private long pinnedUntil;
        private float downX, downY;
        private boolean vertical;
        private final int slop;

        SmartCard(Home h, Item it, boolean small, boolean large) {
            super(h, small, large);
            item = it;
            slop = ViewConfiguration.get(h).getScaledTouchSlop();
            box = new FrameLayout(h);
            addView(box, new LayoutParams(-1, -1));
            for (int i = 0; i < ORDER.length; i++) {
                Item fake = Item.orbe(ORDER[i], it.w, it.h);
                views[i] = create(h, fake);
                views[i].setVisibility(INVISIBLE);
                box.addView(views[i], new LayoutParams(-1, -1));
            }
            dots = col();
            dots.setGravity(Gravity.CENTER);
            for (int i = 0; i < ORDER.length; i++) {
                View d = new View(h);
                d.setBackground(Ui.rounded(Ui.WHITE, 3));
                LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(Ui.dp(5), Ui.dp(5));
                l.topMargin = l.bottomMargin = Ui.dp(2);
                dots.addView(d, l);
            }
            addView(dots, new LayoutParams(Ui.dp(14), -1, Gravity.END));
        }

        private int auto() {
            if (playing()) return 2;
            int unread = 0;
            for (TreeStore.Conv c : TreeStore.list(null, true)) unread += c.unread;
            if (unread > 0) return 5;
            List<Event> ev = events(h, 1);
            long now = System.currentTimeMillis();
            int hr = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
            if (ev != null && !ev.isEmpty() && ev.get(0).begin - now < 90 * 60_000L && !ev.get(0).allDay) return 1;
            if (hr >= 6 && hr < 10 && ev != null && !ev.isEmpty()) return 1;
            if (hr >= 19 && hr < 23 && PhotoCard.hasPhoto) return 4;
            Intent bi = h.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
            if (bi != null && bi.getIntExtra(BatteryManager.EXTRA_LEVEL, 100) <= 20) return 3;
            return 0;
        }

        @Override public void refresh() {
            int want = System.currentTimeMillis() < pinnedUntil && cur >= 0 ? cur : auto();
            show(want, 0);
        }

        private void show(int i, int dir) {
            if (i == cur && dir == 0) return;
            int old = cur;
            cur = i;
            for (int k = 0; k < views.length; k++) {
                View v = views[k];
                v.animate().cancel();
                if (k == i) {
                    v.setVisibility(VISIBLE);
                    v.setTranslationY(dir * getHeight() * 0.5f);
                    v.setAlpha(dir == 0 ? 1f : 0f);
                    v.animate().translationY(0).alpha(1f).setDuration(dir == 0 ? 0 : 300).start();
                } else if (k == old && dir != 0) {
                    v.animate().translationY(-dir * getHeight() * 0.5f).alpha(0f).setDuration(240)
                        .withEndAction(() -> v.setVisibility(INVISIBLE)).start();
                } else v.setVisibility(INVISIBLE);
            }
            for (int k = 0; k < dots.getChildCount(); k++) dots.getChildAt(k).setAlpha(k == i ? 1f : 0.35f);
        }

        @Override public boolean onInterceptTouchEvent(MotionEvent e) {
            if (h.editing) return false;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = e.getX();
                    downY = e.getY();
                    vertical = false;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    break;
                case MotionEvent.ACTION_MOVE:
                    float dx = e.getX() - downX, dy = e.getY() - downY;
                    if (Math.abs(dy) > slop && Math.abs(dy) > Math.abs(dx)) { vertical = true; return true; }
                    if (Math.abs(dx) > slop) getParent().requestDisallowInterceptTouchEvent(false);
                    break;
            }
            return false;
        }

        @Override public boolean onTouchEvent(MotionEvent e) {
            if (e.getActionMasked() == MotionEvent.ACTION_UP && vertical) {
                float dy = e.getY() - downY;
                int n = views.length;
                if (dy < -Ui.dp(28)) { pinnedUntil = System.currentTimeMillis() + 10 * 60_000L; show((cur + 1) % n, 1); }
                else if (dy > Ui.dp(28)) { pinnedUntil = System.currentTimeMillis() + 10 * 60_000L; show((cur - 1 + n) % n, -1); }
                vertical = false;
            }
            return true;
        }
    }
}
