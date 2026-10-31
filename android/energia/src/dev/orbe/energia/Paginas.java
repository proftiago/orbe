package dev.orbe.energia;

import android.animation.ValueAnimator;
import android.content.Context;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;

// Páginas lado a lado que acompanham o dedo: ao arrastar, a página atual sai
// e a próxima entra junto, já com o conteúdo dela. Ao soltar, assenta na mais
// perto (ou na seguinte, se o gesto foi rápido). Nas pontas, o arrasto pesa.
class Paginas extends FrameLayout {
    interface Ouvinte {
        void posicao(float pos);      // 0 = 1ª página, 1 = 2ª, valores no meio durante o arrasto
        void mudou(int pagina);
    }

    Ouvinte ouvinte;
    int atual;
    float pos;                        // posição contínua
    float x0, y0, posInicio;
    boolean arrastando;
    VelocityTracker vel;
    ValueAnimator anim;
    final int folga;

    Paginas(Context c) {
        super(c);
        folga = ViewConfiguration.get(c).getScaledTouchSlop();
    }

    @Override
    protected void onLayout(boolean mudou, int l, int t, int r, int b) {
        super.onLayout(mudou, l, t, r, b);
        posicionar(pos);
    }

    void posicionar(float p) {
        pos = p;
        float w = getWidth();
        for (int i = 0; i < getChildCount(); i++) {
            View v = getChildAt(i);
            float dist = i - p;
            v.setTranslationX(dist * w);
            // leve profundidade: a página que sai encolhe e apaga um pouco
            float k = Math.min(1, Math.abs(dist));
            v.setAlpha(1 - 0.45f * k);
            v.setScaleX(1 - 0.04f * k);
            v.setScaleY(1 - 0.04f * k);
            v.setVisibility(Math.abs(dist) >= 1 ? INVISIBLE : VISIBLE);
        }
        if (ouvinte != null) ouvinte.posicao(p);
    }

    void irPara(int p, boolean animar) {
        p = Math.max(0, Math.min(getChildCount() - 1, p));
        if (anim != null) anim.cancel();
        boolean trocou = p != atual;
        atual = p;
        if (!animar || getWidth() == 0) {
            posicionar(p);
        } else {
            anim = ValueAnimator.ofFloat(pos, p);
            anim.setDuration((long) (220 + 160 * Math.min(1, Math.abs(pos - p))));
            anim.setInterpolator(new DecelerateInterpolator(2f));
            anim.addUpdateListener(a -> posicionar((float) a.getAnimatedValue()));
            anim.start();
        }
        if (trocou && ouvinte != null) ouvinte.mudou(p);
    }

    @Override
    public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                x0 = e.getX(); y0 = e.getY();
                arrastando = false;
                if (anim != null && anim.isRunning()) { anim.cancel(); arrastando = true; posInicio = pos; return true; }
                posInicio = pos;
                vel = VelocityTracker.obtain();
                vel.addMovement(e);
                return false;
            case MotionEvent.ACTION_MOVE:
                if (vel != null) vel.addMovement(e);
                float dx = e.getX() - x0, dy = e.getY() - y0;
                if (!arrastando && Math.abs(dx) > folga && Math.abs(dx) > Math.abs(dy) * 1.3f) {
                    arrastando = true;
                    x0 = e.getX();
                    getParent().requestDisallowInterceptTouchEvent(true);
                }
                return arrastando;
        }
        return arrastando;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        if (vel == null) vel = VelocityTracker.obtain();
        vel.addMovement(e);
        float w = Math.max(1, getWidth());
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_MOVE:
                if (!arrastando) return true;
                float p = posInicio - (e.getX() - x0) / w;
                float max = getChildCount() - 1;
                if (p < 0) p = p / 3;                    // resistência nas pontas
                else if (p > max) p = max + (p - max) / 3;
                posicionar(p);
                return true;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                vel.computeCurrentVelocity(1000);
                float vx = vel.getXVelocity();
                vel.recycle();
                vel = null;
                if (arrastando) posicionar(posInicio - (e.getX() - x0) / w);
                arrastando = false;
                // passou de 30% da tela, ou soltou num movimento rápido: vai para a vizinha
                float delta = pos - atual, minVel = 300 * getResources().getDisplayMetrics().density;
                int alvo = atual;
                if (Math.abs(delta) > 1) alvo = Math.round(pos);
                else if (delta > 0.3f || (vx < -minVel && delta > 0.04f)) alvo = atual + 1;
                else if (delta < -0.3f || (vx > minVel && delta < -0.04f)) alvo = atual - 1;
                irPara(alvo, true);
                return true;
        }
        return true;
    }
}
