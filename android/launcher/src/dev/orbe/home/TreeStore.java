package dev.orbe.home;

import android.app.Notification;
import android.app.PendingIntent;
import android.app.Person;
import android.app.RemoteInput;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.drawable.Icon;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.Parcelable;
import android.service.notification.StatusBarNotification;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Tree: as conversas de todos os apps de mensagem, juntas. Tudo fica só no celular (tree.json). */
final class TreeStore {
    static final class Msg { String text, sender; long time; boolean mine; }

    static final class Conv {
        String key, pkg, title;
        boolean group;
        long last, snoozeUntil;
        int unread;
        final ArrayList<Msg> msgs = new ArrayList<>();
        // Só enquanto a notificação existir (não vai para o arquivo)
        transient Notification.Action reply, markRead;
        transient PendingIntent open;
        transient String notifKey;
        transient Bitmap avatar;
    }

    /** Apps de conversa conhecidos (os outros entram se a notificação for do tipo mensagem). */
    static final Set<String> CHAT = new HashSet<>(Arrays.asList("com.whatsapp", "com.whatsapp.w4b", "org.telegram.messenger",
        "uz.unnarsx.cherrygram", "org.thunderdog.challegram", "com.instagram.android", "com.facebook.orca", "com.discord",
        "com.google.android.apps.messaging", "org.thoughtcrime.securesms", "com.twitter.android", "com.instagram.barcelona",
        "com.android.messaging", "com.samsung.android.messaging", "com.microsoft.teams", "com.slack"));

    static final LinkedHashMap<String, Conv> convs = new LinkedHashMap<>();
    static final LinkedHashMap<String, Set<String>> groups = new LinkedHashMap<>();   // grupos de pessoas
    static boolean connected;
    static Runnable listener;
    private static File file;
    private static final Handler main = new Handler(Looper.getMainLooper());

