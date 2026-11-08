package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.TextStyle;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;

// Programas de treino: cada programa tem a sua divisão da semana (um treino por dia, ou descanso).
// A pessoa escolhe seguir um programa e por quantas semanas; no dia, o app sugere o treino daquele
// dia, mas ela escolhe qual dos treinos do programa quer fazer. Estado em prefs "programa":
// id, inicio (aaaa-mm-dd) e semanas. Os treinos feitos são as sessões de musculação com o nome do treino.
class Programas {
    static final int DESCANSO_FST7 = 40;      // a regra do FST-7: 30 a 45 s entre as 7 séries
    static final int SEMANAS_PADRAO = 8;

    static class Programa {
        String id, nome, subtitulo, nivel, foco, visao, aviso;
        int minutos;
        boolean fst7;         // realça as séries de 7 e usa o descanso curto delas
        Object[][] dias;      // 7 posições (segunda a domingo): {nome do treino, cardio, "exercício:séries:reps[:descanso s];..."} ou null = descanso

        int diasPorSemana() {
            int n = 0;
            for (Object[] x : dias) if (x != null) n++;
            return n;
        }

        Object[] dia(int dia) { return dias[dia - 1]; }

        String nomeTreino(int dia) { return nome + " " + dia(dia)[0]; }
    }

    static Programa prog(String id, String nome, String sub, String nivel, String foco, int min, boolean fst7, String visao, String aviso, Object[][] dias) {
        Programa p = new Programa();
        p.id = id; p.nome = nome; p.subtitulo = sub; p.nivel = nivel; p.foco = foco; p.minutos = min;
        p.fst7 = fst7; p.visao = visao; p.aviso = aviso; p.dias = dias;
        return p;
    }

    static final Programa FST7 = prog("fst7", "FST-7", "Fascia Stretch Training 7", "Avançado", "Hipertrofia", 60, true,
        "O FST-7 (Fascia Stretch Training 7) é um método de hipertrofia criado pelo treinador Hany Rambod. "
            + "Você treina pesado nos exercícios compostos e fecha cada grupo muscular com um exercício isolado em 7 séries de 8 a 12 repetições, "
            + "com só 30 a 45 segundos de descanso. Esse final dá o máximo de pump e, segundo o método, ajuda a alongar a fáscia que envolve o músculo. "
            + "É intenso: indicado para quem já treina há algum tempo.",
        null,
        new Object[][]{
            {"Bíceps e Tríceps", "Esteira, caminhada · 30 min a 5,5–6,0 km/h",
                "Rosca direta com halteres:3:8-12;Rosca Scott unilateral:3:8-12;Rosca direta com barra W:7:8-10;Tríceps testa na polia com barra V:3:8-12;Tríceps na paralela (máquina):3:8-12;Tríceps na polia (corda):7:8-12"},
            {"Pernas e Abdômen", "",
                "Cadeira extensora:3:8-12;Mesa flexora:3:8-12;Agachamento no smith:3:8-12;Agachamento hack:3:8-12;Leg press 45°:7:8-12;Abdominal elevação de pernas na paralela:3:8-12;Abdominal ajoelhado no crossover:7:8-12"},
            null,
            {"Peito e Tríceps", "",
                "Supino inclinado com halteres:3:8-12;Crucifixo reto na máquina:3:8-12;Supino reto sentado na máquina:3:8-12;Crucifixo declinado no crossover:7:8-12;Tríceps coice com corda na polia:3:8-12;Tríceps na paralela (máquina):3:8-12;Tríceps na polia (corda):7:8-12;Panturrilha sentado:3:8-12"},
            {"Costas e Trapézio", "",
                "Puxada supinada fechada:3:8-12;Remada curvada pronada com barra:3:8-12;Levantamento terra:3:8-12;Remada baixa com triângulo:7:8-12;Encolhimento com halteres:7:8-12"},
            {"Ombro e Bíceps", "",
                "Desenvolvimento sentado no smith:3:8-12;Elevação frontal com rotação:3:8-12;Elevação lateral:3:8-12;Elevação lateral sentado:7:8-12;Rosca direta com halteres:3:8-12;Rosca Scott unilateral:3:8-12;Rosca direta com barra W:7:8-12"},
            null,
        });

