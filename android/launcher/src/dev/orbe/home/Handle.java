package dev.orbe.home;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;

/** Alça no canto do widget (modo de edição): arraste para mudar o tamanho. */
final class Handle extends View {
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Handle(Context c) {
        super(c);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setStrokeWidth(Ui.dp(4));
        p.setColor(0xFFFFFFFF);
        p.setShadowLayer(Ui.dp(3), 0, Ui.dp(1), 0x80000000);
        setLayerType(LAYER_TYPE_SOFTWARE, null);
    }

    @Override protected void onDraw(Canvas c) {
        float s = Math.min(getWidth(), getHeight()), m = Ui.dp(6);
        RectF r = new RectF(m - s, m - s, s - m, s - m);   // quarto de círculo no canto de baixo à direita
        c.drawArc(r, 0, 90, false, p);
    }
}
