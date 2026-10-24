package dev.orbe.home;

import android.Manifest;
import android.app.NotificationManager;
import android.content.ContentUris;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.provider.CalendarContract;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

/** Rotinas (como o Foco do iPhone): na hora certa, a tela de início mostra só algumas páginas,
 *  o Não perturbe liga e os apps escolhidos ficam em silêncio até a rotina acabar. */
final class Rotinas {
    static final int MANUAL = 0, HORARIO = 1, AGENDA = 2;

    static final class Rotina {
        String id, name, emoji;
        int when = MANUAL;
        int days = 0b0011111;            // bit 0 = segunda … bit 6 = domingo
        int start = 8 * 60, end = 12 * 60; // minutos do dia (o fim pode ser no dia seguinte)
        String words = "";               // agenda: palavras do título, separadas por vírgula
        final LinkedHashSet<String> pages = new LinkedHashSet<>();   // ids das páginas (vazio = todas)
        boolean dnd;
        final LinkedHashSet<String> silenced = new LinkedHashSet<>(); // pacotes
        final ArrayList<String> dock = new ArrayList<>();            // apps do dock durante a rotina (vazio = o de sempre)

        JSONObject json() throws Exception {
            return new JSONObject().put("id", id).put("nome", name).put("emoji", emoji).put("quando", when)
                .put("dias", days).put("inicio", start).put("fim", end).put("palavras", words)
                .put("paginas", new JSONArray(pages)).put("dnd", dnd).put("silencio", new JSONArray(silenced))
                .put("dock", new JSONArray(dock));
        }

        static Rotina from(JSONObject o) {
            Rotina r = new Rotina();
            r.id = o.optString("id");
            r.name = o.optString("nome");
            r.emoji = o.optString("emoji", "🌙");
            r.when = o.optInt("quando");
            r.days = o.optInt("dias", 0b0011111);
            r.start = o.optInt("inicio", 480);
            r.end = o.optInt("fim", 720);
            r.words = o.optString("palavras");
            r.dnd = o.optBoolean("dnd");
            JSONArray p = o.optJSONArray("paginas");
            if (p != null) for (int i = 0; i < p.length(); i++) r.pages.add(p.optString(i));
            JSONArray d = o.optJSONArray("dock");
            if (d != null) for (int i = 0; i < d.length(); i++) r.dock.add(d.optString(i));
            JSONArray s = o.optJSONArray("silencio");
            if (s != null) for (int i = 0; i < s.length(); i++) r.silenced.add(s.optString(i));
            return r;
        }
    }

    static final ArrayList<Rotina> all = new ArrayList<>();
    /** A rotina ligada agora (ou null) e até quando ela vai (0 = até desligar). */
    static Rotina active;
    static long activeUntil;
    /** Ligada à mão: id e até quando (0 = até desligar). Desligada à mão: a automática não volta até acabar. */
    private static String manualId;
    private static long manualUntil;
    private static String skipId;
    private static long skipUntil;
    static Runnable listener;                      // o Home se registra aqui
    private static SharedPreferences sp;
    private static Context app;
    private static boolean dndByUs;
    /** false até aplicar uma vez com o acesso às notificações (ao abrir, ou quando o Android religa o acesso). */
    static boolean applied;
    private static final Handler main = new Handler(Looper.getMainLooper());
    private static final Runnable loop = new Runnable() {
        @Override public void run() {
            check();
            main.removeCallbacks(this);
            main.postDelayed(this, 30_000L);
        }
    };

    static void init(Context c) {
        if (sp != null) return;
        app = c.getApplicationContext();
        sp = app.getSharedPreferences("rotinas", Context.MODE_PRIVATE);
        all.clear();
        try {
            JSONArray a = new JSONArray(sp.getString("lista", "[]"));
            for (int i = 0; i < a.length(); i++) all.add(Rotina.from(a.getJSONObject(i)));
        } catch (Exception ignored) {
        }
        manualId = sp.getString("manual", null);
        manualUntil = sp.getLong("manualAte", 0);
        skipId = sp.getString("pular", null);
        skipUntil = sp.getLong("pularAte", 0);
        dndByUs = sp.getBoolean("dndNosso", false);
        main.post(loop);
    }

    /** Lê as rotinas de novo (depois de restaurar uma cópia). */
    static void reload(Context c) {
        main.removeCallbacks(loop);
        sp = null;
        active = null;
        applied = false;
        init(c);
    }

    static void save() {
        try {
            JSONArray a = new JSONArray();
            for (Rotina r : all) a.put(r.json());
            sp.edit().putString("lista", a.toString()).putString("manual", manualId).putLong("manualAte", manualUntil)
                .putString("pular", skipId).putLong("pularAte", skipUntil).putBoolean("dndNosso", dndByUs).apply();
        } catch (Exception ignored) {
        }
    }

