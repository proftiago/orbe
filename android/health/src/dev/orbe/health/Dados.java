package dev.orbe.health;

import android.content.Context;
import android.content.pm.PackageManager;
import android.health.connect.HealthConnectException;
import android.health.connect.HealthConnectManager;
import android.health.connect.ReadRecordsRequestUsingFilters;
import android.health.connect.ReadRecordsResponse;
import android.health.connect.TimeInstantRangeFilter;
import android.health.connect.datatypes.ActiveCaloriesBurnedRecord;
import android.health.connect.datatypes.Device;
import android.health.connect.datatypes.DistanceRecord;
import android.health.connect.datatypes.ExerciseSessionRecord;
import android.health.connect.datatypes.FloorsClimbedRecord;
import android.health.connect.datatypes.HeartRateRecord;
import android.health.connect.datatypes.HeartRateVariabilityRmssdRecord;
import android.health.connect.datatypes.InstantRecord;
import android.health.connect.datatypes.IntervalRecord;
import android.health.connect.datatypes.OxygenSaturationRecord;
import android.health.connect.datatypes.Record;
import android.health.connect.datatypes.RespiratoryRateRecord;
import android.health.connect.datatypes.RestingHeartRateRecord;
import android.health.connect.datatypes.SkinTemperatureRecord;
import android.health.connect.datatypes.SleepSessionRecord;
import android.health.connect.datatypes.StepsRecord;
import android.health.connect.datatypes.TotalCaloriesBurnedRecord;
import android.health.connect.datatypes.Vo2MaxRecord;
import android.health.connect.datatypes.WeightRecord;
import android.os.OutcomeReceiver;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executor;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.function.Function;

// Passo 1 do Orbe Health: descobrir o que existe no Health Connect.
// Para cada tipo de dado: quantos registros nos últimos 30 dias, o mais
// recente, de que app e aparelho vieram. Tudo é lido no celular; nada sai dele.
class Dados {
    static final int DIAS = 30;

    // Um tipo de dado do Health Connect e como mostrar o valor de um registro
    static final class Tipo {
        final String nome, permissao;
        final Class<? extends Record> classe;
        final Function<Record, String> valor;

        @SuppressWarnings("unchecked")
        <T extends Record> Tipo(String nome, String permissao, Class<T> classe, Function<T, String> valor) {
            this.nome = nome;
            this.permissao = "android.permission.health." + permissao;
            this.classe = classe;
            this.valor = (Function<Record, String>) valor;
        }
    }

    static Locale BR = new Locale("pt", "BR");      // formato dos números: segue o idioma (I18n)

    static final Tipo[] TIPOS = {
        new Tipo(I18n.t("Sono"), "READ_SLEEP", SleepSessionRecord.class,
            r -> duracao(Duration.between(r.getStartTime(), r.getEndTime())) + " · " + r.getStages().size() + I18n.t(" fases")),
        new Tipo(I18n.t("Variabilidade cardíaca (HRV)"), "READ_HEART_RATE_VARIABILITY", HeartRateVariabilityRmssdRecord.class,
            r -> String.format(BR, "%.0f ms", r.getHeartRateVariabilityMillis())),
        new Tipo(I18n.t("Frequência de repouso"), "READ_RESTING_HEART_RATE", RestingHeartRateRecord.class,
            r -> r.getBeatsPerMinute() + I18n.t(" bpm")),
        new Tipo(I18n.t("Frequência cardíaca"), "READ_HEART_RATE", HeartRateRecord.class,
            r -> r.getSamples().isEmpty() ? "—" : r.getSamples().get(r.getSamples().size() - 1).getBeatsPerMinute()
                + I18n.t(" bpm · ") + r.getSamples().size() + I18n.t(" medidas")),
        new Tipo(I18n.t("Oxigênio no sangue"), "READ_OXYGEN_SATURATION", OxygenSaturationRecord.class,
            r -> String.format(BR, "%.0f%%", r.getPercentage().getValue())),
        new Tipo(I18n.t("Respiração"), "READ_RESPIRATORY_RATE", RespiratoryRateRecord.class,
            r -> String.format(BR, "%.1f rpm", r.getRate())),
        new Tipo(I18n.t("Temperatura da pele"), "READ_SKIN_TEMPERATURE", SkinTemperatureRecord.class,
            r -> r.getDeltas().isEmpty() ? "—"
                : String.format(BR, "%+.1f °C", r.getDeltas().get(r.getDeltas().size() - 1).getDelta().getInCelsius())),
        new Tipo(I18n.t("Passos"), "READ_STEPS", StepsRecord.class, r -> r.getCount() + I18n.t(" passos")),
        new Tipo(I18n.t("Distância"), "READ_DISTANCE", DistanceRecord.class,
            r -> String.format(BR, "%.0f m", r.getDistance().getInMeters())),
        new Tipo(I18n.t("Andares"), "READ_FLOORS_CLIMBED", FloorsClimbedRecord.class,
            r -> String.format(BR, "%.0f andares", r.getFloors())),
        new Tipo(I18n.t("Calorias ativas"), "READ_ACTIVE_CALORIES_BURNED", ActiveCaloriesBurnedRecord.class,
            r -> String.format(BR, "%.0f kcal", r.getEnergy().getInCalories() / 1000)),
        new Tipo(I18n.t("Calorias totais"), "READ_TOTAL_CALORIES_BURNED", TotalCaloriesBurnedRecord.class,
            r -> String.format(BR, "%.0f kcal", r.getEnergy().getInCalories() / 1000)),
        new Tipo(I18n.t("Exercícios"), "READ_EXERCISE", ExerciseSessionRecord.class,
            r -> (r.getTitle() != null && r.getTitle().length() > 0 ? Dia.traduzir(r.getTitle().toString()) + " · " : I18n.t("tipo ") + r.getExerciseType() + " · ")
                + duracao(Duration.between(r.getStartTime(), r.getEndTime()))),
        new Tipo(I18n.t("VO₂ máx"), "READ_VO2_MAX", Vo2MaxRecord.class,
            r -> String.format(BR, "%.1f ml/kg/min", r.getVo2MillilitersPerMinuteKilogram())),
        new Tipo(I18n.t("Peso"), "READ_WEIGHT", WeightRecord.class,
            r -> String.format(BR, "%.1f kg", r.getWeight().getInGrams() / 1000)),
    };

