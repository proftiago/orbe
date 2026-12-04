package dev.orbe.modulos;

import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import java.util.HashMap;
import java.util.Map;

/**
 * Ícones vetoriais desenhados em código (grade 24×24, traço arredondado), no lugar dos
 * caracteres de texto (⋯ ✕ ↻) da v0.3. Mini-linguagem de caminho: M L H V C Q Z (absolutos),
 * "O cx cy r" círculo com traço, "o cx cy r" círculo preenchido, "R l t r b raio" retângulo arredondado.
 */
final class Ic extends Drawable {
    static final Map<String, String> P = new HashMap<>();
    static {
        P.put("back", "M15 5 L8 12 L15 19");
        P.put("forward", "M9 5 L16 12 L9 19");
        P.put("share", "M12 3.5 L12 14.5 M8 7.5 L12 3.5 L16 7.5 M8.5 10.5 L7 10.5 C5.9 10.5 5 11.4 5 12.5 L5 19 C5 20.1 5.9 21 7 21 L17 21 C18.1 21 19 20.1 19 19 L19 12.5 C19 11.4 18.1 10.5 17 10.5 L15.5 10.5");
        P.put("dots", "o 5.5 12 1.7 o 12 12 1.7 o 18.5 12 1.7");
        P.put("plus", "M12 5 L12 19 M5 12 L19 12");
        P.put("close", "M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5");
        P.put("reload", "M19.5 12 C19.5 16.1 16.1 19.5 12 19.5 C7.9 19.5 4.5 16.1 4.5 12 C4.5 7.9 7.9 4.5 12 4.5 C14.6 4.5 16.9 5.8 18.2 7.8 M18.6 3.6 L18.6 8.2 L14 8.2");
        P.put("lock", "R 6 10.5 18 20 2.5 M8.5 10.5 L8.5 8 C8.5 6 10 4.5 12 4.5 C14 4.5 15.5 6 15.5 8 L15.5 10.5");
        P.put("search", "O 10.5 10.5 6 M15 15 L20 20");
        P.put("star", "M12 3.8 L14.5 8.9 L20.1 9.7 L16 13.6 L17 19.2 L12 16.5 L7 19.2 L8 13.6 L3.9 9.7 L9.5 8.9 Z");
        P.put("copy", "R 8.5 8.5 19.5 19.5 2.5 M15.5 5.5 C15.5 4.9 15.1 4.5 14.5 4.5 L6.5 4.5 C5.4 4.5 4.5 5.4 4.5 6.5 L4.5 14.5 C4.5 15.1 4.9 15.5 5.5 15.5");
        P.put("desktop", "R 3 4.5 21 15.5 2 M9 20 L15 20 M12 15.5 L12 20");
        P.put("phone", "R 7 3 17 21 2.5 M10.5 18 L13.5 18");
        P.put("shield", "M12 3 L19 6 L19 11.5 C19 16 16 19.5 12 21 C8 19.5 5 16 5 11.5 L5 6 Z M9 12 L11.2 14.2 L15.2 10");
        P.put("sync", "M4.5 9.5 C5.6 6.4 8.5 4.5 12 4.5 C14.8 4.5 17.2 5.9 18.6 8 M18.8 4 L18.8 8.3 L14.5 8.3 M19.5 14.5 C18.4 17.6 15.5 19.5 12 19.5 C9.2 19.5 6.8 18.1 5.4 16 M5.2 20 L5.2 15.7 L9.5 15.7");
        P.put("sliders", "M4 7 L6.8 7 M11.2 7 L20 7 O 9 7 2.2 M4 17 L12.8 17 M17.2 17 L20 17 O 15 17 2.2");
        P.put("sparkle", "M12 3.5 C12.7 8.2 15.8 11.3 20.5 12 C15.8 12.7 12.7 15.8 12 20.5 C11.3 15.8 8.2 12.7 3.5 12 C8.2 11.3 11.3 8.2 12 3.5 Z");
        P.put("sun", "O 12 12 3.8 M12 2.8 L12 4.6 M12 19.4 L12 21.2 M2.8 12 L4.6 12 M19.4 12 L21.2 12 M5.5 5.5 L6.8 6.8 M17.2 17.2 L18.5 18.5 M5.5 18.5 L6.8 17.2 M17.2 6.8 L18.5 5.5");
        P.put("eye", "M2.5 12 C5 7.3 8.3 5 12 5 C15.7 5 19 7.3 21.5 12 C19 16.7 15.7 19 12 19 C8.3 19 5 16.7 2.5 12 Z O 12 12 3.2");
        P.put("download", "M12 4 L12 15 M7.2 10.4 L12 15.2 L16.8 10.4 M5 20 L19 20");
        P.put("clock", "O 12 12 8.5 M12 7.5 L12 12 L15.2 14");
        P.put("globe", "O 12 12 8.5 M3.5 12 L20.5 12 M12 3.5 C9.6 6 8.5 9 8.5 12 C8.5 15 9.6 18 12 20.5 C14.4 18 15.5 15 15.5 12 C15.5 9 14.4 6 12 3.5");
        P.put("laptop", "R 5 5 19 15.5 1.8 M2.5 19 L21.5 19");
        P.put("pencil", "M4.5 19.5 L5.2 15.8 L16 5 C16.8 4.2 18 4.2 18.8 5 L19 5.2 C19.8 6 19.8 7.2 19 8 L8.2 18.8 Z M14.2 6.8 L17.2 9.8");
        P.put("palette", "M12 3.5 C7.3 3.5 3.5 7.3 3.5 12 C3.5 16.7 7.3 20.5 12 20.5 C13.1 20.5 13.6 19.7 13.6 19 C13.6 18 12.8 17.6 12.8 16.6 C12.8 15.7 13.5 15 14.4 15 L16.4 15 C18.7 15 20.5 13.2 20.5 10.9 C20.5 6.8 16.7 3.5 12 3.5 Z o 7.8 11.5 1.2 o 10 7.8 1.2 o 14.5 7.8 1.2");
        P.put("trash", "M4.5 7 L19.5 7 M9.5 7 L9.5 4.8 L14.5 4.8 L14.5 7 M6.5 7 L7.4 19.2 C7.5 19.7 7.9 20 8.4 20 L15.6 20 C16.1 20 16.5 19.7 16.6 19.2 L17.5 7");
        P.put("grid", "R 4 4 10.5 10.5 2.2 R 13.5 4 20 10.5 2.2 R 4 13.5 10.5 20 2.2 R 13.5 13.5 20 20 2.2");
        P.put("open", "M7.5 16.5 L16.5 7.5 M9.5 7.5 L16.5 7.5 L16.5 14.5");
        P.put("tabjump", "M4 12 L15.5 12 M11.5 7.5 L16 12 L11.5 16.5 M20 5 L20 19");
        P.put("image", "R 3.5 4.5 20.5 19.5 2.5 o 9 9.5 1.6 M4 17 L9 12.5 L13 16 L16 13.5 L20 17");
        P.put("arrowup", "M12 19 L12 5 M6.5 10.5 L12 5 L17.5 10.5");
        P.put("cloud", "M7 18.5 C4.8 18.5 3 16.8 3 14.6 C3 12.6 4.5 11 6.5 10.8 C7.1 7.9 9.4 5.8 12.3 5.8 C15.3 5.8 17.8 8.1 18 11 C19.8 11.3 21 12.8 21 14.7 C21 16.8 19.3 18.5 17.2 18.5 Z");
        P.put("home", "M4 10.5 L12 4 L20 10.5 L20 19 C20 19.6 19.6 20 19 20 L15 20 L15 14.5 L9 14.5 L9 20 L5 20 C4.4 20 4 19.6 4 19 Z");
        P.put("heart", "M12 19.5 C12 19.5 3.5 14.6 3.5 9 C3.5 6.5 5.4 4.5 7.9 4.5 C9.6 4.5 11.1 5.5 12 6.9 C12.9 5.5 14.4 4.5 16.1 4.5 C18.6 4.5 20.5 6.5 20.5 9 C20.5 14.6 12 19.5 12 19.5 Z");
        P.put("box", "M12 3 L20 7.5 L20 16.5 L12 21 L4 16.5 L4 7.5 Z M4 7.5 L12 12 L20 7.5 M12 12 L12 21");
        P.put("check", "M5 12.5 L10 17.5 L19 7");
        P.put("bolt", "M13 3 L5 13.5 L11.5 13.5 L10.5 21 L19 10.5 L12.5 10.5 Z");
        P.put("battery", "R 3.5 7.5 18.5 16.5 2.2 M20.5 10.5 L20.5 13.5 M7 10.5 L7 13.5 M10 10.5 L10 13.5");
        P.put("speaker", "M4 9.5 L8 9.5 L13 5 L13 19 L8 14.5 L4 14.5 Z M16.5 9 C17.5 10.5 17.5 13.5 16.5 15 M19 6.5 C21.2 9.5 21.2 14.5 19 17.5");
        P.put("wifi", "M2.8 9.2 C8 4.6 16 4.6 21.2 9.2 M5.8 12.6 C9.3 9.6 14.7 9.6 18.2 12.6 M8.9 16 C10.7 14.6 13.3 14.6 15.1 16 o 12 19 1.3");
        P.put("cpu", "R 6 6 18 18 2 R 9.5 9.5 14.5 14.5 1 M9 3.5 L9 6 M15 3.5 L15 6 M9 18 L9 20.5 M15 18 L15 20.5 M3.5 9 L6 9 M3.5 15 L6 15 M18 9 L20.5 9 M18 15 L20.5 15");
        P.put("wrench", "M14.5 5.5 C16.2 3.8 19 3.9 20.4 5.6 L17 9 L15 9 L15 7 L18.4 3.6 M14.5 5.5 C13.4 6.8 13.2 8.6 13.9 10.1 L4.6 19.4 C4 20 4 21 4.6 21.4 C5.2 22 6 22 6.6 21.4 L15.9 12.1 C17.4 12.8 19.2 12.6 20.5 11.5");
        P.put("chevdown", "M6 9.5 L12 15.5 L18 9.5");
    }

