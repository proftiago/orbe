package dev.orbe.home;

import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.List;
import java.util.Locale;

/** Hoje (à esquerda da página 1): busca, data e uma pilha de widgets. */
final class TodayPage extends ScrollView {
    final Home home;
    private final LinearLayout col, list, next, suggest;
    private List<AppInfo> sugg = new java.util.ArrayList<>();
    private long suggAt;
    private final TextView day, time, empty;

    TodayPage(Home h) {
        super(h);
        home = h;
        setVerticalScrollBarEnabled(false);
        setFillViewport(true);
        setClipToPadding(false);
        col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(16), 0, Ui.dp(16), 0);
        addView(col);

        TextView search = Ui.text(h, "⌕  Pesquisar", 17, 0xB3FFFFFF, 400);
        search.setGravity(Gravity.CENTER_VERTICAL);
        search.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        search.setBackground(Ui.glass(12));
        search.setOnClickListener(v -> h.sheets.spotlight());
        col.addView(search, new LinearLayout.LayoutParams(-1, Ui.dp(42)));

        day = Ui.text(h, "", 15, 0xE6FFFFFF, 600);
        day.setPadding(Ui.dp(4), Ui.dp(26), 0, 0);
        Ui.shadow(day);
        col.addView(day);
        time = Ui.text(h, "", 64, Ui.WHITE, 300);
        time.setPadding(Ui.dp(2), Ui.dp(2), 0, Ui.dp(18));
        Ui.shadow(time);
        col.addView(time);

        // Próximo compromisso em destaque
        next = new LinearLayout(h);
        next.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(-1, -2);
        nl.bottomMargin = Ui.dp(14);
        col.addView(next, nl);
        // Sugestões: os apps que você costuma abrir nesta hora
        suggest = new LinearLayout(h);
        suggest.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(-1, -2);
        sl.bottomMargin = Ui.dp(14);
        col.addView(suggest, sl);
        list = new LinearLayout(h);
        list.setOrientation(LinearLayout.VERTICAL);
        col.addView(list);
        empty = Ui.text(h, "Toque em Editar e depois em + para colocar widgets aqui.", 14, 0xB3FFFFFF, 400);
        empty.setGravity(Gravity.CENTER);
        empty.setPadding(Ui.dp(20), Ui.dp(30), Ui.dp(20), Ui.dp(10));
        col.addView(empty);