    // O que foi encontrado de um tipo
    static final class Resultado {
        Tipo tipo;
        boolean permitido = true;
        String erro;
        int registros;
        Instant primeiro, ultimo;
        String ultimoValor;
        final Map<String, Integer> origens = new LinkedHashMap<>();   // app -> registros
        final Map<String, Integer> aparelhos = new LinkedHashMap<>();
    }

    final Context ctx;
    final HealthConnectManager hc;
    final Executor exec = Executors.newSingleThreadExecutor();

    Dados(Context c) {
        ctx = c;
        hc = c.getSystemService(HealthConnectManager.class);
    }

    List<String> permissoesFaltando() {
        List<String> f = new ArrayList<>();
        for (Tipo t : TIPOS) if (ctx.checkSelfPermission(t.permissao) != PackageManager.PERMISSION_GRANTED) f.add(t.permissao);
        for (String p : new String[]{"android.permission.health.READ_HEALTH_DATA_HISTORY", "android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND"})
            if (ctx.checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) f.add(p);
        return f;
    }

    static String[] todasPermissoes() {
        List<String> l = new ArrayList<>();
        for (Tipo t : TIPOS) l.add(t.permissao);
        l.add("android.permission.health.READ_HEALTH_DATA_HISTORY");
        l.add("android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND");
        return l.toArray(new String[0]);
    }

    // Lê tudo (chamar fora da thread principal)
    List<Resultado> inventario() {
        List<Resultado> r = new ArrayList<>();
        Instant fim = Instant.now(), inicio = fim.minus(DIAS, ChronoUnit.DAYS);
        for (Tipo t : TIPOS) r.add(ler(t, inicio, fim));
        salvar(r);
        return r;
    }

    Resultado ler(Tipo t, Instant inicio, Instant fim) {
        Resultado res = new Resultado();
        res.tipo = t;
        if (ctx.checkSelfPermission(t.permissao) != PackageManager.PERMISSION_GRANTED) {
            res.permitido = false;
            return res;
        }
        long pagina = -1;
        int voltas = 0;
        do {
            ReadRecordsRequestUsingFilters.Builder<? extends Record> b = construtor(t.classe)
                .setTimeRangeFilter(new TimeInstantRangeFilter.Builder().setStartTime(inicio).setEndTime(fim).build())
                .setPageSize(5000);
            if (pagina != -1) b.setPageToken(pagina);
            ReadRecordsResponse<? extends Record> resp = lerPagina(b.build(), res);
            if (resp == null) break;
            for (Record x : resp.getRecords()) contar(res, x);
            pagina = resp.getNextPageToken();
        } while (pagina != -1 && ++voltas < 20);
        return res;
    }