    static Rotina byId(String id) {
        for (Rotina r : all) if (r.id.equals(id)) return r;
        return null;
    }

    static Rotina create(String name, String emoji) {
        Rotina r = new Rotina();
        r.id = Long.toString(System.currentTimeMillis(), 36);
        r.name = name;
        r.emoji = emoji;
        all.add(r);
        save();
        return r;
    }

    /** Papel de parede próprio da rotina (só na tela de início). */
    static java.io.File wallFile(Context c, Rotina r) { return new java.io.File(c.getFilesDir(), "rotina_" + r.id + ".jpg"); }

    /** O papel de parede que vale agora (da rotina ligada), ou null para o do sistema. */
    static String wallNow(Context c) {
        Rotina r = active;
        if (r == null) return null;
        java.io.File f = wallFile(c, r);
        return f.exists() ? f.getPath() : null;
    }

    static void delete(Rotina r) {
        if (app != null) wallFile(app, r).delete();
        all.remove(r);
        if (r.id.equals(manualId)) manualId = null;
        save();
        check();
    }

    /** Ligar à mão (até desligar, ou até o fim automático se a rotina tiver horário). */
    static void turnOn(Rotina r, long until) {
        manualId = r.id;
        manualUntil = until;
        skipId = null;
        save();
        check();
    }

    /** Desligar: se ela estava ligada sozinha (horário/agenda), não volta antes de acabar o período. */
    static void turnOff() {
        Rotina r = active;
        if (r == null) return;
        if (r.id.equals(manualId)) manualId = null;
        else { skipId = r.id; skipUntil = activeUntil > 0 ? activeUntil : System.currentTimeMillis() + 3600_000L; }
        save();
        check();
    }

    // ---------- Quando liga ----------

    /** Vê qual rotina deve estar ligada agora e aplica (páginas, Não perturbe, silêncio). */
    static void check() {
        if (sp == null) return;
        long now = System.currentTimeMillis();
        Rotina pick = null;
        long until = 0;
        if (manualId != null && manualUntil > 0 && manualUntil <= now) manualId = null;
        if (manualId != null) { pick = byId(manualId); until = manualUntil; }
        if (pick == null) {
            List<OrbeWidgets.Event> ev = null;
            for (Rotina r : all) {
                if (r.id.equals(skipId) && skipUntil > now) continue;
                long u = 0;
                if (r.when == HORARIO) u = scheduleEnd(r, now);
                else if (r.when == AGENDA) {
                    if (ev == null) ev = nowEvents(now);
                    u = eventEnd(r, ev);
                }
                if (u > 0) { pick = r; until = u; break; }
            }
        }
        if (pick != active || !applied) {
            Rotina old = active;
            active = pick;
            activeUntil = until;
            if (Badges.instance != null) applied = true;
            changed(old, pick);
        } else activeUntil = until;
    }