        TextView edit = home.pill("Editar");
        edit.setTextSize(14);
        edit.setOnClickListener(v -> {
            if (home.editing) home.sheets.add(); else home.setEditing(true);
        });
        LinearLayout.LayoutParams el = new LinearLayout.LayoutParams(Ui.dp(96), Ui.dp(34));
        el.gravity = Gravity.CENTER_HORIZONTAL;
        el.topMargin = Ui.dp(14);
        el.bottomMargin = Ui.dp(30);
        col.addView(edit, el);
        tick();
    }

    void setInsets(int top, int bottom) { setPadding(0, top + Ui.dp(12), 0, bottom + Ui.dp(10)); }

    void tick() {
        Date now = new Date();
        Locale br = new Locale("pt", "BR");
        String d = new SimpleDateFormat("EEEE, d 'de' MMMM", br).format(now);
        day.setText(d.substring(0, 1).toUpperCase() + d.substring(1));
        time.setText(new SimpleDateFormat("HH:mm", br).format(now));
        if (home.loaded) {
            fillNext();
            if (System.currentTimeMillis() - suggAt > 30 * 60_000L) loadSuggestions();
        }
    }

    private void fillNext() {
        next.removeAllViews();
        java.util.List<OrbeWidgets.Event> ev = OrbeWidgets.events(home, 4);
        if (ev == null) return;
        long now = System.currentTimeMillis();
        OrbeWidgets.Event e = null;
        for (OrbeWidgets.Event x : ev) if (!x.allDay && x.begin - now < 12 * 3600_000L && x.end > now) { e = x; break; }
        if (e == null) return;
        next.setBackground(Ui.glass(18));
        next.setPadding(Ui.dp(16), Ui.dp(14), Ui.dp(16), Ui.dp(14));
        long mins = (e.begin - now) / 60_000L;
        String when = e.begin <= now ? "Agora" : mins < 60 ? "Em " + mins + " min"
            : "Às " + new SimpleDateFormat("HH:mm", new Locale("pt", "BR")).format(new Date(e.begin));
        TextView w = Ui.text(home, "PRÓXIMO · " + when.toUpperCase(), 12, e.color != 0 ? e.color | 0xFF000000 : Ui.BLUE, 700);
        w.setLetterSpacing(0.06f);
        next.addView(w);
        TextView t = Ui.text(home, e.title == null ? "(sem título)" : e.title, 20, Ui.WHITE, 700);
        t.setPadding(0, Ui.dp(6), 0, 0);
        next.addView(t);
        SimpleDateFormat hm = new SimpleDateFormat("HH:mm", new Locale("pt", "BR"));
        next.addView(Ui.text(home, hm.format(new Date(e.begin)) + " – " + hm.format(new Date(e.end)), 13, 0xB3FFFFFF, 500));
        long id = e.id;
        next.setOnClickListener(v -> {
            try {
                home.startActivity(new android.content.Intent(android.content.Intent.ACTION_VIEW,
                    android.content.ContentUris.withAppendedId(android.provider.CalendarContract.Events.CONTENT_URI, id)));
            } catch (Exception ignored) {
            }
        });
    }

    /** Conta, nos últimos 14 dias, que apps você abriu perto deste horário (±1 h). */
    private void loadSuggestions() {
        suggAt = System.currentTimeMillis();
        home.bg.execute(() -> {
            java.util.HashMap<String, Integer> count = new java.util.HashMap<>();
            try {
                android.app.usage.UsageStatsManager usm = home.getSystemService(android.app.usage.UsageStatsManager.class);
                long now = System.currentTimeMillis();
                android.app.usage.UsageEvents evs = usm.queryEvents(now - 14L * 86_400_000L, now);
                android.app.usage.UsageEvents.Event ev = new android.app.usage.UsageEvents.Event();
                java.util.Calendar c = java.util.Calendar.getInstance();
                int hr = c.get(java.util.Calendar.HOUR_OF_DAY);
                while (evs.hasNextEvent()) {
                    evs.getNextEvent(ev);
                    if (ev.getEventType() != android.app.usage.UsageEvents.Event.ACTIVITY_RESUMED) continue;
                    c.setTimeInMillis(ev.getTimeStamp());
                    int d = Math.abs(c.get(java.util.Calendar.HOUR_OF_DAY) - hr);
                    if (Math.min(d, 24 - d) > 1) continue;
                    count.merge(ev.getPackageName(), 1, Integer::sum);
                }
            } catch (Exception ignored) {
            }
            home.ui.post(() -> {
                java.util.ArrayList<String> pk = new java.util.ArrayList<>(count.keySet());
                pk.sort((a, b) -> count.get(b) - count.get(a));
                java.util.ArrayList<AppInfo> out = new java.util.ArrayList<>();
                for (String p : pk) {
                    if (p.equals(home.getPackageName())) continue;
                    AppInfo a = home.model.byPackage(p);
                    if (a == null || home.model.isHidden(a)) continue;
                    out.add(a);
                    if (out.size() == 4) break;
                }
                sugg = out;
                fillSuggestions();
            });
        });
    }

    private void fillSuggestions() {
        suggest.removeAllViews();
        if (sugg.isEmpty()) return;
        suggest.setBackground(Ui.glass(18));
        suggest.setPadding(0, Ui.dp(12), 0, Ui.dp(6));
        TextView hd = Ui.text(home, "SUGESTÕES PARA AGORA", 12, 0xB3FFFFFF, 700);
        hd.setLetterSpacing(0.06f);
        hd.setPadding(Ui.dp(16), 0, 0, Ui.dp(8));
        suggest.addView(hd);
        LinearLayout row = new LinearLayout(home);
        int cw = (home.screenW - Ui.dp(32)) / 4;
        for (AppInfo a : sugg) {
            IconView iv = new IconView(home, Item.app(a.key), true);
            iv.onTap = () -> home.launch(a, iv.img);
            iv.onLong = () -> { Ui.haptic(iv); home.sheets.libraryMenu(iv.img, a); };
            row.addView(iv, new LinearLayout.LayoutParams(cw, home.iconPx + Ui.dp(34)));
        }
        suggest.addView(row);
    }

    void rebuild() {
        if (home.loaded) { fillNext(); if (sugg.isEmpty()) loadSuggestions(); else fillSuggestions(); }
        list.removeAllViews();
        for (Item it : home.model.today) {
            View w = home.makeView(it, null);
            int hgt = it.h >= 4 ? Ui.dp(340) : it.w <= 2 ? Ui.dp(170) : Ui.dp(178);
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-1, hgt);
            l.bottomMargin = Ui.dp(14);
            list.addView(w, l);
        }
        empty.setVisibility(home.model.today.isEmpty() ? VISIBLE : GONE);
    }

    void setEditing(boolean e) {
        for (int i = 0; i < list.getChildCount(); i++) {
            View v = list.getChildAt(i);
            if (v instanceof WidgetFrame) ((WidgetFrame) v).setEditing(e);
            else if (v instanceof StackView) ((StackView) v).setEditing(e);
        }
    }
}