    // Todos os registros de um tipo entre dois instantes (vazio sem permissão ou com erro)
    <T extends Record> List<T> registros(Class<T> c, Instant inicio, Instant fim) {
        List<T> l = new ArrayList<>();
        Resultado res = new Resultado();
        long pagina = -1;
        int voltas = 0;
        do {
            ReadRecordsRequestUsingFilters.Builder<T> b = new ReadRecordsRequestUsingFilters.Builder<>(c)
                .setTimeRangeFilter(new TimeInstantRangeFilter.Builder().setStartTime(inicio).setEndTime(fim).build())
                .setPageSize(5000);
            if (pagina != -1) b.setPageToken(pagina);
            ReadRecordsResponse<T> r;
            try { r = lerPagina(b.build(), res); } catch (SecurityException e) { break; }
            if (r == null) break;
            l.addAll(r.getRecords());
            pagina = r.getNextPageToken();
        } while (pagina != -1 && ++voltas < 20);
        return l;
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static ReadRecordsRequestUsingFilters.Builder<? extends Record> construtor(Class<? extends Record> c) {
        return new ReadRecordsRequestUsingFilters.Builder(c);
    }

    @SuppressWarnings("unchecked")
    <T extends Record> ReadRecordsResponse<T> lerPagina(ReadRecordsRequestUsingFilters<T> req, Resultado res) {
        CountDownLatch fim = new CountDownLatch(1);
        Object[] saida = new Object[1];
        hc.readRecords(req, exec, new OutcomeReceiver<ReadRecordsResponse<T>, HealthConnectException>() {
            public void onResult(ReadRecordsResponse<T> r) { saida[0] = r; fim.countDown(); }
            public void onError(HealthConnectException e) { res.erro = e.getMessage(); fim.countDown(); }
        });
        try { fim.await(30, TimeUnit.SECONDS); } catch (InterruptedException ignored) { }
        return (ReadRecordsResponse<T>) saida[0];
    }

    void contar(Resultado res, Record x) {
        Instant t = x instanceof InstantRecord ? ((InstantRecord) x).getTime()
            : x instanceof IntervalRecord ? ((IntervalRecord) x).getEndTime() : null;
        res.registros++;
        if (t != null) {
            if (res.primeiro == null || t.isBefore(res.primeiro)) res.primeiro = t;
            if (res.ultimo == null || !t.isBefore(res.ultimo)) {
                res.ultimo = t;
                try { res.ultimoValor = res.tipo.valor.apply(x); } catch (Exception e) { res.ultimoValor = "?"; }
            }
        }
        String app = x.getMetadata().getDataOrigin().getPackageName();
        res.origens.merge(app, 1, Integer::sum);
        Device d = x.getMetadata().getDevice();
        if (d != null && (d.getManufacturer() != null || d.getModel() != null)) {
            String nome = ((d.getManufacturer() == null ? "" : d.getManufacturer()) + " " + (d.getModel() == null ? "" : d.getModel())).trim();
            res.aparelhos.merge(nome, 1, Integer::sum);
        }
    }

    // Guarda um resumo em Android/data/dev.orbe.health/files/inventario.json (para conferir no PC)
    void salvar(List<Resultado> l) {
        try {
            JSONArray a = new JSONArray();
            for (Resultado r : l) {
                JSONObject o = new JSONObject();
                o.put("tipo", r.tipo.nome);
                o.put("permitido", r.permitido);
                o.put("registros", r.registros);
                if (r.erro != null) o.put("erro", r.erro);
                if (r.primeiro != null) o.put("primeiro", r.primeiro.toString());
                if (r.ultimo != null) o.put("ultimo", r.ultimo.toString());
                if (r.ultimoValor != null) o.put("ultimoValor", r.ultimoValor);
                o.put("origens", new JSONObject(r.origens));
                o.put("aparelhos", new JSONObject(r.aparelhos));
                a.put(o);
            }
            JSONObject raiz = new JSONObject();
            raiz.put("gerado", Instant.now().toString());
            raiz.put("dias", DIAS);
            raiz.put("tipos", a);
            File f = new File(ctx.getExternalFilesDir(null), "inventario.json");
            try (FileOutputStream s = new FileOutputStream(f)) {
                s.write(raiz.toString(2).getBytes());
            }
        } catch (Exception ignored) {
        }
    }

    String nomeApp(String pacote) {
        try {
            PackageManager pm = ctx.getPackageManager();
            return pm.getApplicationLabel(pm.getApplicationInfo(pacote, 0)).toString();
        } catch (Exception e) {
            return pacote;
        }
    }

    static String duracao(Duration d) {
        long m = d.toMinutes();
        return m >= 60 ? (m / 60) + "h" + String.format(Locale.ROOT, "%02d", m % 60) : m + I18n.t(" min");
    }

    // "há 2 h", "ontem", "há 5 dias"
    static String quando(Instant t) {
        long min = Duration.between(t, Instant.now()).toMinutes();
        if (min < 1) return I18n.t("agora");
        if (I18n.ingles) {
            if (min < 60) return min + " min ago";
            if (min < 24 * 60) return (min / 60) + " h ago";
            long dd = min / (24 * 60);
            return dd == 1 ? "yesterday" : dd + " days ago";
        }
        if (min < 60) return "há " + min + " min";
        if (min < 24 * 60) return "há " + (min / 60) + " h";
        long dias = min / (24 * 60);
        return dias == 1 ? "ontem" : I18n.t("há ") + dias + I18n.t(" dias");
    }
}
