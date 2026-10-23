package dev.orbe.home;

import android.graphics.Rect;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Map;

/** Grupo de itens (página ou dock): reaproveita os views e anima quem muda de lugar. */
abstract class ItemGroup extends ViewGroup {
    final Home home;
    List<Item> items = new ArrayList<>();
    final Map<Item, View> views = new IdentityHashMap<>();
    private final HashMap<View, int[]> last = new HashMap<>();
    private final HashMap<View, Integer> sig = new HashMap<>();

    private static int sigOf(Item i) { return i.type * 10000 + i.w * 100 + i.h * 10 + Math.min(9, i.ids.size()); }
    Rect[] rects = new Rect[0];

    ItemGroup(Home h) {
        super(h);
        home = h;
        setClipChildren(false);
        setClipToPadding(false);
    }

    void setItems(List<Item> list) {
        items = list;
        IdentityHashMap<Item, Boolean> keep = new IdentityHashMap<>();
        for (Item i : list) keep.put(i, true);
        for (Item i : new ArrayList<>(views.keySet()))
            if (!keep.containsKey(i) || sig.get(views.get(i)) == null || sig.get(views.get(i)) != sigOf(i)) {
                View v = views.remove(i);
                last.remove(v);
                sig.remove(v);
                removeView(v);
            }
        for (Item i : list)
            if (!views.containsKey(i)) {
                View v = home.makeView(i, this);
                views.put(i, v);
                sig.put(v, sigOf(i));
                addView(v);
            }
        requestLayout();
    }

    /** Recria um item (ex.: a pasta mudou). */
    void rebind(Item i) {
        View v = views.get(i);
        if (v instanceof IconView) ((IconView) v).bind();
    }

    View viewOf(Item i) { return views.get(i); }

    abstract Rect[] computeRects(int w, int h);

    @Override protected void onMeasure(int ws, int hs) {
        int w = MeasureSpec.getSize(ws), h = MeasureSpec.getSize(hs);
        setMeasuredDimension(w, h);
        rects = computeRects(w, h);
        for (int i = 0; i < items.size(); i++) {
            View v = views.get(items.get(i));
            if (v == null) continue;
            Rect r = i < rects.length ? rects[i] : null;
            if (r == null) { v.measure(0, 0); continue; }
            v.measure(MeasureSpec.makeMeasureSpec(r.width(), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(r.height(), MeasureSpec.EXACTLY));
        }
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        for (int i = 0; i < items.size(); i++) {
            View v = views.get(items.get(i));
            if (v == null) continue;
            Rect rc = i < rects.length ? rects[i] : null;
            if (rc == null) {
                v.setVisibility(INVISIBLE);
                v.layout(0, 0, 0, 0);
                last.remove(v);
                continue;
            }
            if (v.getVisibility() != VISIBLE && v.getTag() == null) v.setVisibility(VISIBLE);
            int[] old = last.get(v);
            v.layout(rc.left, rc.top, rc.right, rc.bottom);
            if (old != null && (old[0] != rc.left || old[1] != rc.top)) {
                v.setTranslationX(v.getTranslationX() + old[0] - rc.left);
                v.setTranslationY(v.getTranslationY() + old[1] - rc.top);
                v.animate().translationX(0).translationY(0).setDuration(260)
                    .setInterpolator(new DecelerateInterpolator(1.6f)).start();
            }
            last.put(v, new int[]{rc.left, rc.top});
        }
    }

    void setEditing(boolean e) {
        for (View v : views.values()) {
            if (v instanceof IconView) ((IconView) v).setEditing(e);
            else if (v instanceof WidgetFrame) ((WidgetFrame) v).setEditing(e);
            else if (v instanceof StackView) ((StackView) v).setEditing(e);
        }
    }

    void setSelect(boolean on, java.util.Set<Item> sel) {
        for (Map.Entry<Item, View> e : views.entrySet()) {
            int st = !on || e.getKey().type == Item.GHOST ? 0 : sel.contains(e.getKey()) ? 2 : 1;
            View v = e.getValue();
            if (v instanceof IconView) ((IconView) v).setSelectState(st);
            else if (v instanceof WidgetFrame) ((WidgetFrame) v).setSelectState(st);
            else if (v instanceof StackView) ((StackView) v).setSelectState(st);
        }
    }

    /** Item cujo retângulo contém o ponto (coordenadas deste view), ignorando o "buraco". */
    Item itemAt(float x, float y) {
        for (int i = 0; i < items.size() && i < rects.length; i++)
            if (rects[i] != null && items.get(i).type != Item.GHOST && rects[i].contains((int) x, (int) y)) return items.get(i);
        return null;
    }
}
