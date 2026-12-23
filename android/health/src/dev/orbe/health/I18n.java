package dev.orbe.health;

import android.content.Context;

import org.json.JSONObject;

import java.io.InputStream;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.FormatStyle;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Locale;
import java.util.Map;

// Idioma do app: sempre português (o dicionário inglês fica guardado, sem uso). Os textos do código são escritos em
// português; em qualquer outro idioma eles passam por um dicionário inglês
// (res/raw/ingles.json, português → inglês). O que não estiver no dicionário
// aparece como está. Nomes guardados (exercícios, grupos) não mudam nos arquivos.
final class I18n {
    static boolean ingles;
    static Locale local = new Locale("pt", "BR");
    static final Map<String, String> mapa = new HashMap<>();
    static boolean pronto;

    static synchronized void iniciar(Context c) {
        // 23/12/2026: o usuário quer o app sempre em português, mesmo com o celular em inglês
        ingles = false;
        local = ingles ? Locale.US : new Locale("pt", "BR");
        Dados.BR = local;
        if (pronto) return;
        pronto = true;
        if (!ingles) return;
        try (InputStream in = c.getResources().openRawResource(R.raw.ingles)) {
            JSONObject o = new JSONObject(new String(in.readAllBytes(), java.nio.charset.StandardCharsets.UTF_8));
            for (Iterator<String> it = o.keys(); it.hasNext(); ) {
                String k = it.next();
                mapa.put(k, o.getString(k));
            }
        } catch (Exception ignored) {
        }
    }

    static String t(String s) {
        if (!ingles || s == null) return s;
        String r = mapa.get(s);
        return r != null ? r : s;
    }

    // "1 de novembro de 2026" / "November 1, 2026"
    static String dataLonga(LocalDate d) {
        return d.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(local));
    }

    // Para a IA responder no idioma do celular
    static String idiomaIA() {
        return ingles ? "\n\nIMPORTANTE: a pessoa usa o celular em inglês. Responda SEMPRE em inglês (en-US), inclusive títulos, nomes de pratos e textos dos planos."
            : "";
    }
}
