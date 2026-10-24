package dev.orbe.home;

import android.app.Notification;
import android.app.PendingIntent;
import android.graphics.drawable.Icon;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/** Atividades ao Vivo (como no iPhone): corrida do Uber, timer, entrega, navegação, ligação…
 *  Vêm das notificações contínuas dos apps; o resto (USB, carregando, serviços) fica de fora. */
final class Live {
    static final class Act {
        String key, pkg, title, text;
        int max, progress;
        boolean indeterminate, chrono, countDown;
        long when;
        int color;
        PendingIntent open;
        Notification.Action[] actions;
        Icon large;
        android.widget.RemoteViews custom;   // apps que desenham a própria notificação (ex.: timer do Relógio)
        String digest;                       // textos lidos do desenho próprio (para a pílula)
        long chronoBase;                     // e o cronômetro dele (base em elapsedRealtime)
        boolean digested;
    }

    /** Lê os textos e o cronômetro de dentro do desenho próprio da notificação. */
    static void digest(android.content.Context c, Act a) {
        if (a.digested || a.custom == null) return;
        a.digested = true;
        try {
            android.widget.FrameLayout tmp = new android.widget.FrameLayout(c);
            android.view.View v = a.custom.apply(c, tmp);
            StringBuilder sb = new StringBuilder();
            java.util.ArrayDeque<android.view.View> q = new java.util.ArrayDeque<>();
            q.add(v);
            while (!q.isEmpty()) {
                android.view.View x = q.poll();
                if (x.getVisibility() != android.view.View.VISIBLE) continue;
                if (x instanceof android.widget.Chronometer) {
                    android.widget.Chronometer ch = (android.widget.Chronometer) x;
                    if (a.chronoBase == 0) { a.chronoBase = ch.getBase(); a.countDown = ch.isCountDown(); }
                } else if (x instanceof android.widget.TextView) {
                    CharSequence t = ((android.widget.TextView) x).getText();
                    if (t != null && t.toString().trim().length() > 0 && sb.length() < 60) {
                        if (sb.length() > 0) sb.append(" · ");
                        sb.append(t.toString().trim());
                    }
                }
                if (x instanceof android.view.ViewGroup) {
                    android.view.ViewGroup g = (android.view.ViewGroup) x;
                    for (int i = 0; i < g.getChildCount(); i++) q.add(g.getChildAt(i));
                }
            }
            a.digest = sb.toString();
        } catch (Exception ignored) {
        }
    }

    /** Apps que costumam ter atividade ao vivo (contam mesmo sem barra de progresso). */
    private static final Set<String> APPS = new HashSet<>(Arrays.asList("com.ubercab", "com.ubercab.eats", "com.taxis99",
        "br.com.brainweb.ifood", "com.rappi", "com.google.android.deskclock", "com.android.deskclock", "com.oneplus.deskclock",
        "com.coloros.alarmclock", "com.google.android.apps.maps", "com.waze", "com.google.android.dialer", "com.android.dialer",
        "br.com.mercadolivre", "com.mercadolibre", "com.shopee.br", "com.correios.sro", "com.strava", "com.google.android.apps.fitness",
        "com.google.android.apps.recorder", "com.android.soundrecorder", "com.google.android.apps.meetings"));
    private static final Set<String> CATS = new HashSet<>(Arrays.asList(Notification.CATEGORY_NAVIGATION,
        Notification.CATEGORY_STOPWATCH, Notification.CATEGORY_CALL, Notification.CATEGORY_WORKOUT,
        Notification.CATEGORY_LOCATION_SHARING, Notification.CATEGORY_PROGRESS));
    private static final int FLAG_PROMOTED = 0x00040000;  // Notification.FLAG_PROMOTED_ONGOING (Android 16)

    static volatile List<Act> items = new ArrayList<>();
    static Runnable listener;                     // o Home se registra aqui
    private static final Handler main = new Handler(Looper.getMainLooper());

    static void refresh(NotificationListenerService s) {
        ArrayList<Act> out = new ArrayList<>();
        try {
            StatusBarNotification[] all = s.getActiveNotifications();
            if (all != null) for (StatusBarNotification sbn : all) {
                Act a = from(sbn);
                if (a != null) out.add(a);
            }
        } catch (Exception ignored) {
        }
        out.sort((a, b) -> Long.compare(b.when, a.when));
        items = out;
        main.post(() -> { if (listener != null) listener.run(); });
    }