    // Atletas naturais (testados): as três opções mais próximas do FST-7 em dias e volume
    static final Programa PHAT = prog("phat", "PHAT", "Power Hypertrophy Adaptive Training · Layne Norton", "Avançado", "Força e hipertrofia", 90, false,
        "Criado por Layne Norton, fisiculturista natural profissional e doutor em ciências da nutrição. "
            + "A semana junta dois dias de força (poucas repetições, carga alta) com três de hipertrofia (mais repetições). "
            + "Os dias de hipertrofia começam com séries de velocidade, para treinar a explosão sem cansar demais. "
            + "Cada grupo muscular é treinado duas vezes por semana. Pede alguns anos de treino.",
        "Rotina publicada por Layne Norton. Nos 6×3 de velocidade, use 65–70% da carga dos dias de força e levante o mais rápido possível.",
        new Object[][]{
            {"Superiores – força", "",
                "Remada curvada com barra:3:3-5;Barra fixa:2:6-10;Barra fixa supinada:2:6-10;Supino reto com halteres:3:3-5;Mergulho nas paralelas:2:6-10;Desenvolvimento com halteres:3:6-10;Rosca direta com barra W:3:6-10;Tríceps testa:3:6-10"},
            {"Inferiores – força", "",
                "Agachamento livre:3:3-5;Hack squat:2:6-10;Cadeira extensora:2:6-10;Stiff com barra:3:5-8;Mesa flexora:2:6-10;Panturrilha em pé:3:6-10;Panturrilha sentado:2:6-10"},
            null,
            {"Costas e Ombros – hipertrofia", "",
                "Remada curvada com barra (velocidade):6:3:90;Barra fixa supinada:3:8-12;Remada baixa na polia:3:8-12;Encolhimento com halteres:2:12-15;Puxada com triângulo:2:15-20;Desenvolvimento com halteres:3:8-12;Remada alta:2:12-15;Elevação lateral:3:12-20"},
            {"Pernas – hipertrofia", "",
                "Agachamento livre (velocidade):6:3:90;Hack squat:3:8-12;Leg press:2:12-15;Cadeira extensora:3:15-20;Levantamento terra romeno:3:8-12;Mesa flexora:2:12-15;Cadeira flexora:2:15-20;Panturrilha em pé:4:10-15;Panturrilha sentado:3:15-20"},
            {"Peito e Braços – hipertrofia", "",
                "Supino reto com halteres (velocidade):6:3:90;Supino inclinado com halteres:3:8-12;Supino na máquina:3:12-15;Crossover na polia:2:15-20;Rosca Scott:3:8-12;Rosca concentrada:2:12-15;Rosca inclinada:2:15-20;Tríceps francês:3:8-12;Tríceps na polia (barra):2:12-15;Tríceps coice com corda na polia:2:15-20"},
            null,
        });

    static final Programa NIPPARD = prog("nippard", "Nippard PPL", "Push/Pull/Legs · método Jeff Nippard", "Intermediário", "Hipertrofia", 70, false,
        "Jeff Nippard é fisiculturista natural e divulgador de treino baseado em estudos. "
            + "Neste Push/Pull/Legs, cada grupo é treinado duas vezes por semana: empurrar (peito, ombro, tríceps), puxar (costas, bíceps) e pernas, em dois treinos diferentes (A e B). "
            + "São poucas séries por exercício, mas levadas perto da falha, com exercícios que alongam bem o músculo e descanso longo nos compostos.",
        "Versão inspirada no método (o programa oficial dele, Pure Bodybuilding, é pago): 2 a 3 séries por exercício, parando com 1 ou 2 repetições sobrando.",
        new Object[][]{
            {"Push A", "", "Supino reto com barra:3:5-8;Desenvolvimento com halteres:3:8-10;Supino inclinado com halteres:2:8-10;Elevação lateral na polia:3:12-15;Tríceps na polia (corda):2:10-12;Tríceps francês:2:10-12"},
            {"Pull A", "", "Barra fixa:3:6-8;Remada apoiada no banco inclinado:3:8-10;Puxada com triângulo:2:10-12;Face pull:3:12-15;Rosca inclinada:2:10-12;Rosca martelo:2:10-12"},
            {"Legs A", "", "Agachamento livre:3:5-8;Levantamento terra romeno:3:8-10;Leg press:2:10-12;Mesa flexora:3:10-12;Panturrilha em pé:3:10-12;Abdominal na polia:3:10-12"},
            {"Push B", "", "Supino inclinado com barra:3:6-8;Supino na máquina:2:10-12;Desenvolvimento na máquina:3:8-10;Crossover na polia:2:12-15;Elevação lateral:3:12-15;Tríceps testa:3:8-10"},
            {"Pull B", "", "Puxada frontal:3:8-10;Remada baixa na polia:3:10-12;Pulldown com braços estendidos:2:12-15;Crucifixo invertido:3:12-15;Rosca direta com barra:3:8-10;Rosca Scott:2:10-12"},
            {"Legs B", "", "Hack squat:3:8-10;Agachamento búlgaro:2:8-10;Cadeira extensora:3:10-12;Cadeira flexora:3:10-12;Elevação de quadril com barra:2:8-10;Panturrilha sentado:3:12-15"},
            null,
        });

