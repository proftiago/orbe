package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.widget.LinearLayout;
import android.widget.TextView;

// Barra de baixo flutuante, em pílula (como a do Pulsr): solta das bordas, com uma pílula
// mais clara embaixo da aba atual que desliza junto com o dedo.
class Abas extends LinearLayout {
    float pos;
    android.widget.LinearLayout[] itens;   // cada aba: ícone + nome
    final Paint fundo = new Paint(Paint.ANTI_ALIAS_FLAG), borda = new Paint(Paint.ANTI_ALIAS_FLAG), marca = new Paint(Paint.ANTI_ALIAS_FLAG);
    final RectF r = new RectF();
    final float dp;

    Abas(Context c) {
        super(c);
        dp = getResources().getDisplayMetrics().density;
        setWillNotDraw(false);
        fundo.setColor(0xF2151B20);
        borda.setStyle(Paint.Style.STROKE);
        borda.setStrokeWidth(Math.max(1, 0.8f * dp));
        borda.setColor(0x24FFFFFF);
        marca.setColor(0x1CFFFFFF);
        // fundo da pílula como drawable (desenhado sempre antes dos filhos, opaco)
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setColor(0xFF151B20);
        g.setCornerRadius(999 * dp);
        g.setStroke(Math.max(1, Math.round(0.8f * dp)), 0x24FFFFFF);
        setBackground(g);
        setOutlineProvider(new android.view.ViewOutlineProvider() {
            public void getOutline(android.view.View v, android.graphics.Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), v.getHeight() / 2f); o.setAlpha(0.7f); }
        });
    }

    void posicionar(float p) { pos = p; pintarItens(); }
    void irPara(float p) { pos = p; pintarItens(); }
    void arrastar(float p) { pos = p; pintarItens(); }

    void pintarItens() {
        if (itens == null) return;
        for (int i = 0; i < itens.length; i++) {
            float perto = Math.max(0, 1 - Math.abs(i - pos));
            int cor = Health.misturar(Tema.texto3, Tema.texto, perto);
            ((android.widget.ImageView) itens[i].getChildAt(0)).setImageTintList(android.content.res.ColorStateList.valueOf(cor));
            ((TextView) itens[i].getChildAt(1)).setTextColor(cor);
        }
        invalidate();
    }

    @Override protected void onDraw(Canvas c) {
        float h = getHeight(), w = getWidth(), raio = h / 2f;
        r.set(0, 0, w, h);
        if (itens != null && itens.length > 0) {
            float larg = (w - getPaddingLeft() - getPaddingRight()) / itens.length, m = 4 * dp;
            float x = getPaddingLeft() + Math.max(0, Math.min(itens.length - 1, pos)) * larg;
            r.set(x + m, m, x + larg - m, h - m);
            c.drawRoundRect(r, raio - m, raio - m, marca);
        }
        super.onDraw(c);
    }
}
