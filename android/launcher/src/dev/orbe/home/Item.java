package dev.orbe.home;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/** Uma coisa na tela de início: app, pasta, widget ou o "buraco" de quem está sendo arrastado. */
final class Item {
    static final int APP = 0, FOLDER = 1, WIDGET = 2, GHOST = 3, STACK = 4, ORBE = 5;

    int type;
    String key;                                  // app: "pacote/.Atividade#usuário"
    String name;                                 // pasta
    final ArrayList<String> apps = new ArrayList<>();
    int widgetId = -1;
    final ArrayList<Integer> ids = new ArrayList<>();   // pilha: widgets empilhados
    int cur;                                             // pilha: qual está à mostra
    boolean rotate = true;                               // pilha: troca sozinha (Rotação Inteligente)
    int w = 1, h = 1;                            // tamanho em células
    int x = -1, y = -1;                          // posição livre (coluna, linha); -1 = no primeiro lugar vago

    static Item app(String key) {
        Item i = new Item();
        i.type = APP;
        i.key = key;
        return i;
    }

    static Item folder(String name, List<String> keys) {
        Item i = new Item();
        i.type = FOLDER;
        i.name = name;
        i.apps.addAll(keys);
        return i;
    }

    static Item widget(int id, int w, int h) {
        Item i = new Item();
        i.type = WIDGET;
        i.widgetId = id;
        i.w = w;
        i.h = h;
        return i;
    }

    static Item stack(List<Integer> widgetIds, int w, int h) {
        Item i = new Item();
        i.type = STACK;
        i.ids.addAll(widgetIds);
        i.w = w;
        i.h = h;
        return i;
    }

    /** Widget próprio do Orbe (name = tipo: clima, agenda, bateria, musica, fotos, inteligente). */
    static Item orbe(String kind, int w, int h) {
        Item i = new Item();
        i.type = ORBE;
        i.name = kind;
        i.w = w;
        i.h = h;
        return i;
    }

    /** Ocupa mais de uma célula (widget, pilha, ícone ou pasta grande). */
    boolean big() { return w > 1 || h > 1; }

    boolean widgetLike() { return type == WIDGET || type == STACK || type == ORBE; }

    /** Widget do Android (pode ser empilhado). */
    boolean appWidget() { return type == WIDGET || type == STACK; }

    static Item ghost(int w, int h) {
        Item i = new Item();
        i.type = GHOST;
        i.w = w;
        i.h = h;
        return i;
    }

    JSONObject toJson() throws JSONException {
        JSONObject o = new JSONObject();
        o.put("t", type);
        if (key != null) o.put("k", key);
        if (name != null) o.put("n", name);
        if (type == FOLDER) o.put("a", new JSONArray(apps));
        if (type == WIDGET) o.put("id", widgetId);
        if (type == STACK) {
            o.put("s", new JSONArray(ids));
            o.put("c", cur);
            o.put("rot", rotate);
        }
        o.put("w", w);
        o.put("h", h);
        if (x >= 0) { o.put("x", x); o.put("y", y); }
        return o;
    }

    static Item fromJson(JSONObject o) {
        Item i = new Item();
        i.type = o.optInt("t", APP);
        i.key = o.optString("k", null);
        i.name = o.optString("n", null);
        JSONArray a = o.optJSONArray("a");
        if (a != null) for (int k = 0; k < a.length(); k++) i.apps.add(a.optString(k));
        i.widgetId = o.optInt("id", -1);
        JSONArray st = o.optJSONArray("s");
        if (st != null) for (int k = 0; k < st.length(); k++) i.ids.add(st.optInt(k));
        i.cur = o.optInt("c", 0);
        i.rotate = o.optBoolean("rot", true);
        i.w = o.optInt("w", 1);
        i.h = o.optInt("h", 1);
        i.x = o.optInt("x", -1);
        i.y = o.optInt("y", -1);
        return i;
    }
}