    static final Programa HELMS = prog("helms", "Pirâmide Helms", "Força + hipertrofia · método Eric Helms", "Intermediário", "Força e hipertrofia", 75, false,
        "Eric Helms é fisiculturista natural, doutor e treinador da equipe 3DMJ, autor do livro The Muscle & Strength Pyramid. "
            + "A semana tem dois dias de força (superiores e inferiores, 4 a 6 repetições) e três de hipertrofia (empurrar, puxar e pernas, 8 a 15 repetições). "
            + "Cada grupo é treinado duas vezes, com 10 a 20 séries por semana, que é a faixa que ele recomenda para naturais.",
        "Versão inspirada nos princípios do livro (o programa oficial é pago): pare as séries com cerca de 2 repetições sobrando e, a cada 4 a 6 semanas, faça uma semana mais leve.",
        new Object[][]{
            {"Superiores – força", "", "Supino reto com barra:4:4-6;Remada curvada com barra:4:4-6;Desenvolvimento com barra:3:6-8;Barra fixa:3:6-8;Rosca direta com barra:2:8-10;Supino fechado:2:8-10"},
            {"Inferiores – força", "", "Agachamento livre:4:4-6;Levantamento terra:3:4-6;Leg press:3:8-10;Mesa flexora:3:8-10;Panturrilha em pé:4:8-10"},
            null,
            {"Empurrar – hipertrofia", "", "Supino inclinado com halteres:3:8-12;Supino na máquina:3:10-12;Desenvolvimento com halteres:3:10-12;Elevação lateral:4:12-15;Tríceps na polia (corda):3:10-12;Tríceps francês:3:10-12"},
            {"Puxar – hipertrofia", "", "Puxada frontal:3:8-12;Remada baixa na polia:3:10-12;Remada unilateral com halter:3:10-12;Face pull:3:12-15;Rosca alternada:3:10-12;Rosca martelo:3:10-12"},
            {"Pernas – hipertrofia", "", "Hack squat:3:8-12;Levantamento terra romeno:3:8-12;Avanço (passada):3:10-12;Cadeira extensora:3:12-15;Cadeira flexora:3:12-15;Panturrilha sentado:4:12-15"},
            null,
        });

    static final Programa[] TODOS = {FST7, PHAT, NIPPARD, HELMS};

    // Descanso pela faixa de repetições: força descansa mais; as 7 séries do FST-7, 40 s
    static int descanso(Programa p, int series, String reps) {
        if (p.fst7) return series >= 7 ? DESCANSO_FST7 : Musculacao.DESCANSO_PADRAO;
        int topo = 10;
        try { String[] r = reps.split("-"); topo = Integer.parseInt(r[r.length - 1].trim()); } catch (Exception ignored) { }
        return topo <= 5 ? 180 : topo <= 8 ? 120 : topo <= 12 ? 90 : 60;
    }

    static Programa porId(String id) {
        for (Programa p : TODOS) if (p.id.equals(id)) return p;
        return null;
    }