    static void clear() {
        items = new ArrayList<>();
        main.post(() -> { if (listener != null) listener.run(); });
    }

    // ---------- Na tela ----------

    /** Cronômetro/contagem igual ao da notificação (o "when" é o início, ou o fim na contagem regressiva). */
    static android.widget.Chronometer chrono(android.content.Context c, Act a, float sp, int color) {
        android.widget.Chronometer ch = new android.widget.Chronometer(c);
        ch.setBase(a.chronoBase != 0 ? a.chronoBase : android.os.SystemClock.elapsedRealtime() + (a.when - System.currentTimeMillis()));
        ch.setCountDown(a.countDown);
        ch.setTextSize(sp);
        ch.setTextColor(color);
        ch.setTypeface(android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, 700, false));
        ch.setFontFeatureSettings("tnum");
        ch.start();
        return ch;
    }

    static void open(Home h, Act a) {
        try {
            if (a.open != null) { a.open.send(); return; }
        } catch (Exception ignored) {
        }
        android.content.Intent i = h.getPackageManager().getLaunchIntentForPackage(a.pkg);
        if (i != null) h.startActivity(i);
    }

    /** Cartão completo (página Hoje): app, título, texto, tempo ou porcentagem, barra e botões. */
    static android.view.View card(Home h, Act a) {
        android.widget.LinearLayout c = new android.widget.LinearLayout(h);
        c.setOrientation(android.widget.LinearLayout.VERTICAL);
        c.setBackground(Ui.glass(18));
        c.setPadding(Ui.dp(14), Ui.dp(12), Ui.dp(14), Ui.dp(12));
        android.widget.LinearLayout top = new android.widget.LinearLayout(h);
        top.setGravity(android.view.Gravity.CENTER_VERTICAL);
        AppInfo ap = h.model.byPackage(a.pkg);
        android.widget.ImageView ic = new android.widget.ImageView(h);
        if (a.large != null) {
            try { ic.setImageDrawable(a.large.loadDrawable(h)); } catch (Exception e) { if (ap != null) ic.setImageBitmap(ap.icon); }
            ic.setBackground(Ui.rounded(Ui.FILL, 10));
            ic.setClipToOutline(true);
        } else if (ap != null) ic.setImageBitmap(ap.icon);
        ic.setScaleType(android.widget.ImageView.ScaleType.CENTER_CROP);
        top.addView(ic, new android.widget.LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40)));
        android.widget.LinearLayout tx = new android.widget.LinearLayout(h);
        tx.setOrientation(android.widget.LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(12), 0, Ui.dp(8), 0);
        android.widget.TextView app = Ui.text(h, (ap != null ? ap.label : a.pkg).toUpperCase(), 11, Ui.ON_GLASS2, 700);
        app.setLetterSpacing(0.06f);
        tx.addView(app);
        if (a.custom != null) {
            // O próprio desenho do app (com o cronômetro dele)
            try {
                android.view.View v = a.custom.apply(h, tx);
                tx.addView(v, new android.widget.LinearLayout.LayoutParams(-1, -2));
            } catch (Exception e) {
                tx.addView(Ui.text(h, Tr.t("Em andamento"), 16, Ui.ON_GLASS, 700));
            }
        }
        if (!a.title.isEmpty()) {
            android.widget.TextView t = Ui.text(h, a.title, 16, Ui.ON_GLASS, 700);
            t.setMaxLines(2);
            tx.addView(t);
        }
        if (!a.text.isEmpty()) {
            android.widget.TextView t = Ui.text(h, a.text, 13, Ui.ON_GLASS2, 500);
            t.setMaxLines(2);
            tx.addView(t);
        }
        top.addView(tx, new android.widget.LinearLayout.LayoutParams(0, -2, 1));
        if (a.chrono) top.addView(chrono(h, a, 22, Ui.ON_GLASS));
        else if (a.max > 0) top.addView(Ui.text(h, Math.round(100f * a.progress / a.max) + "%", 20, Ui.ON_GLASS, 700));
        c.addView(top);
        if (a.max > 0 || a.indeterminate) {
            android.widget.ProgressBar pb = new android.widget.ProgressBar(h, null, android.R.attr.progressBarStyleHorizontal);
            pb.setIndeterminate(a.indeterminate && a.max == 0);
            pb.setMax(Math.max(1, a.max));
            pb.setProgress(a.progress);
            int tint = a.color != 0 ? a.color | 0xFF000000 : Ui.BLUE;
            pb.setProgressTintList(android.content.res.ColorStateList.valueOf(tint));
            pb.setIndeterminateTintList(android.content.res.ColorStateList.valueOf(tint));
            pb.setProgressBackgroundTintList(android.content.res.ColorStateList.valueOf(0x40FFFFFF));
            android.widget.LinearLayout.LayoutParams pl = new android.widget.LinearLayout.LayoutParams(-1, Ui.dp(6));
            pl.topMargin = Ui.dp(10);
            c.addView(pb, pl);
        }
        // Botões da notificação (pausar, parar, ligar…), sem os de resposta por texto
        if (a.actions != null) {
            android.widget.LinearLayout bar = new android.widget.LinearLayout(h);
            int n = 0;
            for (Notification.Action ac : a.actions) {
                if (n >= 3 || ac.title == null || ac.actionIntent == null) continue;
                if (ac.getRemoteInputs() != null && ac.getRemoteInputs().length > 0) continue;
                android.widget.TextView b = h.pill(ac.title.toString());
                b.setTextSize(13);
                b.setOnClickListener(v -> { try { ac.actionIntent.send(); } catch (Exception ignored) { } });
                android.widget.LinearLayout.LayoutParams bl = new android.widget.LinearLayout.LayoutParams(0, Ui.dp(34), 1);
                if (n > 0) bl.leftMargin = Ui.dp(8);
                bar.addView(b, bl);
                n++;
            }
            if (n > 0) {
                android.widget.LinearLayout.LayoutParams bl = new android.widget.LinearLayout.LayoutParams(-1, -2);
                bl.topMargin = Ui.dp(10);
                c.addView(bar, bl);
            }
        }
        c.setOnClickListener(v -> open(h, a));
        return c;
    }

    private static Act from(StatusBarNotification sbn) {
        String pkg = sbn.getPackageName();
        if (pkg.equals("android") || pkg.equals("com.android.systemui") || pkg.equals("dev.orbe.home")) return null;
        Notification n = sbn.getNotification();
        if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return null;
        Bundle ex = n.extras;
        String tpl = ex.getString(Notification.EXTRA_TEMPLATE, "");
        if (tpl.contains("MediaStyle")) return null;                // música: já tem o widget Tocando Agora
        int max = ex.getInt(Notification.EXTRA_PROGRESS_MAX, 0), prog = ex.getInt(Notification.EXTRA_PROGRESS, 0);
        boolean ind = ex.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE, false);
        boolean chrono = ex.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER, false);
        boolean promoted = (n.flags & FLAG_PROMOTED) != 0 || ex.getBoolean("android.requestPromotedOngoing", false);
        boolean ongoing = sbn.isOngoing() || (n.flags & Notification.FLAG_FOREGROUND_SERVICE) != 0;
        boolean live = promoted || CATS.contains(n.category) || (ongoing && (max > 0 || ind || chrono))
            || (APPS.contains(pkg) && (ongoing || n.contentView != null));
        if (!live) return null;
        CharSequence t = ex.getCharSequence(Notification.EXTRA_TITLE), x = ex.getCharSequence(Notification.EXTRA_TEXT);
        if (t == null && x == null && n.contentView == null) return null;
        Act a = new Act();
        a.key = sbn.getKey();
        a.pkg = pkg;
        a.title = t != null ? t.toString() : "";
        a.text = x != null ? x.toString() : "";
        a.max = max;
        a.progress = prog;
        a.indeterminate = ind;
        a.chrono = chrono;
        a.countDown = ex.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN, false);
        a.when = n.when != 0 ? n.when : sbn.getPostTime();
        a.color = n.color;
        a.open = n.contentIntent;
        a.actions = n.actions;
        a.large = n.getLargeIcon();
        if (t == null && x == null) a.custom = n.contentView;
        return a;
    }
}