    final Path path = new Path();
    final Path fillPath = new Path();
    final Paint pen = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    final Path scaled = new Path(), scaledFill = new Path();
    final Matrix mx = new Matrix();
    final float stroke;
    int size = -1;   // tamanho próprio (px): ImageView com ScaleType.CENTER desenha nesse tamanho
    @Override public int getIntrinsicWidth() { return size; }
    @Override public int getIntrinsicHeight() { return size; }

    Ic(String name, int color) { this(name, color, 1.75f, false); }
    Ic(String name, int color, float stroke, boolean solid) {
        this.stroke = stroke;
        parse(P.containsKey(name) ? P.get(name) : P.get("globe"));
        pen.setStyle(solid ? Paint.Style.FILL_AND_STROKE : Paint.Style.STROKE);
        pen.setStrokeCap(Paint.Cap.ROUND); pen.setStrokeJoin(Paint.Join.ROUND);
        pen.setColor(color);
        fill.setStyle(Paint.Style.FILL); fill.setColor(color);
    }
    Ic color(int c) { pen.setColor(c); fill.setColor(c); invalidateSelf(); return this; }

    void parse(String d) {
        String[] t = d.replaceAll("([MLHVCQZORo])", " $1 ").trim().split("\\s+");
        int i = 0; float x = 0, y = 0;
        while (i < t.length) {
            String c = t[i++];
            switch (c) {
                case "M": x = f(t[i++]); y = f(t[i++]); path.moveTo(x, y); break;
                case "L": x = f(t[i++]); y = f(t[i++]); path.lineTo(x, y); break;
                case "H": x = f(t[i++]); path.lineTo(x, y); break;
                case "V": y = f(t[i++]); path.lineTo(x, y); break;
                case "C": { float a = f(t[i++]), b = f(t[i++]), cc = f(t[i++]), dd = f(t[i++]); x = f(t[i++]); y = f(t[i++]); path.cubicTo(a, b, cc, dd, x, y); break; }
                case "Q": { float a = f(t[i++]), b = f(t[i++]); x = f(t[i++]); y = f(t[i++]); path.quadTo(a, b, x, y); break; }
                case "Z": path.close(); break;
                case "O": path.addCircle(f(t[i++]), f(t[i++]), f(t[i++]), Path.Direction.CW); break;
                case "o": fillPath.addCircle(f(t[i++]), f(t[i++]), f(t[i++]), Path.Direction.CW); break;
                case "R": { float l = f(t[i++]), tp = f(t[i++]), r = f(t[i++]), b = f(t[i++]), rad = f(t[i++]); path.addRoundRect(new RectF(l, tp, r, b), rad, rad, Path.Direction.CW); break; }
                default: break;
            }
        }
    }
    static float f(String s) { return Float.parseFloat(s); }

    @Override protected void onBoundsChange(android.graphics.Rect b) {
        float k = Math.min(b.width(), b.height()) / 24f;
        mx.setScale(k, k);
        mx.postTranslate(b.left + (b.width() - 24 * k) / 2, b.top + (b.height() - 24 * k) / 2);
        path.transform(mx, scaled);
        fillPath.transform(mx, scaledFill);
        pen.setStrokeWidth(stroke * k);
    }
    @Override public void draw(Canvas c) { c.drawPath(scaled, pen); c.drawPath(scaledFill, fill); }
    @Override public void setAlpha(int a) { pen.setAlpha(a); fill.setAlpha(a); }
    @Override public void setColorFilter(ColorFilter cf) { pen.setColorFilter(cf); fill.setColorFilter(cf); }
    @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
}