    // ---- estado ----

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("programa", Context.MODE_PRIVATE); }

    // O programa escolhido (mesmo que já tenha terminado); null se nenhum
    static Programa atual(Context c) { return porId(prefs(c).getString("id", "")); }

    static LocalDate inicio(Context c) {
        try { return LocalDate.parse(prefs(c).getString("inicio", "")); } catch (Exception e) { return LocalDate.now(Dia.FUSO); }
    }

    static int semanas(Context c) { return prefs(c).getInt("semanas", SEMANAS_PADRAO); }

    static LocalDate fim(Context c) { return inicio(c).plusWeeks(semanas(c)); }      // primeiro dia fora do programa

    static boolean seguindo(Context c, Programa p) {
        return p != null && p == atual(c) && LocalDate.now(Dia.FUSO).isBefore(fim(c));
    }

    static boolean terminou(Context c) { return atual(c) != null && !LocalDate.now(Dia.FUSO).isBefore(fim(c)); }

    static int semanaAtual(Context c) {
        return (int) (ChronoUnit.DAYS.between(inicio(c), LocalDate.now(Dia.FUSO)) / 7) + 1;
    }

    static void seguir(Context c, Programa p, int semanas) {
        prefs(c).edit().putString("id", p.id).putString("inicio", LocalDate.now(Dia.FUSO).toString()).putInt("semanas", semanas).apply();
    }

    static int hoje() { return LocalDate.now(Dia.FUSO).getDayOfWeek().getValue(); }

    // Treinos do programa feitos desde o início (sessões com o nome de um treino dele)
    static int feitos(Context c, Programa p) {
        List<String> nomes = new ArrayList<>();
        for (int dd = 1; dd <= 7; dd++) if (p.dia(dd) != null) nomes.add(p.nomeTreino(dd));
        LocalDate ini = inicio(c), fim = fim(c);
        JSONArray s = Musculacao.sessoes(c);
        int n = 0;
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            LocalDate x = Dia.dia(Instant.ofEpochMilli(se.optLong("id")));
            if (!x.isBefore(ini) && x.isBefore(fim) && nomes.contains(se.optString("nome"))) n++;
        }
        return n;
    }

    // Dias de treino do programa entre o início e hoje (inclusive)
    static int planejadosAteHoje(Context c, Programa p) {
        int n = 0;
        LocalDate hoje = LocalDate.now(Dia.FUSO), fim = fim(c);
        for (LocalDate x = inicio(c); !x.isAfter(hoje) && x.isBefore(fim); x = x.plusDays(1))
            if (p.dia(x.getDayOfWeek().getValue()) != null) n++;
        return n;
    }

    static boolean feitoHoje(Context c, String nome) {
        JSONArray s = Musculacao.sessoes(c);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        for (int i = s.length() - 1; i >= 0; i--) {
            JSONObject se = s.optJSONObject(i);
            if (Dia.dia(Instant.ofEpochMilli(se.optLong("id"))).equals(hoje) && nome.equals(se.optString("nome"))) return true;
        }
        return false;
    }

    // O treino de um dia no formato de rotina, para a sessão de musculação
    static JSONObject rotina(Programa p, int dia) {
        Object[] x = p.dia(dia);
        try {
            JSONArray ex = new JSONArray();
            for (String e : ((String) x[2]).split(";")) {
                String[] q = e.split(":");
                int series = Integer.parseInt(q[1]);
                int desc = q.length > 3 ? Integer.parseInt(q[3]) : descanso(p, series, q[2]);
                ex.put(new JSONObject().put("nome", q[0]).put("series", series).put("reps", q[2]).put("descanso", desc));
            }
            JSONObject r = new JSONObject().put("nome", p.nomeTreino(dia)).put("exercicios", ex);
            if (!((String) x[1]).isEmpty()) r.put("cardio", x[1]);
            return r;
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    static int numExercicios(Programa p, int dia) { return ((String) p.dia(dia)[2]).split(";").length; }

    static String nomeDia(int dia) {
        String s = DayOfWeek.of(dia).getDisplayName(TextStyle.FULL, I18n.local);
        return s.substring(0, 1).toUpperCase(I18n.local) + s.substring(1);
    }

    static String semanasTexto(int n) { return n + (n == 1 ? I18n.t(" semana") : I18n.t(" semanas")); }

    static String data(LocalDate x) { return x.format(DateTimeFormatter.ofPattern(I18n.ingles ? "MMM d" : "d 'de' MMM", I18n.local)); }

    // A v2.18 pôs o FST-7 como rotinas soltas com dias fixos: tira de lá (uma vez)
    static void migrar(Context c) {
        SharedPreferences p = c.getSharedPreferences("divisao", Context.MODE_PRIVATE);
        if (p.getBoolean("programas", false)) return;
        JSONArray rot = Musculacao.ler(c).optJSONArray("rotinas");
        if (rot != null) {
            JSONArray n = new JSONArray();
            boolean mudou = false;
            for (int i = 0; i < rot.length(); i++) {
                JSONObject r = rot.optJSONObject(i);
                if (r.optBoolean("fst7")) { mudou = true; continue; }
                if (r.has("dias")) { r.remove("dias"); mudou = true; }
                n.put(r);
            }
            if (mudou) Musculacao.salvarRotinas(c, n);
        }
        p.edit().putBoolean("programas", true).apply();
    }

    // Para a IA: o programa e o treino sugerido de hoje
    static JSONObject paraIA(Context c) {
        Programa p = atual(c);
        if (p == null || !seguindo(c, p)) return null;
        try {
            JSONObject r = new JSONObject().put("programa", p.nome).put("semana", semanaAtual(c)).put("de_semanas", semanas(c))
                .put("treinos_feitos", feitos(c, p)).put("treinos_planejados_ate_hoje", planejadosAteHoje(c, p));
            Object[] x = p.dia(hoje());
            if (x == null) r.put("sugerido_hoje", "descanso");
            else {
                JSONObject ro = rotina(p, hoje());
                JSONArray ex = new JSONArray(), e = ro.optJSONArray("exercicios");
                for (int i = 0; i < e.length(); i++)
                    ex.put(e.optJSONObject(i).optString("nome") + " " + e.optJSONObject(i).optInt("series") + "x" + e.optJSONObject(i).optString("reps"));
                r.put("sugerido_hoje", ro.optString("nome")).put("exercicios", ex).put("ja_feito", feitoHoje(c, ro.optString("nome")));
            }
            return r;
        } catch (Exception e) {
            return null;
        }
    }

    // ================= telas =================

    // Linha do "Meu dia" na tela inicial
    static View linhaHoje(Health h) {
        Programa p = atual(h);
        if (p == null)
            return Tela.linhaDia(h, R.drawable.ic_halter, I18n.t("Programas de treino"), I18n.t("Escolha um programa para seguir"), () -> { if (h.telaAberta == null) abrirLista(h); });
        if (terminou(h))
            return Tela.linhaDia(h, R.drawable.ic_halter, I18n.t("Programa concluído"), p.nome + " · " + semanasTexto(semanas(h)) + " ✓ · " + I18n.t("escolha o próximo"), () -> { if (h.telaAberta == null) abrirPrograma(h, p); });
        Object[] x = p.dia(hoje());
        String sub = p.nome + " · ";
        if (x == null) sub += I18n.t("descanso sugerido");
        else if (feitoHoje(h, p.nomeTreino(hoje()))) sub += x[0] + " · " + I18n.t("feito ✓");
        else sub += x[0];
        sub += " · " + I18n.t("semana ") + semanaAtual(h) + I18n.t(" de ") + semanas(h);
        return Tela.linhaDia(h, R.drawable.ic_halter, I18n.t("Treino de hoje"), sub, () -> { if (h.telaAberta == null) escolherHoje(h, p); });
    }

    // No dia: a pessoa escolhe qual treino do programa vai fazer (o do dia vem marcado)
    static void escolherHoje(Health h, Programa p) {
        List<String> op = new ArrayList<>();
        List<Integer> dias = new ArrayList<>();
        int hj = hoje();
        for (int dd = 1; dd <= 7; dd++) {
            Object[] x = p.dia(dd);
            if (x == null) continue;
            String s = x[0] + "  ·  " + nomeDia(dd);
            if (dd == hj) s += "  ·  " + I18n.t("sugerido");
            if (feitoHoje(h, p.nomeTreino(dd))) s += "  ✓";
            op.add(s);
            dias.add(dd);
        }
        op.add(I18n.t("Ver o programa"));
        op.add(I18n.t("Ver todos os programas"));
        String titulo = p.dia(hj) == null ? I18n.t("Hoje é descanso. Quer treinar mesmo assim?") : I18n.t("Qual treino hoje?");
        new AlertDialog.Builder(h).setTitle(titulo).setItems(op.toArray(new String[0]), (dl, i) -> {
            if (i < dias.size()) abrirDia(h, p, dias.get(i));
            else if (i == dias.size()) abrirPrograma(h, p);
            else abrirLista(h);
        }).setNegativeButton(I18n.t("Fechar"), null).show();
    }

    // Cartão da tela de Força
    static View cartaoForca(Health h) {
        int d = h.d;
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Programas de treino"));
        t.setTypeface(h.medio);
        k.addView(t);
        for (Programa p : TODOS) k.addView(linhaPrograma(h, p), h.margem(10));
        return k;
    }

    static View linhaPrograma(Health h, Programa p) {
        int d = h.d;
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 4 * d, 0, 4 * d);
        LinearLayout e = new LinearLayout(h);
        e.setOrientation(LinearLayout.VERTICAL);
        TextView n = h.texto(p.nome, 17, Tema.texto);
        n.setTypeface(h.negrito);
        e.addView(n);
        e.addView(h.texto(p.diasPorSemana() + I18n.t(" dias por semana") + " · " + p.minutos + " min · " + I18n.t(p.nivel) + " · " + I18n.t(p.foco), 12, Tema.texto3));
        if (seguindo(h, p)) {
            TextView s = h.texto(I18n.t("Seguindo · semana ") + semanaAtual(h) + I18n.t(" de ") + semanas(h), 12, Tela.BOM);
            s.setPadding(0, 2 * d, 0, 0);
            e.addView(s);
        }
        l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
        l.addView(h.texto("›", 18, Tema.texto3));
        l.setOnClickListener(v -> abrirPrograma(h, p));
        return l;
    }

    static void abrirLista(Health h) {
        Tela t = new Tela(h, I18n.t("Programas de treino"));
        t.aoFechar = h::mostrarHoje;
        TextView sub = h.texto(I18n.t("Escolha um programa e por quantas semanas quer seguir. No dia, o app sugere o treino, mas você escolhe qual fazer."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(4 * h.d, 8 * h.d, 4 * h.d, 0);
        t.c.addView(sub);
        for (Programa p : TODOS) {
            LinearLayout k = h.cartao();
            k.addView(linhaPrograma(h, p));
            t.c.addView(k, h.margem(12));
        }
    }

    // A tela do programa: informações, visão geral, quanto tempo seguir e a divisão da semana
    static void abrirPrograma(Health h, Programa p) {
        Tela t = new Tela(h, p.nome);
        t.aoFechar = h::mostrarHoje;
        LinearLayout corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(corpo);
        Runnable[] preencher = new Runnable[1];
        preencher[0] = () -> preencherPrograma(h, p, corpo, preencher[0]);
        preencher[0].run();
    }

    static void preencherPrograma(Health h, Programa p, LinearLayout c, Runnable refazer) {
        int d = h.d;
        c.removeAllViews();

        // nome e ficha
        LinearLayout k = h.cartao();
        TextView n = h.texto(p.nome, 34, Tema.texto);
        n.setTypeface(Tema.fNumero);
        k.addView(n);
        k.addView(h.texto(p.subtitulo, 13, Tema.texto3));
        LinearLayout ficha = new LinearLayout(h);
        ficha.setOrientation(LinearLayout.VERTICAL);
        ficha.setPadding(0, 6 * d, 0, 0);
        ficha.addView(Tela.indicador(h, "Dias por semana", String.valueOf(p.diasPorSemana()), 0, true));
        ficha.addView(h.separador());
        ficha.addView(Tela.indicador(h, "Duração do treino", p.minutos + " min", 0, true));
        ficha.addView(h.separador());
        ficha.addView(Tela.indicador(h, "Nível", I18n.t(p.nivel), 0, true));
        ficha.addView(h.separador());
        ficha.addView(Tela.indicador(h, "Foco", I18n.t(p.foco), 0, true));
        k.addView(ficha);
        c.addView(k, h.margem(14));

        // seguir / andamento
        c.addView(cartaoAndamento(h, p, refazer), h.margem(10));

        // divisão da semana
        LinearLayout dk = h.cartao();
        dk.addView(h.tituloCartao(I18n.t("Divisão da semana")));
        boolean seg = seguindo(h, p);
        int hj = hoje();
        for (int dd = 1; dd <= 7; dd++) {
            Object[] x = p.dia(dd);
            final int dia = dd;
            if (dd > 1) dk.addView(h.separador());
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 12 * d, 0, 12 * d);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView nt = h.texto(x == null ? I18n.t("Descanso") : p.nomeTreino(dd), 15, x == null ? Tema.texto3 : Tema.texto);
            nt.setTypeface(h.medio);
            e.addView(nt);
            String sub = nomeDia(dd) + (seg && dd == hj ? " · " + I18n.t("hoje") : "");
            if (x != null) sub += " · " + numExercicios(p, dd) + I18n.t(" exercícios");
            e.addView(h.texto(sub, 12, seg && dd == hj ? Tema.ESFORCO : Tema.texto3));
            l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            if (x != null) {
                l.addView(h.texto("›", 18, Tema.texto3));
                l.setOnClickListener(v -> abrirDia(h, p, dia));
            }
            dk.addView(l);
        }
        c.addView(dk, h.margem(10));

        // visão geral
        LinearLayout vk = h.cartao();
        vk.addView(h.tituloCartao(I18n.t("Visão geral")));
        TextView v = h.texto(I18n.t(p.visao), 14, Tema.texto2);
        v.setLineSpacing(0, 1.25f);
        v.setPadding(0, 6 * d, 0, 0);
        vk.addView(v);
        if (p.aviso != null) {
            TextView av = h.texto(I18n.t(p.aviso), 13, Tema.texto3);
            av.setLineSpacing(0, 1.2f);
            av.setPadding(0, 10 * d, 0, 0);
            vk.addView(av);
        }
        c.addView(vk, h.margem(10));
    }

    static View cartaoAndamento(Health h, Programa p, Runnable refazer) {
        int d = h.d;
        LinearLayout k = h.cartao();
        Programa at = atual(h);
        if (seguindo(h, p)) {
            k.addView(Tela.nomeForte(h, "Seguindo"));
            TextView s = h.texto(I18n.t("Semana ") + semanaAtual(h) + I18n.t(" de ") + semanas(h), 24, Tema.texto);
            s.setTypeface(Tema.fNumeroM);
            s.setPadding(0, 4 * d, 0, 0);
            k.addView(s);
            long total = ChronoUnit.DAYS.between(inicio(h), fim(h)), passados = ChronoUnit.DAYS.between(inicio(h), LocalDate.now(Dia.FUSO)) + 1;
            LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 8 * d);
            bp.topMargin = 8 * d;
            k.addView(h.barraProgresso(Tela.BOM, passados / (double) Math.max(1, total)), bp);
            TextView info = h.texto(I18n.t("Começou em ") + data(inicio(h)) + I18n.t(" · termina em ") + data(fim(h).minusDays(1)), 12, Tema.texto3);
            info.setPadding(0, 8 * d, 0, 0);
            k.addView(info);
            TextView f = h.texto(I18n.t("Treinos feitos: ") + feitos(h, p) + I18n.t(" de ") + planejadosAteHoje(h, p) + I18n.t(" até hoje"), 13, Tema.texto2);
            f.setPadding(0, 4 * d, 0, 0);
            k.addView(f);
            LinearLayout bs = new LinearLayout(h);
            TextView mudar = botaoClaro(h, I18n.t("Mudar duração")), parar = botaoClaro(h, I18n.t("Parar programa"));
            bs.addView(mudar, new LinearLayout.LayoutParams(0, -2, 1));
            LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(0, -2, 1);
            pp.leftMargin = 10 * d;
            bs.addView(parar, pp);
            k.addView(bs, h.margem(14));
            mudar.setOnClickListener(x -> duracao(h, semanas(h), I18n.t("Seguir por quanto tempo?"), sem -> {
                // não deixa terminar antes da semana atual
                prefs(h).edit().putInt("semanas", Math.max(sem, semanaAtual(h))).apply();
                refazer.run();
            }));
            parar.setOnClickListener(x -> new AlertDialog.Builder(h).setTitle(I18n.t("Parar o programa?"))
                .setMessage(I18n.t("Os treinos já feitos continuam salvos."))
                .setPositiveButton(I18n.t("Parar"), (dl, w) -> { prefs(h).edit().clear().apply(); refazer.run(); })
                .setNegativeButton(I18n.t("Cancelar"), null).show());
        } else {
            boolean concluido = at == p && terminou(h);
            if (concluido) {
                k.addView(Tela.nomeForte(h, "Concluído"));
                TextView s = h.texto(semanasTexto(semanas(h)) + " · " + feitos(h, p) + I18n.t(" treinos feitos"), 15, Tema.texto);
                s.setPadding(0, 4 * d, 0, 10 * d);
                k.addView(s);
            } else {
                TextView s = h.texto(I18n.t("Escolha por quantas semanas quer seguir este programa. Ele começa hoje."), 13, Tema.texto2);
                s.setPadding(0, 0, 0, 12 * d);
                k.addView(s);
            }
            TextView b = h.botao(I18n.t(concluido ? "Seguir de novo" : "Seguir este programa"));
            b.setOnClickListener(x -> {
                Runnable escolher = () -> duracao(h, SEMANAS_PADRAO, I18n.t("Seguir por quanto tempo?"), sem -> { seguir(h, p, sem); refazer.run(); });
                if (at != null && at != p && seguindo(h, at))
                    new AlertDialog.Builder(h).setTitle(I18n.t("Trocar de programa?")).setMessage(I18n.t("Você está seguindo ") + at.nome + I18n.t(". Ele será encerrado."))
                        .setPositiveButton(I18n.t("Trocar"), (dl, w) -> escolher.run()).setNegativeButton(I18n.t("Cancelar"), null).show();
                else escolher.run();
            });
            k.addView(b);
        }
        return k;
    }

    interface Semanas { void valor(int n); }

    static void duracao(Health h, int atual, String titulo, Semanas ok) {
        Regua r = new Regua(h, 1, 24, 1, atual, Programas::semanasTexto);
        Regua.dialogo(h, titulo, null, new Regua[]{r}, () -> ok.valor(r.valor));
    }

    static TextView botaoClaro(Health h, String s) {
        TextView t = h.texto(s, 14, Tema.texto);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 11 * h.d, 0, 11 * h.d);
        t.setBackground(h.fundoCor(Tema.trilho, 16));
        return t;
    }

    // Um treino do programa: exercícios, cardio e o botão de começar
    static void abrirDia(Health h, Programa p, int dia) {
        int d = h.d;
        Object[] x = p.dia(dia);
        JSONObject ro = rotina(p, dia);
        Tela t = new Tela(h, p.nomeTreino(dia));
        t.aoFechar = h::mostrarHoje;

        TextView sub = h.texto(nomeDia(dia) + " · " + numExercicios(p, dia) + I18n.t(" exercícios") + " · ~" + p.minutos + " min", 13, Tema.texto2);
        sub.setPadding(4 * d, 8 * d, 4 * d, 0);
        t.c.addView(sub);
        if (feitoHoje(h, ro.optString("nome"))) {
            TextView f = h.texto(I18n.t("Feito hoje ✓"), 13, Tela.BOM);
            f.setPadding(4 * d, 4 * d, 4 * d, 0);
            t.c.addView(f);
        }

        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Exercícios")));
        JSONArray e = ro.optJSONArray("exercicios");
        for (int i = 0; i < e.length(); i++) {
            JSONObject q = e.optJSONObject(i);
            if (i > 0) k.addView(h.separador());
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 11 * d, 0, 11 * d);
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            TextView nm = h.texto(q.optString("nome"), 15, Tema.texto);
            nm.setTypeface(h.medio);
            tx.addView(nm);
            tx.addView(h.texto(Exercicios.grupoDe(q.optString("nome")) + I18n.t(" · descanso ") + q.optInt("descanso") + " s", 12, Tema.texto3));
            l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            boolean sete = p.fst7 && q.optInt("series") >= 7;
            TextView s = h.texto(q.optInt("series") + "×" + q.optString("reps"), 16, sete ? Tema.ESFORCO : Tema.texto2);
            s.setTypeface(Tema.fNumeroM);
            s.setPadding(10 * d, 0, 0, 0);
            l.addView(s);
            k.addView(l);
        }
        if (p.fst7) {
            TextView nt = h.texto(I18n.t("Em destaque, as séries de 7 do FST-7 (descanso de 30–45 s)."), 12, Tema.texto3);
            nt.setPadding(0, 8 * d, 0, 0);
            k.addView(nt);
        }
        t.c.addView(k, h.margem(12));

        if (!((String) x[1]).isEmpty()) {
            LinearLayout ck = h.cartao();
            ck.addView(Tela.nomeForte(h, "Cardio no fim"));
            TextView ct = h.texto((String) x[1], 15, Tema.texto);
            ct.setPadding(0, 6 * d, 0, 0);
            ck.addView(ct);
            t.c.addView(ck, h.margem(10));
        }

        if (p.aviso != null) {
            TextView av = h.texto(I18n.t(p.aviso), 12, Tema.texto3);
            av.setLineSpacing(0, 1.2f);
            av.setPadding(4 * d, 12 * d, 4 * d, 0);
            t.c.addView(av);
        }
        TextView b = h.botao(I18n.t("Começar treino"));
        b.setOnClickListener(v -> new Musculacao(h).new Sessao(ro).abrir());
        t.c.addView(b, h.margem(16));
    }
}