    static synchronized void init(Context c) {
        if (file != null) return;
        file = new File(c.getFilesDir(), "tree.json");
        try {
            if (!file.exists()) return;
            JSONObject o = new JSONObject(new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8));
            JSONArray a = o.optJSONArray("conversas");
            if (a != null) for (int i = 0; i < a.length(); i++) {
                JSONObject j = a.getJSONObject(i);
                Conv cv = new Conv();
                cv.key = j.getString("k");
                cv.pkg = j.getString("p");
                cv.title = j.optString("t");
                cv.group = j.optBoolean("g");
                cv.last = j.optLong("l");
                cv.unread = j.optInt("u");
                cv.snoozeUntil = j.optLong("s");
                JSONArray ms = j.optJSONArray("m");
                if (ms != null) for (int k = 0; k < ms.length(); k++) {
                    JSONObject x = ms.getJSONObject(k);
                    Msg m = new Msg();
                    m.text = x.optString("x");
                    m.sender = x.optString("f", null);
                    m.time = x.optLong("h");
                    m.mine = x.optBoolean("e");
                    cv.msgs.add(m);
                }
                convs.put(cv.key, cv);
            }
            JSONObject g = o.optJSONObject("grupos");
            if (g != null) for (java.util.Iterator<String> it = g.keys(); it.hasNext(); ) {
                String n = it.next();
                JSONArray ks = g.getJSONArray(n);
                HashSet<String> s = new HashSet<>();
                for (int k = 0; k < ks.length(); k++) s.add(ks.getString(k));
                groups.put(n, s);
            }
        } catch (Exception ignored) {
        }
    }

    static synchronized void save() {
        if (file == null) return;
        try {
            JSONObject o = new JSONObject();
            JSONArray a = new JSONArray();
            for (Conv cv : convs.values()) {
                JSONObject j = new JSONObject();
                j.put("k", cv.key).put("p", cv.pkg).put("t", cv.title).put("g", cv.group).put("l", cv.last)
                    .put("u", cv.unread).put("s", cv.snoozeUntil);
                JSONArray ms = new JSONArray();
                for (Msg m : cv.msgs) {
                    JSONObject x = new JSONObject().put("x", m.text).put("h", m.time).put("e", m.mine);
                    if (m.sender != null) x.put("f", m.sender);
                    ms.put(x);
                }
                j.put("m", ms);
                a.put(j);
            }
            o.put("conversas", a);
            JSONObject g = new JSONObject();
            for (Map.Entry<String, Set<String>> e : groups.entrySet()) g.put(e.getKey(), new JSONArray(e.getValue()));
            o.put("grupos", g);
            File tmp = new File(file.getPath() + ".tmp");
            try (FileOutputStream f = new FileOutputStream(tmp)) { f.write(o.toString().getBytes(StandardCharsets.UTF_8)); }
            tmp.renameTo(file);
        } catch (Exception ignored) {
        }
    }

    static void changed() {
        main.post(() -> { if (listener != null) listener.run(); });
    }

    /** Conversas em ordem (mais recente primeiro), sem as adiadas. */
    static synchronized List<Conv> list(String group, boolean onlyUnread) {
        long now = System.currentTimeMillis();
        ArrayList<Conv> l = new ArrayList<>();
        Set<String> g = group != null ? groups.get(group) : null;
        for (Conv c : convs.values()) {
            if (c.snoozeUntil > now) continue;
            if (g != null && !g.contains(c.key)) continue;
            if (onlyUnread && c.unread == 0) continue;
            l.add(c);
        }
        l.sort((a, b) -> Long.compare(b.last, a.last));
        return l;
    }

    static synchronized List<Conv> snoozed() {
        long now = System.currentTimeMillis();
        ArrayList<Conv> l = new ArrayList<>();
        for (Conv c : convs.values()) if (c.snoozeUntil > now) l.add(c);
        l.sort((a, b) -> Long.compare(a.snoozeUntil, b.snoozeUntil));
        return l;
    }

    // ---------- Notificação → conversa ----------

    static synchronized void onPosted(Context ctx, StatusBarNotification sbn, boolean persist) {
        Notification n = sbn.getNotification();
        if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
        Bundle ex = n.extras;
        Parcelable[] msgs = ex.getParcelableArray(Notification.EXTRA_MESSAGES, Parcelable.class);
        boolean chat = CHAT.contains(sbn.getPackageName()) || Notification.CATEGORY_MESSAGE.equals(n.category) || msgs != null;
        if (!chat || sbn.isOngoing()) return;
        CharSequence convTitle = ex.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE);
        CharSequence title = ex.getCharSequence(Notification.EXTRA_TITLE);
        boolean group = ex.getBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION, convTitle != null);
        String name = String.valueOf(convTitle != null ? convTitle : title != null ? title : "");
        if (name.isEmpty() || name.equals("null")) return;
        // WhatsApp em grupo: "Grupo: Fulano" no título
        if (!group && name.contains(": ") && sbn.getPackageName().startsWith("com.whatsapp")) {
            name = name.substring(0, name.indexOf(": "));
            group = true;
        }
        String key = sbn.getPackageName() + "|" + name;
        Conv cv = convs.get(key);
        if (cv == null) {
            cv = new Conv();
            cv.key = key;
            cv.pkg = sbn.getPackageName();
            cv.title = name;
            convs.put(key, cv);
        }
        cv.group = group;
        int added = 0;
        Person me = ex.getParcelable(Notification.EXTRA_MESSAGING_PERSON, Person.class);
        String myName = me != null && me.getName() != null ? me.getName().toString() : null;
        if (msgs != null) {
            for (Parcelable p : msgs) {
                if (!(p instanceof Bundle)) continue;
                Bundle b = (Bundle) p;
                Msg m = new Msg();
                CharSequence t = b.getCharSequence("text");
                if (t == null) continue;
                m.text = t.toString();
                m.time = b.getLong("time", sbn.getPostTime());
                Person ps = b.getParcelable("sender_person", Person.class);
                CharSequence snd = ps != null ? ps.getName() : b.getCharSequence("sender");
                m.sender = snd != null ? snd.toString() : null;
                m.mine = m.sender == null || (myName != null && myName.equals(m.sender));
                if (m.mine) m.sender = null;
                if (add(cv, m) && !m.mine) added++;
            }
        } else {
            CharSequence t = ex.getCharSequence(Notification.EXTRA_TEXT);
            if (t != null) {
                Msg m = new Msg();
                m.text = t.toString();
                m.time = sbn.getPostTime();
                if (add(cv, m)) added++;
            }
        }
        if (added > 0) cv.unread += added;
        if (!cv.msgs.isEmpty()) cv.last = Math.max(cv.last, cv.msgs.get(cv.msgs.size() - 1).time);
        // Responder e "marcar como lida" ficam disponíveis enquanto a notificação existir
        cv.reply = null;
        cv.markRead = null;
        if (n.actions != null) for (Notification.Action a : n.actions) {
            RemoteInput[] ri = a.getRemoteInputs();
            if (ri != null && ri.length > 0 && cv.reply == null) cv.reply = a;
            else if (a.getSemanticAction() == Notification.Action.SEMANTIC_ACTION_MARK_AS_READ) cv.markRead = a;
            else if (a.title != null && Ui.norm(a.title.toString()).matches(".*(lid|read).*") && cv.markRead == null) cv.markRead = a;
        }
        cv.open = n.contentIntent;
        cv.notifKey = sbn.getKey();
        Icon li = n.getLargeIcon();
        if (li != null) try {
            android.graphics.drawable.Drawable dr = li.loadDrawable(ctx);
            if (dr != null) {
                int s = Ui.dp(48);
                Bitmap bm = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
                dr.setBounds(0, 0, s, s);
                dr.draw(new android.graphics.Canvas(bm));
                cv.avatar = bm;
            }
        } catch (Exception ignored) {
        }
        trim();
        if (persist) {
            save();
            changed();
        }
    }

    private static boolean add(Conv cv, Msg m) {
        for (int i = cv.msgs.size() - 1; i >= 0 && i >= cv.msgs.size() - 60; i--) {
            Msg o = cv.msgs.get(i);
            if (o.time == m.time && o.text.equals(m.text)) return false;
            if (o.text.equals(m.text) && Math.abs(o.time - m.time) < (m.mine && o.mine ? 120_000 : 2000)) {
                if (m.mine && o.mine) o.time = m.time;       // fica com o horário do app
                return false;
            }
        }
        int at = cv.msgs.size();
        while (at > 0 && cv.msgs.get(at - 1).time > m.time) at--;
        cv.msgs.add(at, m);
        while (cv.msgs.size() > 300) cv.msgs.remove(0);
        return true;
    }

    private static void trim() {
        if (convs.size() <= 400) return;
        ArrayList<Conv> l = new ArrayList<>(convs.values());
        l.sort((a, b) -> Long.compare(a.last, b.last));
        for (int i = 0; i < l.size() - 400; i++) convs.remove(l.get(i).key);
    }

    static synchronized void onRemoved(StatusBarNotification sbn, boolean seen) {
        boolean dirty = false;
        for (Conv c : convs.values())
            if (sbn.getKey().equals(c.notifKey)) {
                c.reply = null;
                c.markRead = null;
                c.notifKey = null;
                if (seen && c.unread > 0) { c.unread = 0; dirty = true; }
            }
        if (dirty) save();
        changed();
    }

    // ---------- Ações ----------

    /** Responde pela própria notificação do app. Devolve false se o app não deixa responder agora. */
    static boolean reply(Context ctx, Conv cv, String text) {
        if (cv.reply == null) return false;
        try {
            Intent i = new Intent();
            Bundle res = new Bundle();
            for (RemoteInput ri : cv.reply.getRemoteInputs()) res.putCharSequence(ri.getResultKey(), text);
            RemoteInput.addResultsToIntent(cv.reply.getRemoteInputs(), i, res);
            cv.reply.actionIntent.send(ctx, 0, i);
        } catch (Exception e) {
            return false;
        }
        Msg m = new Msg();
        m.text = text;
        m.time = System.currentTimeMillis();
        m.mine = true;
        synchronized (TreeStore.class) {
            cv.msgs.add(m);
            cv.last = m.time;
            cv.unread = 0;
        }
        save();
        changed();
        return true;
    }

    static void markRead(Context ctx, Conv cv) {
        synchronized (TreeStore.class) { cv.unread = 0; }
        if (cv.markRead != null) try { cv.markRead.actionIntent.send(ctx, 0, new Intent()); } catch (Exception ignored) { }
        save();
        changed();
    }

    static synchronized void delete(Conv cv) {
        convs.remove(cv.key);
        for (Set<String> g : groups.values()) g.remove(cv.key);
        save();
        changed();
    }
}