    /** Fim do período de agora (ou 0 se fora do horário). */
    static long scheduleEnd(Rotina r, long now) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(now);
        int min = c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE);
        int dow = (c.get(Calendar.DAY_OF_WEEK) + 5) % 7;       // segunda = 0
        int yest = (dow + 6) % 7;
        boolean overnight = r.end <= r.start;
        Calendar e = (Calendar) c.clone();
        e.set(Calendar.SECOND, 0);
        e.set(Calendar.MILLISECOND, 0);
        if (!overnight) {
            if ((r.days >> dow & 1) == 1 && min >= r.start && min < r.end) {
                e.set(Calendar.HOUR_OF_DAY, r.end / 60);
                e.set(Calendar.MINUTE, r.end % 60);
                return e.getTimeInMillis();
            }
            return 0;
        }
        // Atravessa a meia-noite (ex.: 22h–7h): conta pelo dia em que começou
        if ((r.days >> dow & 1) == 1 && min >= r.start) {
            e.add(Calendar.DAY_OF_YEAR, 1);
            e.set(Calendar.HOUR_OF_DAY, r.end / 60);
            e.set(Calendar.MINUTE, r.end % 60);
            return e.getTimeInMillis();
        }
        if ((r.days >> yest & 1) == 1 && min < r.end) {
            e.set(Calendar.HOUR_OF_DAY, r.end / 60);
            e.set(Calendar.MINUTE, r.end % 60);
            return e.getTimeInMillis();
        }
        return 0;
    }

    private static long eventEnd(Rotina r, List<OrbeWidgets.Event> ev) {
        if (ev == null || r.words.trim().isEmpty()) return 0;
        for (OrbeWidgets.Event e : ev) {
            String t = Ui.norm(e.title == null ? "" : e.title);
            for (String w : r.words.split(",")) {
                String n = Ui.norm(w.trim());
                if (!n.isEmpty() && t.contains(n)) return e.end;
            }
        }
        return 0;
    }

    /** Eventos acontecendo agora (sem os de dia inteiro). */
    static List<OrbeWidgets.Event> nowEvents(long now) {
        ArrayList<OrbeWidgets.Event> out = new ArrayList<>();
        if (app.checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) return out;
        Uri.Builder b = CalendarContract.Instances.CONTENT_URI.buildUpon();
        ContentUris.appendId(b, now - 60_000L);
        ContentUris.appendId(b, now + 60_000L);
        try (Cursor c = app.getContentResolver().query(b.build(), new String[]{CalendarContract.Instances.BEGIN,
                CalendarContract.Instances.END, CalendarContract.Instances.TITLE, CalendarContract.Instances.ALL_DAY},
            CalendarContract.Instances.VISIBLE + "=1", null, null)) {
            while (c != null && c.moveToNext()) {
                if (c.getInt(3) == 1) continue;
                OrbeWidgets.Event e = new OrbeWidgets.Event();
                e.begin = c.getLong(0);
                e.end = c.getLong(1);
                e.title = c.getString(2);
                if (e.begin <= now && e.end > now) out.add(e);
            }
        } catch (Exception ignored) {
        }
        return out;
    }

    static boolean calendarAllowed() {
        return app != null && app.checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED;
    }

    // ---------- O que acontece ----------

    private static void changed(Rotina old, Rotina now) {
        // Não perturbe: liga se a nova pede; desliga só se fomos nós que ligamos
        Badges b = Badges.instance;
        if (b != null) try {
            if (now != null && now.dnd) {
                if (b.getCurrentInterruptionFilter() == NotificationListenerService.INTERRUPTION_FILTER_ALL) {
                    b.requestInterruptionFilter(NotificationListenerService.INTERRUPTION_FILTER_PRIORITY);
                    dndByUs = true;
                }
            } else if (dndByUs) {
                b.requestInterruptionFilter(NotificationListenerService.INTERRUPTION_FILTER_ALL);
                dndByUs = false;
            }
        } catch (Exception ignored) {
        }
        save();
        if (now != null && b != null) try {
            StatusBarNotification[] l = b.getActiveNotifications();
            if (l != null) for (StatusBarNotification s : l) silence(b, s);
        } catch (Exception ignored) {
        }
        if (listener != null) listener.run();
    }

    /** Notificação de um app silenciado: some agora e volta quando a rotina acabar. */
    static void silence(NotificationListenerService b, StatusBarNotification s) {
        Rotina r = active;
        if (r == null || !r.silenced.contains(s.getPackageName()) || s.isOngoing()) return;
        long now = System.currentTimeMillis();
        long dur = activeUntil > now ? activeUntil - now : 3600_000L;
        try { b.snoozeNotification(s.getKey(), dur); } catch (Exception ignored) { }
    }

    /** Páginas que esta rotina mostra (ou null = todas). */
    static Set<String> pagesNow() {
        Rotina r = active;
        return r == null || r.pages.isEmpty() ? null : new HashSet<>(r.pages);
    }

    static String daysText(int d) {
        if (d == 0b1111111) return Tr.t("Todos os dias");
        if (d == 0b0011111) return Tr.t("Dias úteis");
        if (d == 0b1100000) return Tr.t("Fim de semana");
        StringBuilder s = new StringBuilder();
        for (int i = 0; i < 7; i++) if ((d >> i & 1) == 1) { if (s.length() > 0) s.append(", "); s.append(DAY[i]); }
        return s.toString();
    }

    static final String[] DAY = Tr.PT ? new String[]{"seg", "ter", "qua", "qui", "sex", "sáb", "dom"}
        : new String[]{"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"};

    static String hm(int min) { return String.format(java.util.Locale.ROOT, "%02d:%02d", min / 60, min % 60); }

    /** "Horário · 22:00–07:00 · Todos os dias" etc. */
    static String summary(Rotina r) {
        switch (r.when) {
            case HORARIO: return hm(r.start) + "–" + hm(r.end) + " · " + daysText(r.days);
            case AGENDA: return Tr.t("Agenda: ") + (r.words.trim().isEmpty() ? "—" : r.words.trim());
            default: return Tr.t("Liga quando você quiser");
        }
    }

    static boolean dndAllowed(Context c) {
        return c.getSystemService(NotificationManager.class).isNotificationPolicyAccessGranted() || Badges.instance != null;
    }
}
