package dev.orbe.ratio;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Intent;
import android.graphics.Bitmap;
import android.text.TextUtils;
import android.text.format.DateUtils;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.HashSet;
import java.util.List;

/** Tree: todas as conversas (WhatsApp, Telegram, Instagram…) numa lista só, por pessoa. */
final class TreePanel extends FrameLayout {
    final Ratio r;
    private final ScrollView sv;
    private final LinearLayout col, chips, list;
    private String group;              // null = todas
    private boolean unreadOnly;
    private TreeStore.Conv openConv;
    private LinearLayout openMsgs;
    private ScrollView openScroll;

    TreePanel(Ratio r) {
        super(r);
        this.r = r;
        sv = new ScrollView(r);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        addView(sv, new LayoutParams(-1, -1));
        col = new LinearLayout(r);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(18), 0, Ui.dp(18), 0);
        sv.addView(col);
        col.addView(Ui.text(r, "Tree", 36, Ui.fg, 800));
        HorizontalScrollView hs = new HorizontalScrollView(r);
        hs.setHorizontalScrollBarEnabled(false);
        chips = new LinearLayout(r);
        hs.addView(chips);
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-1, -2);
        hl.topMargin = Ui.dp(12);
        hl.bottomMargin = Ui.dp(10);
        col.addView(hs, hl);
        list = new LinearLayout(r);
        list.setOrientation(LinearLayout.VERTICAL);
        col.addView(list);
    }

    void setInsets(int top, int bottom, int ime) { sv.setPadding(0, top + Ui.dp(14), 0, bottom + Ui.dp(16)); }

    private TextView chip(String label, boolean on, Runnable click, Runnable longClick) {
        TextView t = Ui.text(r, label, 14, on ? Ui.bg : Ui.fg, 700);
        t.setGravity(Gravity.CENTER);
        t.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        t.setBackground(on ? Ui.rounded(Ui.fg, 16) : Ui.outline(16));
        t.setOnClickListener(v -> click.run());
        if (longClick != null) t.setOnLongClickListener(v -> { Ui.haptic(v); longClick.run(); return true; });
        LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, Ui.dp(34));
        l.rightMargin = Ui.dp(8);
        chips.addView(t, l);
        return t;
    }

    void refresh() {
        chips.removeAllViews();
        chip("Todas", group == null && !unreadOnly, () -> { group = null; unreadOnly = false; refresh(); }, null);
        chip("Não lidas", unreadOnly, () -> { unreadOnly = !unreadOnly; refresh(); }, null);
        for (String g : new ArrayList<>(TreeStore.groups.keySet()))
            chip(g, g.equals(group), () -> { group = g.equals(group) ? null : g; refresh(); },
                () -> r.sheet.menu(g, new String[]{"Renomear grupo", "✕ Apagar grupo"}, new Runnable[]{
                    () -> r.sheet.prompt("Renomear", null, g, false, n -> {
                        TreeStore.groups.put(n, TreeStore.groups.remove(g));
                        if (g.equals(group)) group = n;
                        TreeStore.save();
                        refresh();
                    }),
                    () -> { TreeStore.groups.remove(g); if (g.equals(group)) group = null; TreeStore.save(); refresh(); }}));
        chip("+ Grupo", false, () -> r.sheet.prompt("Novo grupo de pessoas", "Ex.: Família, Alunos, Trabalho", null, false, n -> {
            TreeStore.groups.put(n, new HashSet<>());
            TreeStore.save();
            group = n;
            refresh();
            Toast.makeText(r, "Segure uma conversa para pôr no grupo", Toast.LENGTH_LONG).show();
        }), null);

        list.removeAllViews();
        if (!TreeStore.connected && TreeStore.convs.isEmpty()) {
            TextView t = Ui.text(r, "O Tree junta as conversas de todos os apps que chegam como notificação.\n\nToque aqui para permitir o acesso às notificações.",
                15, Ui.dim, 500);
            t.setLineSpacing(0, 1.25f);
            t.setPadding(Ui.dp(4), Ui.dp(20), Ui.dp(4), 0);
            t.setOnClickListener(v -> r.startActivity(new Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
            list.addView(t);
            return;
        }
        List<TreeStore.Conv> l = TreeStore.list(group, unreadOnly);
        if (l.isEmpty()) {
            TextView t = Ui.text(r, group != null ? "Nenhuma conversa neste grupo ainda." : "Sem conversas por aqui. As mensagens novas aparecem assim que chegarem.",
                15, Ui.faint, 500);
            t.setPadding(Ui.dp(4), Ui.dp(20), Ui.dp(4), 0);
            list.addView(t);
        }
        for (TreeStore.Conv c : l) list.addView(row(c));
        List<TreeStore.Conv> sn = TreeStore.snoozed();
        if (!sn.isEmpty()) {
            TextView h = Ui.text(r, "ADIADAS", 12, Ui.dim, 700);
            h.setLetterSpacing(0.12f);
            h.setPadding(Ui.dp(4), Ui.dp(22), 0, Ui.dp(8));
            list.addView(h);
            for (TreeStore.Conv c : sn) list.addView(row(c));
        }
        if (openConv != null) fillConversation();
    }

    private View row(TreeStore.Conv c) {
        LinearLayout row = new LinearLayout(r);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(Ui.dp(4), Ui.dp(10), Ui.dp(4), Ui.dp(10));
        row.setBackground(r.getDrawable(android.R.drawable.list_selector_background));
        row.addView(avatar(c, 46), new LinearLayout.LayoutParams(Ui.dp(46), Ui.dp(46)));
        LinearLayout tx = new LinearLayout(r);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(14), 0, Ui.dp(8), 0);
        LinearLayout top = new LinearLayout(r);
        TextView name = Ui.text(r, c.title, 16, Ui.fg, c.unread > 0 ? 800 : 600);
        name.setSingleLine();
        name.setEllipsize(TextUtils.TruncateAt.END);
        top.addView(name, new LinearLayout.LayoutParams(0, -2, 1));
        TextView when = Ui.text(r, c.snoozeUntil > System.currentTimeMillis() ? "⏰ " + hour(c.snoozeUntil) : ago(c.last), 12, Ui.dim, 500);
        top.addView(when);
        tx.addView(top);
        TreeStore.Msg m = c.msgs.isEmpty() ? null : c.msgs.get(c.msgs.size() - 1);
        String prev = m == null ? "" : (m.mine ? "Você: " : c.group && m.sender != null ? m.sender + ": " : "") + m.text;
        TextView p = Ui.text(r, appName(c) + " · " + prev, 14, c.unread > 0 ? Ui.fg : Ui.dim, c.unread > 0 ? 600 : 400);
        p.setSingleLine();
        p.setEllipsize(TextUtils.TruncateAt.END);
        p.setPadding(0, Ui.dp(4), 0, 0);
        tx.addView(p);
        row.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (c.unread > 0) {
            TextView u = Ui.text(r, String.valueOf(Math.min(99, c.unread)), 12, Ui.bg, 800);
            u.setGravity(Gravity.CENTER);
            u.setMinWidth(Ui.dp(22));
            u.setPadding(Ui.dp(6), 0, Ui.dp(6), 0);
            u.setBackground(Ui.rounded(Ui.fg, 11));
            row.addView(u, new LinearLayout.LayoutParams(-2, Ui.dp(22)));
        }
        row.setOnClickListener(v -> open(c));
        row.setOnLongClickListener(v -> { Ui.haptic(v); convMenu(c); return true; });
        return row;
    }

    private View avatar(TreeStore.Conv c, int sizeDp) {
        FrameLayout f = new FrameLayout(r);
        if (c.avatar != null) {
            ImageView iv = new ImageView(r);
            iv.setImageBitmap(gray(c.avatar));
            iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
            iv.setClipToOutline(true);
            iv.setBackground(Ui.rounded(Ui.card, sizeDp / 2f));
            f.addView(iv, new LayoutParams(-1, -1));
        } else {
            TextView t = Ui.text(r, Ui.initials(c.title), sizeDp * 0.36f, Ui.fg, 700);
            t.setGravity(Gravity.CENTER);
            t.setBackground(Ui.outline(sizeDp / 2f));
            f.addView(t, new LayoutParams(-1, -1));
        }
        Apps.App a = r.apps.byPackage(c.pkg);
        if (a != null && a.icon != null) {
            ImageView ic = new ImageView(r);
            ic.setImageBitmap(a.icon);
            ic.setBackground(Ui.rounded(Ui.bg, 9));
            ic.setPadding(Ui.dp(2), Ui.dp(2), Ui.dp(2), Ui.dp(2));
            f.addView(ic, new LayoutParams(Ui.dp(18), Ui.dp(18), Gravity.END | Gravity.BOTTOM));
        }
        return f;
    }

    private static Bitmap gray(Bitmap b) {
        Bitmap o = Bitmap.createBitmap(b.getWidth(), b.getHeight(), Bitmap.Config.ARGB_8888);
        android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG);
        android.graphics.ColorMatrix cm = new android.graphics.ColorMatrix();
        cm.setSaturation(0);
        p.setColorFilter(new android.graphics.ColorMatrixColorFilter(cm));
        new android.graphics.Canvas(o).drawBitmap(b, 0, 0, p);
        return o;
    }

    private String appName(TreeStore.Conv c) {
        Apps.App a = r.apps.byPackage(c.pkg);
        return a != null ? a.label : c.pkg;
    }

    private static String ago(long t) {
        if (t <= 0) return "";
        if (DateUtils.isToday(t)) return new SimpleDateFormat("HH:mm", RootPanel.BR).format(new Date(t));
        return DateUtils.getRelativeTimeSpanString(t, System.currentTimeMillis(), DateUtils.DAY_IN_MILLIS).toString();
    }

    private static String hour(long t) { return new SimpleDateFormat(DateUtils.isToday(t) ? "HH:mm" : "EEE HH:mm", RootPanel.BR).format(new Date(t)); }

    // ---------- Menu da conversa: adiar, grupos, lida, apagar ----------

    private void convMenu(TreeStore.Conv c) {
        ArrayList<String> items = new ArrayList<>();
        ArrayList<Runnable> acts = new ArrayList<>();
        if (c.snoozeUntil > System.currentTimeMillis()) {
            items.add("Tirar do adiamento");
            acts.add(() -> { c.snoozeUntil = 0; TreeStore.save(); refresh(); });
        } else {
            items.add("Adiar 1 hora");
            acts.add(() -> snooze(c, System.currentTimeMillis() + 3600_000L));
            items.add("Adiar para hoje às 20h");
            acts.add(() -> snooze(c, at(20, 0, false)));
            items.add("Adiar para amanhã às 9h");
            acts.add(() -> snooze(c, at(9, 0, true)));
        }
        for (String g : TreeStore.groups.keySet()) {
            boolean in = TreeStore.groups.get(g).contains(c.key);
            items.add(in ? "Tirar do grupo " + g : "Pôr no grupo " + g);
            acts.add(() -> {
                if (in) TreeStore.groups.get(g).remove(c.key); else TreeStore.groups.get(g).add(c.key);
                TreeStore.save();
                refresh();
            });
        }
        if (c.unread > 0) { items.add("Marcar como lida"); acts.add(() -> TreeStore.markRead(r, c)); }
        items.add("Abrir no " + appName(c));
        acts.add(() -> openInApp(c));
        items.add("✕ Apagar do Tree");
        acts.add(() -> TreeStore.delete(c));
        r.sheet.menu(c.title, items.toArray(new String[0]), acts.toArray(new Runnable[0]));
    }

    private static long at(int h, int m, boolean tomorrow) {
        Calendar c = Calendar.getInstance();
        if (tomorrow) c.add(Calendar.DAY_OF_YEAR, 1);
        c.set(Calendar.HOUR_OF_DAY, h);
        c.set(Calendar.MINUTE, m);
        c.set(Calendar.SECOND, 0);
        if (!tomorrow && c.getTimeInMillis() < System.currentTimeMillis()) c.add(Calendar.DAY_OF_YEAR, 1);
        return c.getTimeInMillis();
    }

    /** Some da lista até a hora marcada; aí chega um lembrete "Responder Fulano". */
    private void snooze(TreeStore.Conv c, long when) {
        c.snoozeUntil = when;
        TreeStore.save();
        if (r.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED)
            r.requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS}, Ratio.REQ_PERMS);
        Intent i = new Intent(r, SnoozeReceiver.class).putExtra("titulo", c.title);
        PendingIntent pi = PendingIntent.getBroadcast(r, c.key.hashCode(), i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        r.getSystemService(AlarmManager.class).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, when, pi);
        Toast.makeText(r, "Adiada até " + hour(when), Toast.LENGTH_SHORT).show();
        refresh();
    }

    private void openInApp(TreeStore.Conv c) {
        try {
            if (c.open != null) { c.open.send(); return; }
        } catch (Exception ignored) {
        }
        Intent i = r.getPackageManager().getLaunchIntentForPackage(c.pkg);
        if (i != null) r.startActivity(i);
    }

    // ---------- Conversa aberta ----------

    private void open(TreeStore.Conv c) {
        openConv = c;
        FrameLayout f = r.sheet.full();
        LinearLayout v = new LinearLayout(r);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(Ui.dp(16), r.topInset + Ui.dp(8), Ui.dp(16), r.bottomInset + Ui.dp(10));
        f.addView(v, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout head = new LinearLayout(r);
        head.setGravity(Gravity.CENTER_VERTICAL);
        TextView back = Ui.text(r, "‹", 34, Ui.fg, 400);
        back.setGravity(Gravity.CENTER);
        back.setOnClickListener(x -> { openConv = null; r.sheet.closeTop(); refresh(); });
        head.addView(back, new LinearLayout.LayoutParams(Ui.dp(36), Ui.dp(44)));
        head.addView(avatar(c, 38), new LinearLayout.LayoutParams(Ui.dp(38), Ui.dp(38)));
        LinearLayout tx = new LinearLayout(r);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(12), 0, 0, 0);
        TextView n = Ui.text(r, c.title, 18, Ui.fg, 800);
        n.setSingleLine();
        n.setEllipsize(TextUtils.TruncateAt.END);
        tx.addView(n);
        tx.addView(Ui.text(r, appName(c), 12, Ui.dim, 600));
        head.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        TextView more = Ui.text(r, "⋯", 22, Ui.fg, 700);
        more.setGravity(Gravity.CENTER);
        more.setOnClickListener(x -> convMenu(c));
        head.addView(more, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(44)));
        v.addView(head);
        openScroll = new ScrollView(r);
        openScroll.setVerticalScrollBarEnabled(false);
        openMsgs = new LinearLayout(r);
        openMsgs.setOrientation(LinearLayout.VERTICAL);
        openMsgs.setPadding(0, Ui.dp(10), 0, Ui.dp(10));
        openScroll.addView(openMsgs);
        v.addView(openScroll, new LinearLayout.LayoutParams(-1, 0, 1));
        // Responder
        LinearLayout bar = new LinearLayout(r);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        EditText e = r.sheet.field(c.reply != null ? "Responder no " + appName(c) : "Abra o app para responder", false);
        e.setImeOptions(EditorInfo.IME_ACTION_SEND);
        e.setEnabled(c.reply != null);
        bar.addView(e, new LinearLayout.LayoutParams(0, Ui.dp(46), 1));
        TextView send = Ui.text(r, c.reply != null ? "↑" : "↗", 20, Ui.bg, 800);
        send.setGravity(Gravity.CENTER);
        send.setBackground(Ui.rounded(Ui.fg, 23));
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(Ui.dp(46), Ui.dp(46));
        sl.leftMargin = Ui.dp(8);
        bar.addView(send, sl);
        Runnable go = () -> {
            if (c.reply == null) { openInApp(c); return; }
            String s = e.getText().toString().trim();
            if (s.isEmpty()) return;
            if (TreeStore.reply(r, c, s)) e.setText("");
            else Toast.makeText(r, "O app não deixou responder daqui. Abra a conversa no app.", Toast.LENGTH_LONG).show();
        };
        send.setOnClickListener(x -> go.run());
        e.setOnEditorActionListener((x, a, ev) -> { go.run(); return true; });
        v.addView(bar);
        TreeStore.markRead(r, c);
        fillConversation();
    }

    private void fillConversation() {
        if (openMsgs == null || openConv == null) return;
        openMsgs.removeAllViews();
        SimpleDateFormat hm = new SimpleDateFormat("HH:mm", RootPanel.BR);
        String lastDay = "";
        for (TreeStore.Msg m : openConv.msgs) {
            String day = DateUtils.isToday(m.time) ? "Hoje" : new SimpleDateFormat("d 'de' MMMM", RootPanel.BR).format(new Date(m.time));
            if (!day.equals(lastDay)) {
                lastDay = day;
                TextView d = Ui.text(r, day, 12, Ui.dim, 700);
                d.setGravity(Gravity.CENTER);
                d.setPadding(0, Ui.dp(12), 0, Ui.dp(6));
                openMsgs.addView(d, new LinearLayout.LayoutParams(-1, -2));
            }
            LinearLayout b = new LinearLayout(r);
            b.setOrientation(LinearLayout.VERTICAL);
            b.setPadding(Ui.dp(12), Ui.dp(8), Ui.dp(12), Ui.dp(8));
            b.setBackground(m.mine ? Ui.rounded(Ui.fg, 16) : Ui.card(16));
            if (openConv.group && !m.mine && m.sender != null) b.addView(Ui.text(r, m.sender, 12, Ui.dim, 700));
            TextView t = Ui.text(r, m.text, 15, m.mine ? Ui.bg : Ui.fg, 500);
            t.setLineSpacing(0, 1.15f);
            t.setTextIsSelectable(true);
            b.addView(t);
            TextView h = Ui.text(r, hm.format(new Date(m.time)), 10, m.mine ? (Ui.light() ? 0x99FFFFFF : 0x99000000) : Ui.faint, 600);
            h.setGravity(Gravity.END);
            h.setPadding(0, Ui.dp(3), 0, 0);
            b.addView(h);
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, -2);
            l.gravity = m.mine ? Gravity.END : Gravity.START;
            l.topMargin = Ui.dp(4);
            if (m.mine) l.leftMargin = Ui.dp(48); else l.rightMargin = Ui.dp(48);
            openMsgs.addView(b, l);
        }
        openScroll.post(() -> openScroll.fullScroll(View.FOCUS_DOWN));
    }
}
