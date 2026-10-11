package dev.orbe.ilha;

import android.app.Notification;
import android.app.PendingIntent;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.Icon;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.PlaybackState;
import android.os.SystemClock;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Ponto de encontro: o leitor de notificações (NotifService) atualiza o que
 * está acontecendo aqui, e a ilha (IslandService/Island) mostra.
 */
final class Hub implements Island.Sources {
    static final Hub I = new Hub();
    Island island;

    // Atividades em andamento
    Media media;
    Call call;
    Timer timer;
    Chrono chrono;          // cronômetro, gravação de tela, gravador de voz (tempo contando)
    Torch torch;

    @Override public Island.Activity ongoing() {
        if (call != null && Cfg.on(ctx, Cfg.CALLS)) return call;
        if (chrono != null && chrono.recording && Cfg.on(ctx, Cfg.EV_CHRONO)) return chrono;
        if (timer != null && timer.end > System.currentTimeMillis() && Cfg.on(ctx, Cfg.TIMERS)) return timer;
        if (chrono != null && Cfg.on(ctx, Cfg.EV_CHRONO)) return chrono;
        if (media != null && media.playing() && Cfg.on(ctx, Cfg.MEDIA)) return media;
        if (torch != null && Cfg.on(ctx, Cfg.EV_TORCH)) return torch;
        return null;
    }

    void changed() { if (island != null) island.refresh(); }

    static final int GREEN = 0xFF30D158, ORANGE = 0xFFFF9F0A, RED = 0xFFFF453A, DIM = 0xFF9A9AA0;

    // ======================================================================
    //  Música
    // ======================================================================
    static final class Media implements Island.Activity {
        final MediaController mc;
        String title = "", artist = "";
        Bitmap art;
        int accent = Color.WHITE;
        private Icons.Waves waves, wavesBig;
        private Icons.Icon playBtn;
        private Icons.Bar bar;
        private TextView pos, dur;

        Media(MediaController mc) { this.mc = mc; read(); }

