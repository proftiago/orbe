package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.widget.LinearLayout;
import android.widget.TextView;

// Menu de baixo plano: de ponta a ponta, com um fio em cima; a aba atual fica clara e as outras, apagadas.
class Abas extends LinearLayout {
    float pos;
    android.widget.LinearLayout[] itens;   // cada aba: ícone + nome
    final Paint fio = new Paint();

    Abas(Context c) {
        super(c);
        setBackgroundColor(0xFF12171B);
        setWillNotDraw(false);
        fio.setColor(0x1FFFFFFF);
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
    }

    @Override protected void onDraw(Canvas c) {
        super.onDraw(c);
        c.drawRect(0, 0, getWidth(), Math.max(1, getResources().getDisplayMetrics().density * 0.5f), fio);
    }
}