        void read() {
            MediaMetadata m = mc.getMetadata();
            if (m != null) {
                title = s(m.getString(MediaMetadata.METADATA_KEY_TITLE));
                artist = s(m.getString(MediaMetadata.METADATA_KEY_ARTIST));
                if (artist.isEmpty()) artist = s(m.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST));
                Bitmap a = m.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
                if (a == null) a = m.getBitmap(MediaMetadata.METADATA_KEY_ART);
                if (a == null) a = m.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON);
                if (a != art) { art = a; accent = Icons.accentOf(a); }
            }
            boolean p = playing();
            if (waves != null) { waves.setPlaying(p); waves.setColor(accent); }
            if (wavesBig != null) { wavesBig.setPlaying(p); wavesBig.setColor(accent); }
            if (playBtn != null) playBtn.set(p ? Icons.PAUSE : Icons.PLAY);
        }

        boolean playing() {
            PlaybackState st = mc.getPlaybackState();
            return st != null && st.getState() == PlaybackState.STATE_PLAYING;
        }

        long position() {
            PlaybackState st = mc.getPlaybackState();
            if (st == null) return 0;
            long p = st.getPosition();
            if (st.getState() == PlaybackState.STATE_PLAYING) {
                p += (long) ((SystemClock.elapsedRealtime() - st.getLastPositionUpdateTime()) * st.getPlaybackSpeed());
            }
            return p;
        }

        long duration() {
            MediaMetadata m = mc.getMetadata();
            return m == null ? 0 : m.getLong(MediaMetadata.METADATA_KEY_DURATION);
        }

        @Override public View compactLeft(Island is) {
            return artView(is, 22, 7);
        }

        @Override public View compactRight(Island is) {
            waves = new Icons.Waves(is.dp == 0 ? null : ctx(is), accent);
            waves.setPlaying(playing());
            waves.setLayoutParams(new LinearLayout.LayoutParams(is.px(24), is.px(18)));
            return waves;
        }

        @Override public int expandedHeightDp() { return 184; }

        @Override public View expanded(Island is) {
            Context c = ctx(is);
            LinearLayout col = new LinearLayout(c);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setPadding(is.px(22), is.px(20), is.px(22), is.px(14));

            LinearLayout top = new LinearLayout(c);
            top.setGravity(Gravity.CENTER_VERTICAL);
            top.addView(artView(is, 58, 14));
            LinearLayout txt = new LinearLayout(c);
            txt.setOrientation(LinearLayout.VERTICAL);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
            tl.leftMargin = is.px(14);
            txt.addView(is.text(title, 16, Color.WHITE, true, 1));
            TextView ar = is.text(artist, 14, DIM, false, 1);
            ar.setPadding(0, is.px(4), 0, 0);
            txt.addView(ar);
            top.addView(txt, tl);
            wavesBig = new Icons.Waves(c, accent);
            wavesBig.setPlaying(playing());
            top.addView(wavesBig, new LinearLayout.LayoutParams(is.px(30), is.px(24)));
            col.addView(top);

            // progresso
            bar = new Icons.Bar(c);
            LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, is.px(5));
            bl.topMargin = is.px(18);
            col.addView(bar, bl);
            LinearLayout times = new LinearLayout(c);
            pos = is.text("", 11.5f, DIM, false, 1);
            dur = is.text("", 11.5f, DIM, false, 1);
            times.addView(pos, new LinearLayout.LayoutParams(0, -2, 1f));
            times.addView(dur);
            times.setPadding(0, is.px(6), 0, 0);
            col.addView(times);

            // controles
            LinearLayout ctl = new LinearLayout(c);
            ctl.setGravity(Gravity.CENTER);
            Icons.Icon prev = button(is, Icons.PREV, 34, () -> mc.getTransportControls().skipToPrevious());
            playBtn = button(is, playing() ? Icons.PAUSE : Icons.PLAY, 40, () -> {
                if (playing()) mc.getTransportControls().pause(); else mc.getTransportControls().play();
            });
            Icons.Icon next = button(is, Icons.NEXT, 34, () -> mc.getTransportControls().skipToNext());
            ctl.addView(prev);
            ctl.addView(space(c, is.px(42)));
            ctl.addView(playBtn);
            ctl.addView(space(c, is.px(42)));
            ctl.addView(next);
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, 0, 1f);
            col.addView(ctl, cl);
            tick();
            return col;
        }

        @Override public void tick() {
            if (bar == null) return;
            long d = duration(), p = position();
            bar.set(d > 0 ? (float) p / d : 0);
            if (pos != null) pos.setText(Util.clock(p));
            if (dur != null) dur.setText(d > 0 ? "-" + Util.clock(d - p) : "");
        }

        @Override public void open() {
            PendingIntent pi = mc.getSessionActivity();
            if (pi != null) try { pi.send(null, 0, null, null, null, null, Util.bal()); } catch (Exception ignored) { }
        }

        private View artView(Island is, int sizeDp, int radiusDp) {
            ImageView iv = new ImageView(ctx(is));
            iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
            if (art != null) iv.setImageBitmap(art);
            else {
                GradientDrawable g = new GradientDrawable();
                g.setColor(0xFF2C2C2E);
                iv.setBackground(g);
            }
            is.roundClip(iv, radiusDp * is.dp);
            iv.setLayoutParams(new LinearLayout.LayoutParams(is.px(sizeDp), is.px(sizeDp)));
            return iv;
        }
    }

    // ======================================================================
    //  Chamada
    // ======================================================================
    static final class Call implements Island.Activity {
        String name = "", status = "";
        long since;                   // início da chamada (0 = tocando)
        Bitmap avatar;
        PendingIntent open;
        private TextView timeSmall, timeBig;

        void from(Notification n) {
            CharSequence t = n.extras.getCharSequence(Notification.EXTRA_TITLE);
            CharSequence x = n.extras.getCharSequence(Notification.EXTRA_TEXT);
            name = t == null ? "" : t.toString();
            status = x == null ? "" : x.toString();
            since = n.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER) ? n.when : 0;
            open = n.contentIntent != null ? n.contentIntent : n.fullScreenIntent;
            avatar = largeIcon(n);
        }

        String clock() {
            return since > 0 ? Util.clock(System.currentTimeMillis() - since) : "Chamada";
        }

        @Override public View compactLeft(Island is) {
            Icons.Icon i = new Icons.Icon(ctx(is), Icons.PHONE, GREEN);
            i.setLayoutParams(new LinearLayout.LayoutParams(is.px(20), is.px(20)));
            return i;
        }

        @Override public View compactRight(Island is) {
            timeSmall = is.text(clock(), 14, GREEN, true, 1);
            return timeSmall;
        }

        @Override public int expandedHeightDp() { return 132; }

        @Override public View expanded(Island is) {
            Context c = ctx(is);
            LinearLayout row = new LinearLayout(c);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(is.px(20), 0, is.px(20), 0);
            row.addView(avatarView(is, avatar, name, 56));
            LinearLayout txt = new LinearLayout(c);
            txt.setOrientation(LinearLayout.VERTICAL);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
            tl.leftMargin = is.px(14);
            txt.addView(is.text(name.isEmpty() ? "Chamada" : name, 18, Color.WHITE, true, 1));
            timeBig = is.text(since > 0 ? "Em ligação · " + clock() : (status.isEmpty() ? "Recebendo chamada" : status), 14, GREEN, false, 1);
            timeBig.setPadding(0, is.px(5), 0, 0);
            txt.addView(timeBig);
            row.addView(txt, tl);
            row.addView(pill(is, "Abrir", GREEN, this::open));
            return row;
        }

        @Override public void tick() {
            if (timeSmall != null) timeSmall.setText(clock());
            if (timeBig != null && since > 0) timeBig.setText("Em ligação · " + clock());
        }

        @Override public void open() {
            if (open != null) try { open.send(null, 0, null, null, null, null, Util.bal()); } catch (Exception ignored) { }
        }
    }

    // ======================================================================
    //  Timer (app Relógio)
    // ======================================================================
    static final class Timer implements Island.Activity {
        long end;
        String label = "Timer";
        PendingIntent open;
        private TextView small, big;

        String left() { return Util.clock(end - System.currentTimeMillis() + 999); }

        @Override public View compactLeft(Island is) {
            Icons.Icon i = new Icons.Icon(ctx(is), Icons.TIMER, ORANGE);
            i.setLayoutParams(new LinearLayout.LayoutParams(is.px(20), is.px(20)));
            return i;
        }

        @Override public View compactRight(Island is) {
            small = is.text(left(), 14, ORANGE, true, 1);
            return small;
        }

        @Override public int expandedHeightDp() { return 132; }

        @Override public View expanded(Island is) {
            Context c = ctx(is);
            LinearLayout row = new LinearLayout(c);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(is.px(22), 0, is.px(20), 0);
            Icons.Icon i = new Icons.Icon(c, Icons.TIMER, ORANGE);
            row.addView(i, new LinearLayout.LayoutParams(is.px(40), is.px(40)));
            LinearLayout txt = new LinearLayout(c);
            txt.setOrientation(LinearLayout.VERTICAL);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
            tl.leftMargin = is.px(14);
            txt.addView(is.text(label, 14, DIM, false, 1));
            big = is.text(left(), 38, ORANGE, false, 1);
            big.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
            txt.addView(big);
            row.addView(txt, tl);
            row.addView(pill(is, "Abrir", ORANGE, this::open));
            return row;
        }

        @Override public void tick() {
            if (small != null) small.setText(left());
            if (big != null) big.setText(left());
            if (end <= System.currentTimeMillis()) I.changed();
        }

        @Override public void open() {
            if (open != null) try { open.send(null, 0, null, null, null, null, Util.bal()); } catch (Exception ignored) { }
        }
    }

    // ======================================================================
    //  Tempo contando (cronômetro, gravação de tela, gravador de voz)
    // ======================================================================
    static final class Chrono implements Island.Activity {
        long base;              // System.currentTimeMillis() do início
        boolean recording;      // gravação: vermelho e prioridade maior
        boolean screen;         // gravação de tela (senão: voz)
        String label = "Cronômetro";
        PendingIntent open;
        private TextView small, big;

        int color() { return recording ? RED : ORANGE; }
        int icon() { return recording ? (screen ? Icons.REC : Icons.MIC) : Icons.STOPWATCH; }
        String elapsed() { return Util.clock(System.currentTimeMillis() - base); }

        @Override public View compactLeft(Island is) {
            Icons.Icon i = new Icons.Icon(ctx(is), icon(), color());
            i.setLayoutParams(new LinearLayout.LayoutParams(is.px(20), is.px(20)));
            if (recording) {                                   // ponto vermelho pulsando
                android.animation.ObjectAnimator a = android.animation.ObjectAnimator.ofFloat(i, "alpha", 1f, 0.35f);
                a.setDuration(700);
                a.setRepeatMode(android.animation.ValueAnimator.REVERSE);
                a.setRepeatCount(android.animation.ValueAnimator.INFINITE);
                a.start();
            }
            return i;
        }

        @Override public View compactRight(Island is) {
            small = is.text(elapsed(), 14, color(), true, 1);
            return small;
        }

        @Override public int expandedHeightDp() { return 132; }

        @Override public View expanded(Island is) {
            Context c = ctx(is);
            LinearLayout row = new LinearLayout(c);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(is.px(22), 0, is.px(20), 0);
            row.addView(new Icons.Icon(c, icon(), color()), new LinearLayout.LayoutParams(is.px(40), is.px(40)));
            LinearLayout txt = new LinearLayout(c);
            txt.setOrientation(LinearLayout.VERTICAL);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
            tl.leftMargin = is.px(14);
            txt.addView(is.text(label, 14, DIM, false, 1));
            big = is.text(elapsed(), 38, color(), false, 1);
            big.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
            txt.addView(big);
            row.addView(txt, tl);
            row.addView(pill(is, "Abrir", color(), this::open));
            return row;
        }

        @Override public void tick() {
            if (small != null) small.setText(elapsed());
            if (big != null) big.setText(elapsed());
        }

        @Override public void open() {
            if (open != null) try { open.send(null, 0, null, null, null, null, Util.bal()); } catch (Exception ignored) { }
        }
    }

    // ======================================================================
    //  Lanterna ligada
    // ======================================================================
    static final class Torch implements Island.Activity {
        static final int YELLOW = 0xFFFFD60A;
        String cameraId;

        @Override public View compactLeft(Island is) {
            Icons.Icon i = new Icons.Icon(ctx(is), Icons.TORCH, YELLOW);
            i.setLayoutParams(new LinearLayout.LayoutParams(is.px(20), is.px(20)));
            return i;
        }

        @Override public View compactRight(Island is) {
            return is.text(is.compactW() >= 200 ? "Lanterna" : "Ligada", 13, YELLOW, true, 1);
        }

        @Override public int expandedHeightDp() { return 112; }

        @Override public View expanded(Island is) {
            Context c = ctx(is);
            LinearLayout row = new LinearLayout(c);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(is.px(22), 0, is.px(20), 0);
            row.addView(new Icons.Icon(c, Icons.TORCH, YELLOW), new LinearLayout.LayoutParams(is.px(40), is.px(40)));
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1f);
            tl.leftMargin = is.px(14);
            row.addView(is.text("Lanterna ligada", 18, Color.WHITE, true, 1), tl);
            row.addView(pill(is, "Desligar", YELLOW, this::open));
            return row;
        }

        /** Tocar: desliga a lanterna. */
        @Override public void open() {
            try {
                android.hardware.camera2.CameraManager cm = I.ctx.getSystemService(android.hardware.camera2.CameraManager.class);
                if (cameraId != null) cm.setTorchMode(cameraId, false);
            } catch (Exception ignored) { }
        }
    }

    // ======================================================================
    //  Peças comuns
    // ======================================================================
    static Context ctx(Island is) { return I.ctx; }
    Context ctx;

    static String s(CharSequence c) { return c == null ? "" : c.toString(); }

    static Bitmap largeIcon(Notification n) {
        try {
            Icon ic = n.getLargeIcon();
            if (ic == null) return null;
            Drawable d = ic.loadDrawable(I.ctx);
            if (d == null) return null;
            Bitmap b = Bitmap.createBitmap(Math.max(1, d.getIntrinsicWidth()), Math.max(1, d.getIntrinsicHeight()), Bitmap.Config.ARGB_8888);
            android.graphics.Canvas cv = new android.graphics.Canvas(b);
            d.setBounds(0, 0, cv.getWidth(), cv.getHeight());
            d.draw(cv);
            return b;
        } catch (Throwable t) {
            return null;
        }
    }

    static View avatarView(Island is, Bitmap b, String name, int sizeDp) {
        Context c = ctx(is);
        if (b != null) {
            ImageView iv = new ImageView(c);
            iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
            iv.setImageBitmap(b);
            is.roundClip(iv, sizeDp * is.dp / 2);
            iv.setLayoutParams(new LinearLayout.LayoutParams(is.px(sizeDp), is.px(sizeDp)));
            return iv;
        }
        TextView t = is.text(name.isEmpty() ? "?" : name.substring(0, 1).toUpperCase(), sizeDp * 0.42f, Color.WHITE, true, 1);
        t.setGravity(Gravity.CENTER);
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setColor(0xFF2C6E49);
        t.setBackground(g);
        t.setLayoutParams(new LinearLayout.LayoutParams(is.px(sizeDp), is.px(sizeDp)));
        return t;
    }

    static View pill(Island is, String label, int color, Runnable r) {
        TextView t = is.text(label, 14, Color.BLACK, true, 1);
        t.setGravity(Gravity.CENTER);
        t.setPadding(is.px(16), is.px(10), is.px(16), is.px(10));
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(is.px(20));
        t.setBackground(g);
        t.setOnClickListener(v -> r.run());
        return t;
    }

    static Icons.Icon button(Island is, int kind, int sizeDp, Runnable r) {
        Icons.Icon i = new Icons.Icon(ctx(is), kind, Color.WHITE);
        i.setLayoutParams(new LinearLayout.LayoutParams(is.px(sizeDp), is.px(sizeDp)));
        i.setOnClickListener(v -> {
            v.animate().scaleX(.82f).scaleY(.82f).setDuration(90).withEndAction(() ->
                    v.animate().scaleX(1f).scaleY(1f).setDuration(260).setInterpolator(new Island.Spring(0.45, 14)).start()).start();
            r.run();
        });
        return i;
    }

    static View space(Context c, int w) {
        View v = new View(c);
        v.setLayoutParams(new LinearLayout.LayoutParams(w, 1));
        return v;
    }
}
