package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.health.connect.datatypes.DistanceRecord;
import android.health.connect.datatypes.ExerciseSessionRecord;
import android.health.connect.datatypes.HeartRateRecord;
import android.health.connect.datatypes.HeartRateVariabilityRmssdRecord;
import android.health.connect.datatypes.RespiratoryRateRecord;
import android.health.connect.datatypes.RestingHeartRateRecord;
import android.health.connect.datatypes.SleepSessionRecord;
import android.health.connect.datatypes.StepsRecord;
import android.health.connect.datatypes.WeightRecord;
import android.provider.CalendarContract;

import org.json.JSONObject;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;

// Um dia em números: as notas, o sono, o esforço, o estresse e a energia.
// As notas são fórmulas fixas comparando com a SUA média (mediana dos dias
// anteriores); enquanto há poucos dias, mistura com valores de referência e
// avisa que está "aprendendo você". A IA só explica estes números.
// Os dados vêm de uma Fonte lida uma vez só, que serve para calcular hoje e
// os dias anteriores (o histórico dos gráficos).
class Dia {
    static final int DIAS_BASE = 30, DIAS_CALIBRAR = 7, BLOCO_MIN = 15;
    static final ZoneId FUSO = ZoneId.systemDefault();

    // Tudo o que o Health Connect tem no período, já agrupado por dia
    static final class Fonte {
        final TreeMap<LocalDate, Double> hrv = new TreeMap<>(), repouso = new TreeMap<>(), respiracao = new TreeMap<>();
        final TreeMap<LocalDate, Double> pele = new TreeMap<>(), kcal = new TreeMap<>();
        final List<SleepSessionRecord> sonos = new ArrayList<>();
        final TreeMap<LocalDate, List<StepsRecord>> passos = new TreeMap<>();
        final TreeMap<LocalDate, List<HeartRateRecord.HeartRateSample>> fc = new TreeMap<>();
        final TreeMap<LocalDate, List<ExerciseSessionRecord>> exercicios = new TreeMap<>();
        final TreeMap<LocalDate, List<DistanceRecord>> distancias = new TreeMap<>();
        double peso = Double.NaN;
        final TreeMap<LocalDate, Double> pesos = new TreeMap<>();

        static Fonte buscar(Dados d, int dias) { return buscar(d, dias, dias); }

        // A frequência cardíaca é o que demora (quase 90% da leitura) e as notas de hoje só usam
        // os batimentos de hoje: abrir o app lê só estes, e completar() traz o resto depois.
        static Fonte buscarRapida(Dados d, int dias) { return buscar(d, dias, 0); }

        void completar(Dados d, int dias) {
            Instant ini = LocalDate.now(FUSO).minusDays(dias).atStartOfDay(FUSO).toInstant(), fim = LocalDate.now(FUSO).atStartOfDay(FUSO).toInstant();
            for (HeartRateRecord r : d.registros(HeartRateRecord.class, ini, fim))
                for (HeartRateRecord.HeartRateSample s : r.getSamples())
                    fc.computeIfAbsent(dia(s.getTime()), k -> new ArrayList<>()).add(s);
            for (List<HeartRateRecord.HeartRateSample> l : fc.values()) l.sort((a, b) -> a.getTime().compareTo(b.getTime()));
        }

        private static Fonte buscar(Dados d, int dias, int diasFc) {
            Fonte f = new Fonte();
            Instant fim = Instant.now(), ini = LocalDate.now(FUSO).minusDays(dias).atStartOfDay(FUSO).toInstant();
            Instant iniFc = LocalDate.now(FUSO).minusDays(diasFc).atStartOfDay(FUSO).toInstant();
            for (HeartRateVariabilityRmssdRecord r : d.registros(HeartRateVariabilityRmssdRecord.class, ini, fim))
                f.hrv.put(dia(r.getTime()), r.getHeartRateVariabilityMillis());
            for (RestingHeartRateRecord r : d.registros(RestingHeartRateRecord.class, ini, fim))
                f.repouso.put(dia(r.getTime()), (double) r.getBeatsPerMinute());
            for (RespiratoryRateRecord r : d.registros(RespiratoryRateRecord.class, ini, fim))
                f.respiracao.put(dia(r.getTime()), r.getRate());
            f.sonos.addAll(d.registros(SleepSessionRecord.class, ini, fim));
            for (StepsRecord r : d.registros(StepsRecord.class, ini, fim))
                f.passos.computeIfAbsent(dia(r.getStartTime()), k -> new ArrayList<>()).add(r);
            for (HeartRateRecord r : d.registros(HeartRateRecord.class, iniFc, fim))
                for (HeartRateRecord.HeartRateSample s : r.getSamples())
                    f.fc.computeIfAbsent(dia(s.getTime()), k -> new ArrayList<>()).add(s);
            for (List<HeartRateRecord.HeartRateSample> l : f.fc.values()) l.sort((a, b) -> a.getTime().compareTo(b.getTime()));
            for (DistanceRecord r : d.registros(DistanceRecord.class, ini, fim))
                f.distancias.computeIfAbsent(dia(r.getStartTime()), k -> new ArrayList<>()).add(r);
            for (ExerciseSessionRecord r : d.registros(ExerciseSessionRecord.class, ini, fim))
                f.exercicios.computeIfAbsent(dia(r.getStartTime()), k -> new ArrayList<>()).add(r);
            for (android.health.connect.datatypes.SkinTemperatureRecord r : d.registros(android.health.connect.datatypes.SkinTemperatureRecord.class, ini, fim)) {
                double soma = 0;
                int n = 0;
                for (android.health.connect.datatypes.SkinTemperatureRecord.Delta x : r.getDeltas()) { soma += x.getDelta().getInCelsius(); n++; }
                if (n > 0) f.pele.put(dia(r.getEndTime()), soma / n);
            }
            for (android.health.connect.datatypes.TotalCaloriesBurnedRecord r : d.registros(android.health.connect.datatypes.TotalCaloriesBurnedRecord.class, ini, fim))
                f.kcal.merge(dia(r.getStartTime()), r.getEnergy().getInCalories() / 1000, Double::sum);
            List<WeightRecord> pesos = d.registros(WeightRecord.class, ini, fim);
            if (!pesos.isEmpty()) f.peso = pesos.get(pesos.size() - 1).getWeight().getInGrams() / 1000;
            for (WeightRecord r : pesos) f.pesos.put(dia(r.getTime()), r.getWeight().getInGrams() / 1000);
            return f;
        }

        // Primeiro dia com algum dado (para não calcular histórico vazio)
        LocalDate primeiroDia() {
            LocalDate p = LocalDate.now(FUSO);
            for (TreeMap<LocalDate, ?> m : List.of(hrv, repouso, passos, fc)) if (!m.isEmpty() && m.firstKey().isBefore(p)) p = m.firstKey();
            for (SleepSessionRecord s : sonos) if (dia(s.getEndTime()).isBefore(p)) p = dia(s.getEndTime());
            return p;
        }
    }

    // Sinais vitais: o dia e a sua média
    static final class Sinal {
        double hoje = Double.NaN, base = Double.NaN, desvio = Double.NaN;
        int dias;          // dias com dado antes deste
        final List<Double> antes = new ArrayList<>();   // os valores dos dias anteriores (para a base do Pulsr)
        boolean tem() { return !Double.isNaN(hoje); }
    }

    static final class Fase { Instant ini, fim; int tipo; }

    // Um treino com a própria nota de esforço e os batimentos minuto a minuto
    static final class Treino {
        String nome, hora;
        long id;                    // início em ms (chave do esforço percebido)
        long minutos;
        double distanciaM;          // do Health durante o treino (0 se não houver)
        long passos;
        boolean forca;
        int fcMedia, fcMax, esforco;
        final double[] minZona = new double[6];
        double[] fcMinuto;          // NaN onde não houve medida
        long minMovimento;          // minutos do treino com passos registrados
        final List<Long> parciaisSeg = new ArrayList<>();   // segundos de cada km completo
        int queda1 = -1, queda2 = -1; // recuperação da FC: quanto caiu 1 e 2 min depois do fim (-1 = sem medida)
    }

    final LocalDate alvo;
    final boolean ehHoje;
    final Instant ini, fim;          // começo do dia e "agora" (ou fim do dia, se for passado)
    final Sinal hrv = new Sinal(), repouso = new Sinal(), respiracao = new Sinal(), pele = new Sinal();
    double kcalGasto = Double.NaN;         // calorias totais do dia (o que o relógio somou até agora)
    // Sono da noite que terminou neste dia
    boolean temSono;
    Instant deitou, levantou;
    long minDormindo, minNaCama, minProfundo, minRem, minLeve, minAcordado;
    int despertares;
    final List<Fase> fases = new ArrayList<>();
    double mediaSonoMin = Double.NaN;      // média das noites anteriores
    long necessidadeSonoMin = 480;         // quanto precisa dormir esta noite
    String horaDeitar, horaAcordarRef;     // sugestão para hoje
    double regularidadeMin = Double.NaN;   // variação típica do horário de deitar (min)
    int noitesRegularidade;
    // Atividade
    long passos;
    double carga;                          // pontos de carga (zonas de batimento + passos): só para os gráficos de carga
    double trimp;                          // TRIMP de Banister do dia (é dele que sai a nota de esforço, como no Pulsr)
    double[] trimpBloco;                   // TRIMP acumulado até cada bloco de 15 min (para a curva de energia)
    final double[] minZona = new double[6];// minutos em cada zona (0 = repouso … 5 = máxima)
    int fcMax, fcAgora = -1;
    double fcMaxIdade;
    final List<String> exercicios = new ArrayList<>();
    final List<Treino> treinos = new ArrayList<>();
    double peso = Double.NaN;
    // Ao longo do dia, em blocos de 15 min desde a meia-noite (NaN = sem dado)
    double[] fcBloco, estresseBloco, energiaBloco;
    int estresse = -1;                     // média do dia, 0–100
    int minEstresseAlto;
    // Agenda (só horários e quantidade, sem títulos)
    int eventos;
    String primeiroEvento, ultimoEvento;
    // Notas (0–100; -1 = sem dado)
    int recuperacao = -1, sono = -1, esforco = -1, energia = -1, energiaInicio = -1;
    int alvoMin, alvoMax;
    // Quanto cada parte pesou nas notas (para a tela de detalhe)
    double contribHrv, contribRepouso, contribResp, contribSono;
    double ptsDuracao, ptsEficiencia, ptsRestaurador, ptsDespertares;
    double cargaMuscular;                  // pontos dos treinos de força do dia (Forca)
    int diasDeDados;                       // para o aviso I18n.t("aprendendo você")
    int idade;

    final Context ctx;
    final Fonte f;

    Dia(Context c, Fonte f, LocalDate alvo) {
        ctx = c;
        this.f = f;
        this.alvo = alvo;
        ehHoje = alvo.equals(LocalDate.now(FUSO));
        ini = alvo.atStartOfDay(FUSO).toInstant();
        fim = ehHoje ? Instant.now() : alvo.plusDays(1).atStartOfDay(FUSO).toInstant();
        SharedPreferences p = c.getSharedPreferences("perfil", Context.MODE_PRIVATE);
        // Data de nascimento (idade certa todo ano); sem ela, a idade fixa ou 35
        String nasc = p.getString("nascimento", null);
        idade = nasc != null ? java.time.Period.between(LocalDate.parse(nasc), alvo).getYears() : p.getInt("idade", 35);
        fcMaxIdade = 208 - 0.7 * idade;
    }

    // Calcula tudo a partir da fonte (rápido; pode rodar para vários dias)
    Dia calcular() {
        diarios(hrv, f.hrv);
        diarios(repouso, f.repouso);
        diarios(respiracao, f.respiracao);
        diarios(pele, f.pele);
        kcalGasto = f.kcal.getOrDefault(alvo, Double.NaN);
        lerSono();
        for (StepsRecord s : f.passos.getOrDefault(alvo, List.of())) passos += s.getCount();
        calcularCarga(f.fc.getOrDefault(alvo, List.of()));
        for (ExerciseSessionRecord e : f.exercicios.getOrDefault(alvo, List.of())) {
            String nome = traduzir(e.getTitle() != null && e.getTitle().length() > 0 ? e.getTitle().toString() : I18n.t("Exercício"));
            exercicios.add(nome + " · " + Dados.duracao(Duration.between(e.getStartTime(), e.getEndTime())) + I18n.t(" às ") + hora(e.getStartTime()));
            Treino tr = treino(nome, e.getStartTime(), e.getEndTime());
            tr.forca = Forca.ehForca(e);
            treinos.add(tr);
        }
        peso = f.peso;
        cargaMuscular = Forca.pontosDoDia(Forca.sessoes(ctx, f, DIAS_BASE + 5), alvo);
        if (ehHoje) agenda();
        diasDeDados = Math.max(hrv.dias, Math.max(repouso.dias, sleepDias));
        calcularNotas();
        calcularCurvas();
        calcularSonoHoje();
        return this;
    }

    // O Health manda os nomes em inglês
    static String traduzir(String t) {
        switch (t.trim().toLowerCase(Locale.ROOT)) {
            case "walk": case "walking": return I18n.t("Caminhada");
            case "run": case "running": return I18n.t("Corrida");
            case "outdoor bike": case "bike": case "biking": case "cycling": return I18n.t("Bicicleta");
            case "workout": return I18n.t("Treino");
            case "weights": case "weightlifting": case "strength training": return I18n.t("Musculação");
            case "swim": case "swimming": return I18n.t("Natação");
            case "yoga": return I18n.t("Ioga");
            case "hike": case "hiking": return I18n.t("Trilha");
            case "elliptical": return I18n.t("Elíptico");
            case "treadmill": return I18n.t("Esteira");
            case "sport": return I18n.t("Esporte");
            default: return t;
        }
    }

    // O valor do dia (ou da véspera, se a noite caiu no dia anterior) e a mediana dos 30 dias antes
    void diarios(Sinal s, TreeMap<LocalDate, Double> porDia) {
        LocalDate ref = alvo;
        if (porDia.containsKey(alvo)) s.hoje = porDia.get(alvo);
        else if (porDia.containsKey(alvo.minusDays(1))) { s.hoje = porDia.get(alvo.minusDays(1)); ref = alvo.minusDays(1); }
        List<Double> antes = new ArrayList<>(porDia.subMap(ref.minusDays(DIAS_BASE), true, ref, false).values());
        s.antes.addAll(antes);
        s.dias = antes.size();
        if (!antes.isEmpty()) {
            s.base = mediana(antes);
            List<Double> desvios = new ArrayList<>();
            for (double x : antes) desvios.add(Math.abs(x - s.base));
            s.desvio = antes.size() >= 3 ? mediana(desvios) * 1.4826 : Double.NaN;
        }
    }

    int sleepDias;

    void lerSono() {
        // a noite deste dia = a sessão mais longa que terminou entre 18 h da véspera e o fim do dia
        Instant de = ini.minus(Duration.ofHours(6));
        SleepSessionRecord noite = null;
        List<Long> anteriores = new ArrayList<>();
        List<Integer> horasDeitar = new ArrayList<>();
        for (SleepSessionRecord s : f.sonos) {
            Instant e = s.getEndTime();
            if (!e.isBefore(de) && e.isBefore(fim)) {
                long m = dormindo(s);
                if (m < 16 * 60 && (noite == null || m > dormindo(noite))) noite = s;   // 16 h+ é registro quebrado
            } else if (e.isBefore(de) && e.isAfter(de.minus(Duration.ofDays(DIAS_BASE)))) {
                long m = dormindo(s);
                if (m > 120 && m < 16 * 60) {                      // fora disso é cochilo ou registro quebrado
                    anteriores.add(m);
                    // minutos desde as 18 h para o horário de deitar (para a regularidade)
                    int min = s.getStartTime().atZone(FUSO).getHour() * 60 + s.getStartTime().atZone(FUSO).getMinute();
                    horasDeitar.add((min - 18 * 60 + 1440) % 1440);
                }
            }
        }
        sleepDias = anteriores.size();
        if (!anteriores.isEmpty()) {
            double soma = 0;
            for (long x : anteriores) soma += x;
            mediaSonoMin = soma / anteriores.size();
        }
        if (noite == null) return;
        temSono = true;
        deitou = noite.getStartTime();
        levantou = noite.getEndTime();
        int minHoje = deitou.atZone(FUSO).getHour() * 60 + deitou.atZone(FUSO).getMinute();
        horasDeitar.add((minHoje - 18 * 60 + 1440) % 1440);
        noitesRegularidade = horasDeitar.size();
        if (horasDeitar.size() >= 2) {
            double m = 0;
            for (int x : horasDeitar) m += x;
            m /= horasDeitar.size();
            double v = 0;
            for (int x : horasDeitar) v += (x - m) * (x - m);
            regularidadeMin = Math.sqrt(v / horasDeitar.size());
        }
        minNaCama = Duration.between(deitou, levantou).toMinutes();
        for (SleepSessionRecord.Stage st : noite.getStages()) {
            long m = Duration.between(st.getStartTime(), st.getEndTime()).toMinutes();
            Fase fa = new Fase();
            fa.ini = st.getStartTime(); fa.fim = st.getEndTime(); fa.tipo = st.getType();
            fases.add(fa);
            switch (st.getType()) {
                case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_DEEP: minProfundo += m; break;
                case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_REM: minRem += m; break;
                case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_LIGHT:
                case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING: minLeve += m; break;
                case SleepSessionRecord.StageType.STAGE_TYPE_AWAKE:
                case SleepSessionRecord.StageType.STAGE_TYPE_AWAKE_IN_BED:
                case SleepSessionRecord.StageType.STAGE_TYPE_AWAKE_OUT_OF_BED:
                    minAcordado += m;
                    if (m >= 5) despertares++;
                    break;
            }
        }
        minDormindo = fases.isEmpty() ? minNaCama : minProfundo + minRem + minLeve;
    }

    static long dormindo(SleepSessionRecord s) {
        long m = 0;
        for (SleepSessionRecord.Stage st : s.getStages()) {
            int t = st.getType();
            if (t == SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING || t == SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_DEEP
                || t == SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_LIGHT || t == SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_REM)
                m += Duration.between(st.getStartTime(), st.getEndTime()).toMinutes();
        }
        return s.getStages().isEmpty() ? Duration.between(s.getStartTime(), s.getEndTime()).toMinutes() : m;
    }

    // Nota do treino: a mesma conta do esforço, só com os batimentos daquele intervalo
    Treino treino(String nome, Instant a, Instant b) {
        Treino t = new Treino();
        t.nome = nome;
        t.id = a.toEpochMilli();
        t.hora = hora(a);
        t.minutos = Math.max(1, Duration.between(a, b).toMinutes());
        t.fcMinuto = new double[(int) t.minutos];
        double[] soma = new double[t.fcMinuto.length];
        int[] cont = new int[t.fcMinuto.length];
        double rep = repousoRef(), pontos = 0, somaFc = 0;
        int n = 0;
        List<HeartRateRecord.HeartRateSample> am = f.fc.getOrDefault(alvo, List.of());
        double trimpTreino = trimp(am, a, b, rep, fcMaxIdade, sexoFeminino(ctx), null, null);
        for (int i = 0; i < am.size(); i++) {
            Instant ti = am.get(i).getTime();
            if (ti.isBefore(a) || ti.isAfter(b)) continue;
            long bpm = am.get(i).getBeatsPerMinute();
            double min = i + 1 < am.size() ? Math.min(5, Duration.between(ti, am.get(i + 1).getTime()).getSeconds() / 60.0) : 1;
            int z = zona((bpm - rep) / (fcMaxIdade - rep));
            t.minZona[z] += min;
            pontos += z * min;
            somaFc += bpm; n++;
            t.fcMax = (int) Math.max(t.fcMax, bpm);
            int m = (int) Math.min(t.fcMinuto.length - 1, Duration.between(a, ti).toMinutes());
            soma[m] += bpm; cont[m]++;
        }
        for (int m = 0; m < t.fcMinuto.length; m++) t.fcMinuto[m] = cont[m] > 0 ? soma[m] / cont[m] : Double.NaN;
        for (DistanceRecord r : f.distancias.getOrDefault(alvo, List.of()))
            if (!r.getStartTime().isBefore(a) && !r.getStartTime().isAfter(b)) t.distanciaM += r.getDistance().getInMeters();
        for (StepsRecord r : f.passos.getOrDefault(alvo, List.of()))
            if (!r.getStartTime().isBefore(a) && !r.getStartTime().isAfter(b)) t.passos += r.getCount();
        // parciais por km, pelos trechos de distância do relógio (sem GPS)
        List<DistanceRecord> trechos = new ArrayList<>();
        for (DistanceRecord r : f.distancias.getOrDefault(alvo, List.of()))
            if (!r.getStartTime().isBefore(a) && !r.getStartTime().isAfter(b)) trechos.add(r);
        trechos.sort((x, y) -> x.getStartTime().compareTo(y.getStartTime()));
        double acum = 0;
        long ultimoKm = 0;
        for (DistanceRecord r : trechos) {
            double m = r.getDistance().getInMeters();
            long segIni = Duration.between(a, r.getStartTime()).getSeconds(), segFim = Duration.between(a, r.getEndTime()).getSeconds();
            while (m > 0 && acum + m >= 1000 * (t.parciaisSeg.size() + 1)) {
                double falta = 1000 * (t.parciaisSeg.size() + 1) - acum;
                long naHora = segIni + Math.round((segFim - segIni) * falta / m);
                t.parciaisSeg.add(naHora - ultimoKm);
                ultimoKm = naHora;
            }
            acum += m;
        }
        // tempo em movimento: minutos do treino em que houve passos
        java.util.Set<Long> minutosComPasso = new java.util.HashSet<>();
        for (StepsRecord r : f.passos.getOrDefault(alvo, List.of())) {
            if (r.getCount() <= 0 || r.getEndTime().isBefore(a) || r.getStartTime().isAfter(b)) continue;
            long de = Math.max(0, Duration.between(a, r.getStartTime()).toMinutes()), ate = Math.min(t.minutos, Duration.between(a, r.getEndTime()).toMinutes());
            for (long x = de; x <= ate && x < t.minutos; x++) minutosComPasso.add(x);
        }
        t.minMovimento = minutosComPasso.size();
        t.fcMedia = n > 0 ? (int) Math.round(somaFc / n) : 0;
        t.esforco = esforcoDe(trimpTreino);
        // recuperação da FC: média do último minuto contra 1 e 2 min depois (amostra mais perto, até 25 s de folga)
        double fim = 0;
        int nf = 0;
        long[] perto = {Long.MAX_VALUE, Long.MAX_VALUE};
        int[] bpmDepois = {-1, -1};
        List<HeartRateRecord.HeartRateSample> todas = new ArrayList<>(am);
        todas.addAll(f.fc.getOrDefault(alvo.plusDays(1), List.of()));
        for (HeartRateRecord.HeartRateSample sm : todas) {
            Instant ti = sm.getTime();
            if (!ti.isBefore(b.minusSeconds(60)) && !ti.isAfter(b)) { fim += sm.getBeatsPerMinute(); nf++; }
            for (int k = 0; k < 2; k++) {
                long dist = Math.abs(Duration.between(b.plusSeconds(60L * (k + 1)), ti).getSeconds());
                if (dist <= 25 && dist < perto[k]) { perto[k] = dist; bpmDepois[k] = (int) sm.getBeatsPerMinute(); }
            }
        }
        if (nf > 0) {
            double fm = fim / nf;
            if (bpmDepois[0] > 0) t.queda1 = (int) Math.round(fm - bpmDepois[0]);
            if (bpmDepois[1] > 0) t.queda2 = (int) Math.round(fm - bpmDepois[1]);
        }
        return t;
    }

    double repousoRef() {
        return repouso.tem() ? repouso.hoje : !Double.isNaN(repouso.base) ? repouso.base : 62;
    }

    static int zona(double reserva) {
        return reserva < 0.3 ? 0 : reserva < 0.5 ? 1 : reserva < 0.6 ? 2 : reserva < 0.7 ? 3 : reserva < 0.8 ? 4 : 5;
    }

    // Esforço: minutos em cada zona (pela reserva de batimentos) com peso 1–5, mais os passos
    void calcularCarga(List<HeartRateRecord.HeartRateSample> am) {
        double rep = repousoRef();
        double pontos = 0;
        for (int i = 0; i < am.size(); i++) {
            long bpm = am.get(i).getBeatsPerMinute();
            fcMax = (int) Math.max(fcMax, bpm);
            double min = i + 1 < am.size()
                ? Math.min(5, Duration.between(am.get(i).getTime(), am.get(i + 1).getTime()).getSeconds() / 60.0) : 1;
            int z = zona((bpm - rep) / (fcMaxIdade - rep));
            minZona[z] += min;
            pontos += z * min;
        }
        if (!am.isEmpty()) fcAgora = (int) am.get(am.size() - 1).getBeatsPerMinute();
        carga = pontos + passos / 1000.0 * 2;
        trimpBloco = new double[24 * 60 / BLOCO_MIN];
        trimp = trimp(am, ini, fim, rep, fcMaxIdade, sexoFeminino(ctx), trimpBloco, ini);
    }

    // ---- fórmulas do Pulsr (github.com/0xCodez/pulsr, licença MIT) ----

    static boolean sexoFeminino(Context c) {
        return "f".equals(c.getSharedPreferences("perfil", Context.MODE_PRIVATE).getString("sexo", "m"));
    }

    // TRIMP de Banister minuto a minuto: falhas de até 10 min entre medidas são preenchidas em linha reta;
    // abaixo de 25% da reserva de batimentos conta como repouso. Se porBloco vier, guarda o acumulado
    // até cada bloco de 15 min contado a partir de inicioBlocos.
    static double trimp(List<HeartRateRecord.HeartRateSample> am, Instant de, Instant ate, double rep, double fcMax,
                        boolean feminino, double[] porBloco, Instant inicioBlocos) {
        double a = feminino ? 0.86 : 0.64, b = feminino ? 1.67 : 1.92, total = 0;
        HeartRateRecord.HeartRateSample ant = null;
        for (HeartRateRecord.HeartRateSample s : am) {
            Instant t = s.getTime();
            if (t.isBefore(de) || t.isAfter(ate)) { ant = null; continue; }
            int minutos = 1;
            double bpmAnt = s.getBeatsPerMinute();
            if (ant != null) {
                long gap = Duration.between(ant.getTime(), t).toMinutes();
                if (gap > 1 && gap <= 10) { minutos = (int) gap; bpmAnt = ant.getBeatsPerMinute(); }
                else if (gap < 1) minutos = 0;
            }
            for (int m = 0; m < minutos; m++) {
                double bpm = minutos == 1 ? s.getBeatsPerMinute() : bpmAnt + (s.getBeatsPerMinute() - bpmAnt) * (m + 1) / (double) minutos;
                double hrr = clamp((bpm - rep) / (fcMax - rep), 0, 1);
                if (hrr < 0.25) continue;
                total += hrr * a * Math.exp(b * hrr);
            }
            ant = s;
            if (porBloco != null) {
                int bl = (int) (Duration.between(inicioBlocos, t).toMinutes() / BLOCO_MIN);
                if (bl >= 0 && bl < porBloco.length) porBloco[bl] = total;
            }
        }
        if (porBloco != null) for (int i = 1; i < porBloco.length; i++) porBloco[i] = Math.max(porBloco[i], porBloco[i - 1]);
        return total;
    }

    // Nota de esforço 0–100 a partir do TRIMP (na escala de 0 a 21: 21 × (1 − e^(−TRIMP/125)))
    static int esforcoDe(double trimp) { return (int) Math.round(clamp(100 * (1 - Math.exp(-trimp / 125)), 0, 100)); }

    // O contrário: quanto TRIMP dá uma nota de esforço
    static double trimpDe(int pct) { return -125 * Math.log(1 - Math.min(99, Math.max(0, pct)) / 100.0); }

    // Base pessoal do Pulsr: média e desvio dos dias anteriores puxados para um valor de população,
    // com peso de 4 noites (assim os primeiros dias não dão notas extremas). Devolve {média, desvio}.
    static double[] encolher(List<Double> valores, double mediaPop, double dpPop) {
        double n = valores.size(), k = 4, soma = 0, var = 0;
        for (double v : valores) soma += v;
        double media = n > 0 ? soma / n : 0;
        for (double v : valores) var += (v - media) * (v - media);
        var = n > 1 ? var / (n - 1) : 0;
        double m = (n * media + k * mediaPop) / (n + k);
        double v2 = (Math.max(n - 1, 0) * var + k * dpPop * dpPop) / (Math.max(n - 1, 0) + k);
        return new double[]{m, Math.max(Math.sqrt(v2), dpPop * 0.35)};
    }

    static List<Double> logs(List<Double> l) {
        List<Double> r = new ArrayList<>();
        for (double x : l) if (x > 0) r.add(Math.log(x));
        return r;
    }

    double zRecHrv, zRecRep, zRecResp, zRecSono;   // partes da recuperação (para a tela de detalhe)

    // Estresse: batimento acima do repouso sem estar se mexendo (sem exercício e com poucos passos).
    // Energia: começa no valor da manhã e cai com o esforço e o estresse acumulados.
    void calcularCurvas() {
        int n = 24 * 60 / BLOCO_MIN;
        fcBloco = new double[n];
        estresseBloco = new double[n];
        energiaBloco = new double[n];
        double[] soma = new double[n];
        int[] cont = new int[n];
        double[] passosBloco = new double[n];
        boolean[] exercicio = new boolean[n];
        for (HeartRateRecord.HeartRateSample s : f.fc.getOrDefault(alvo, List.of())) {
            int b = bloco(s.getTime());
            if (b >= 0 && b < n) { soma[b] += s.getBeatsPerMinute(); cont[b]++; }
        }
        for (StepsRecord s : f.passos.getOrDefault(alvo, List.of())) {
            int b = bloco(s.getStartTime());
            if (b >= 0 && b < n) passosBloco[b] += s.getCount();
        }
        for (ExerciseSessionRecord e : f.exercicios.getOrDefault(alvo, List.of())) {
            for (int b = Math.max(0, bloco(e.getStartTime())); b <= Math.min(n - 1, bloco(e.getEndTime())); b++) exercicio[b] = true;
        }
        double rep = repousoRef();
        double somaE = 0;
        int contE = 0;
        Instant dormiuAte = temSono ? levantou : ini;
        int acordou = Math.max(0, bloco(dormiuAte));
        double gastoEsforco = 0, gastoEstresse = 0;
        int ultimo = ehHoje ? bloco(fim) : n - 1;
        for (int b = 0; b < n; b++) {
            fcBloco[b] = cont[b] > 0 ? soma[b] / cont[b] : Double.NaN;
            estresseBloco[b] = Double.NaN;
            energiaBloco[b] = Double.NaN;
            boolean dormindo = temSono && b < acordou;
            if (cont[b] > 0 && !dormindo && !exercicio[b] && passosBloco[b] < 150) {
                double e = clamp((fcBloco[b] - rep - 5) / (0.35 * (fcMaxIdade - rep)), 0, 1) * 100;
                estresseBloco[b] = e;
                somaE += e;
                contE++;
                if (e >= 67) minEstresseAlto += BLOCO_MIN;
            }
            if (cont[b] > 0) {
                int z = zona((fcBloco[b] - rep) / (fcMaxIdade - rep));
                gastoEsforco += z * BLOCO_MIN;
            }
            if (!Double.isNaN(estresseBloco[b])) gastoEstresse += estresseBloco[b] / 100 * BLOCO_MIN;
            if (energiaInicio >= 0 && b >= acordou && b <= ultimo) {
                double esf = esforcoDe(trimpBloco != null ? trimpBloco[b] : 0);
                energiaBloco[b] = clamp(energiaInicio - 0.5 * esf - 0.03 * gastoEstresse, 0, 100);
            }
        }
        if (contE >= 4) estresse = (int) Math.round(somaE / contE);
        if (energiaInicio >= 0) {
            double esf = esforco;
            energia = (int) Math.round(clamp(energiaInicio - 0.5 * esf - 0.03 * gastoEstresse, 0, 100));
        }
    }

    static double passosAte(double[] passos, int b) {
        double s = 0;
        for (int i = 0; i <= b; i++) s += passos[i];
        return s;
    }

    int bloco(Instant t) {
        return (int) (Duration.between(ini, t).toMinutes() / BLOCO_MIN);
    }

    // Quanto dormir esta noite e a que horas deitar
    long sonoBase, sonoExtraEsforco, sonoExtraDivida, sonoCochilos;
    long sonoAcordadoMin = 15;                                  // quanto costuma ficar acordado na cama

    // A necessidade cheia, antes da escolha de Ótimo / Bom / Mínimo
    long sonoCheio() { return Math.max(60, sonoBase + sonoExtraEsforco + sonoExtraDivida - sonoCochilos); }

    void calcularSonoHoje() {
        sonoBase = Ajustes.sonoMetaMin(ctx);                    // meta dos Ajustes (8 h)
        // Pulsr: esforço acima de 10 (de 21) pede 0,06 h por ponto; o débito das 3 últimas noites
        // (contra a meta, sem se acumular) soma 25%, até 1h30
        double e21 = esforco * 0.21;
        sonoExtraEsforco = e21 > 10 ? Math.round((e21 - 10) * 0.06 * 60) : 0;
        double debito = 0;
        for (int i = 0; i < 3; i++) {
            long m = sonoDaNoite(alvo.minusDays(i));
            if (m > 0) debito += Math.max(0, sonoBase - m);
        }
        sonoExtraDivida = Math.round(Math.min(debito * 0.25, 90));
        sonoCochilos = 0;
        List<Double> acordado = new ArrayList<>();
        Instant quinzeDias = fim.minus(Duration.ofDays(14));
        for (SleepSessionRecord s : f.sonos) {
            long m = dormindo(s);
            // cochilo = sono curto depois de levantar da noite principal
            if (temSono && m > 0 && m <= 180 && !s.getStartTime().isBefore(levantou) && s.getEndTime().isBefore(fim)) sonoCochilos += m;
            if (m > 120 && m < 16 * 60 && s.getEndTime().isAfter(quinzeDias) && s.getEndTime().isBefore(fim))
                acordado.add((double) Math.max(0, Duration.between(s.getStartTime(), s.getEndTime()).toMinutes() - m));
        }
        sonoAcordadoMin = acordado.isEmpty() ? 15 : Math.max(5, Math.min(60, Math.round(mediana(acordado))));
        long base = sonoCheio() * Planejador.alvo(ctx) / 100;
        necessidadeSonoMin = base;
        // o horário escolhido no planejador; sem ele, o de hoje (ou 06:45 se não houver noite registrada)
        String escolhido = Planejador.acordar(ctx);
        java.time.LocalTime acorda = escolhido != null ? java.time.LocalTime.parse(escolhido) : temSono ? levantou.atZone(FUSO).toLocalTime() : java.time.LocalTime.of(6, 45);
        horaAcordarRef = acorda.format(DateTimeFormatter.ofPattern("HH:mm"));
        long naCama = base + sonoAcordadoMin;                   // o sono mais o tempo que costuma passar acordado
        horaDeitar = acorda.minusMinutes(naCama).format(DateTimeFormatter.ofPattern("HH:mm"));
    }

    // Minutos dormidos na noite principal que terminou neste dia (0 sem registro)
    long sonoDaNoite(LocalDate d) {
        Instant de = d.atStartOfDay(FUSO).toInstant().minus(Duration.ofHours(6)), ate = d.plusDays(1).atStartOfDay(FUSO).toInstant();
        long melhor = 0;
        for (SleepSessionRecord s : f.sonos) {
            if (s.getEndTime().isBefore(de) || !s.getEndTime().isBefore(ate)) continue;
            long m = dormindo(s);
            if (m < 16 * 60 && m > melhor) melhor = m;
        }
        return melhor;
    }

    void agenda() {
        try {
            long agoraMs = System.currentTimeMillis(), fimMs = ini.plus(Duration.ofDays(1)).toEpochMilli();
            android.net.Uri.Builder b = CalendarContract.Instances.CONTENT_URI.buildUpon();
            android.content.ContentUris.appendId(b, ini.toEpochMilli());
            android.content.ContentUris.appendId(b, fimMs);
            try (Cursor c = ctx.getContentResolver().query(b.build(),
                new String[]{CalendarContract.Instances.BEGIN, CalendarContract.Instances.END, CalendarContract.Instances.ALL_DAY},
                null, null, CalendarContract.Instances.BEGIN)) {
                if (c == null) return;
                while (c.moveToNext()) {
                    if (c.getInt(2) == 1 || c.getLong(1) < agoraMs) continue;
                    eventos++;
                    if (primeiroEvento == null) primeiroEvento = hora(Instant.ofEpochMilli(c.getLong(0)));
                    ultimoEvento = hora(Instant.ofEpochMilli(c.getLong(1)));
                }
            }
        } catch (Exception ignored) {
            // sem permissão de agenda: segue sem
        }
    }

    // ---- notas ----

    void calcularNotas() {
        // Sono: duração (50), eficiência (20), sono restaurador profundo+REM (20), despertares (10)
        if (temSono && minDormindo > 0) {
            ptsDuracao = Math.min(1, minDormindo / (double) Ajustes.sonoMetaMin(ctx)) * 50;
            ptsEficiencia = clamp((minDormindo / (double) Math.max(1, minNaCama) - 0.75) / 0.20, 0, 1) * 20;
            ptsRestaurador = fases.isEmpty() ? 12 : Math.min(1, (minProfundo + minRem) / (double) minDormindo / 0.40) * 20;
            ptsDespertares = Math.max(0, 10 - 2 * despertares);
            sono = (int) Math.round(clamp(ptsDuracao + ptsEficiencia + ptsRestaurador + ptsDespertares, 1, 100));
        }
        // Recuperação (Pulsr): z-scores contra a base pessoal encolhida (HRV em log), pesos 55/25/5/15,
        // e uma curva logística: 100 / (1 + e^-(1,25·z + 0,35))
        if (hrv.tem()) {
            double[] bH = encolher(logs(hrv.antes), Math.log(45), 0.30);
            double[] bR = encolher(repouso.antes, 60, 5);
            double[] bS = encolher(respiracao.antes, 15, 1);
            zRecHrv = clamp((Math.log(hrv.hoje) - bH[0]) / bH[1], -3, 3);
            double comp = 0.55 * zRecHrv, peso = 0.55;
            zRecRep = zRecResp = zRecSono = 0;
            if (repouso.tem()) { zRecRep = -clamp((repouso.hoje - bR[0]) / bR[1], -3, 3); comp += 0.25 * zRecRep; peso += 0.25; }
            if (respiracao.tem()) { zRecResp = -clamp(Math.abs((respiracao.hoje - bS[0]) / bS[1]), 0, 3); comp += 0.05 * zRecResp; peso += 0.05; }
            if (sono >= 0) { zRecSono = clamp((sono / 100.0 - 0.85) / 0.12, -3, 2); comp += 0.15 * zRecSono; peso += 0.15; }
            comp /= peso;
            recuperacao = (int) Math.round(clamp(100 / (1 + Math.exp(-(1.25 * comp + 0.35))), 1, 99));
            // quanto cada parte puxou (pontos aproximados em torno de 50, para as barras do detalhe)
            double esc = 25 / peso;
            contribHrv = esc * 0.55 * zRecHrv;
            contribRepouso = esc * 0.25 * zRecRep;
            contribResp = esc * 0.05 * zRecResp;
            contribSono = esc * 0.15 * zRecSono;
        }
        // Esforço: curva que satura (cada ponto vale menos quanto mais cansado o dia)
        esforco = esforcoDe(trimp);
        // Esforço ideal para o dia, pela recuperação (Pulsr: 14–18 verde, 10–14 amarelo, 4–10 vermelho, de 21)
        int rec = recuperacao >= 0 ? recuperacao : 50;
        if (rec >= 67) { alvoMin = 67; alvoMax = 86; } else if (rec >= 34) { alvoMin = 48; alvoMax = 67; } else { alvoMin = 19; alvoMax = 48; }
        // Energia da manhã: recuperação e sono (o gasto do dia entra em calcularCurvas)
        if (recuperacao >= 0 || sono >= 0) {
            energiaInicio = (int) Math.round(0.65 * (recuperacao >= 0 ? recuperacao : sono) + 0.35 * (sono >= 0 ? sono : recuperacao));
        }
    }

    // Esforço na escala de 0 a 21 (a nota de 0 a 100 guardada, proporcional)
    static String e21(int pct) { return pct < 0 ? "—" : String.format(I18n.local, "%.1f", pct * 0.21); }

    // Estresse mais recente na escala de 0 a 3 (NaN sem dado)
    double estresseAgora() {
        if (estresseBloco == null) return Double.NaN;
        for (int i = estresseBloco.length - 1; i >= 0; i--) if (!Double.isNaN(estresseBloco[i])) return estresseBloco[i] * 3 / 100;
        return Double.NaN;
    }

    // Fatores do sono em %, -1 sem dado
    int fatorHoras() { return temSono ? (int) Math.round(Math.min(100, 100.0 * minDormindo / Math.max(1, Ajustes.sonoMetaMin(ctx)))) : -1; }
    int fatorRegularidade() { return Double.isNaN(regularidadeMin) ? -1 : (int) Math.round(clamp(100 - regularidadeMin * 100 / 90, 0, 100)); }
    int fatorEficiencia() { return temSono ? (int) Math.round(Math.min(100, 100.0 * minDormindo / Math.max(1, minNaCama))) : -1; }

    // Parte do sono (depois da meia-noite) com o batimento 25% ou mais acima do repouso
    int fatorEstresseSono() {
        if (!temSono) return -1;
        double limite = repousoRef() * 1.25;
        int alto = 0, n = 0;
        for (HeartRateRecord.HeartRateSample s : f.fc.getOrDefault(alvo, List.of())) {
            if (s.getTime().isBefore(deitou) || s.getTime().isAfter(levantou)) continue;
            n++;
            if (s.getBeatsPerMinute() > limite) alto++;
        }
        return n == 0 ? -1 : Math.round(100f * alto / n);
    }

    // Resumo do dia para o histórico (gráficos de 7 e 30 dias)
    JSONObject paraHistorico() {
        JSONObject o = new JSONObject();
        try {
            o.put("rec", recuperacao); o.put("sono", sono); o.put("esf", esforco); o.put("ene", energia); o.put("est", estresse);
            if (hrv.tem()) o.put("hrv", hrv.hoje);
            if (repouso.tem()) o.put("rep", repouso.hoje);
            if (respiracao.tem()) o.put("resp", respiracao.hoje);
            if (pele.tem()) o.put("pele", Math.round(pele.hoje * 100) / 100.0);
            if (!Double.isNaN(kcalGasto)) o.put("kcal", Math.round(kcalGasto));
            if (temSono) { o.put("dorm", minDormindo); o.put("deitou", hora(deitou)); o.put("acordou", hora(levantou)); }
            o.put("passos", passos);
            o.put("carga", Math.round(carga));
            o.put("trimp", Math.round(trimp * 10) / 10.0);
            for (int z = 1; z < 6; z++) o.put("z" + z, Math.round(minZona[z]));
            o.put("musc", Math.round(cargaMuscular));
            if (f.pesos.containsKey(alvo)) o.put("peso", Math.round(f.pesos.get(alvo) * 10) / 10.0);
        } catch (Exception ignored) {
        }
        return o;
    }

    // Tudo o que a IA recebe: só números e horários (sem nome, sem títulos da agenda)
    JSONObject resumo() {
        JSONObject o = new JSONObject();
        try {
            o.put("data", alvo.toString());
            o.put("agora", hora(Instant.now()));
            o.put("idade", idade);
            o.put("dias_de_historico", diasDeDados);
            o.put("aprendendo", diasDeDados < DIAS_CALIBRAR);
            JSONObject n = new JSONObject();
            if (pele.tem()) n.put("temperatura_pele_desvio_c", Math.round(pele.hoje * 10) / 10.0);
            if (!Double.isNaN(kcalGasto)) n.put("calorias_gastas_ate_agora", Math.round(kcalGasto));
            n.put("recuperacao", recuperacao); n.put("sono", sono); n.put("esforco_0_a_21", e21(esforco)); n.put("energia", energia);
            if (estresse >= 0) n.put("estresse_medio_0_a_3", Math.round(estresse * 3 / 10.0) / 10.0);
            if (!Double.isNaN(estresseAgora())) n.put("estresse_agora_0_a_3", Math.round(estresseAgora() * 10) / 10.0);
            n.put("meta_esforco_hoje_0_a_21", e21(alvoMin) + "–" + e21(alvoMax));
            o.put("notas_0a100", n);
            o.put("hrv_ms", sinal(hrv));
            o.put("fc_repouso_bpm", sinal(repouso));
            o.put("respiracao_rpm", sinal(respiracao));
            if (temSono) {
                JSONObject s = new JSONObject();
                s.put("deitou", hora(deitou)); s.put("acordou", hora(levantou));
                s.put("dormindo_min", minDormindo); s.put("na_cama_min", minNaCama);
                s.put("profundo_min", minProfundo); s.put("rem_min", minRem); s.put("leve_min", minLeve);
                s.put("acordado_min", minAcordado); s.put("despertares", despertares);
                if (!Double.isNaN(mediaSonoMin)) s.put("media_noites_anteriores_min", Math.round(mediaSonoMin));
                if (!Double.isNaN(regularidadeMin)) s.put("variacao_horario_deitar_min", Math.round(regularidadeMin));
                o.put("sono_ultima_noite", s);
            }
            JSONObject hj = new JSONObject();
            hj.put("precisa_dormir", Health.horas(necessidadeSonoMin));
            hj.put("deitar_as", horaDeitar);
            hj.put("para_acordar_as", horaAcordarRef);
            o.put("sono_esta_noite", hj);
            JSONObject a = new JSONObject();
            a.put("passos", passos); a.put("fc_max_hoje", fcMax);
            a.put("min_estresse_alto", minEstresseAlto);
            org.json.JSONArray z = new org.json.JSONArray();
            for (int i = 1; i < 6; i++) z.put(Math.round(minZona[i]));
            a.put("min_zonas_1a5", z);
            org.json.JSONArray tr = new org.json.JSONArray();
            for (Treino t : treinos) tr.put(new JSONObject().put("nome", t.nome).put("inicio", t.hora).put("min", t.minutos)
                .put("fc_media", t.fcMedia).put("fc_max", t.fcMax).put("esforco_0_a_21", e21(t.esforco)));
            a.put("treinos", tr);
            o.put("atividade_hoje", a);
            if (!Double.isNaN(peso)) o.put("peso_kg", Math.round(peso * 10) / 10.0);
            JSONObject ag = new JSONObject();
            ag.put("compromissos_restantes_hoje", eventos);
            if (primeiroEvento != null) { ag.put("proximo_inicio", primeiroEvento); ag.put("ultimo_termina", ultimoEvento); }
            o.put("agenda", ag);
        } catch (Exception ignored) {
        }
        return o;
    }

    static JSONObject sinal(Sinal s) throws org.json.JSONException {
        JSONObject o = new JSONObject();
        if (s.tem()) o.put("hoje", Math.round(s.hoje * 10) / 10.0);
        if (!Double.isNaN(s.base)) o.put("sua_media", Math.round(s.base * 10) / 10.0);
        o.put("dias_na_media", s.dias);
        return o;
    }

    static LocalDate dia(Instant t) { return t.atZone(FUSO).toLocalDate(); }

    static double misturar(double pessoal, double referencia, double w) {
        return Double.isNaN(pessoal) ? referencia : pessoal * w + referencia * (1 - w);
    }

    static double nz(double v, double padrao) { return Double.isNaN(v) ? padrao : v; }

    static double clamp(double v, double a, double b) { return Math.max(a, Math.min(b, v)); }

    static double mediana(List<Double> l) {
        List<Double> c = new ArrayList<>(l);
        Collections.sort(c);
        int n = c.size();
        return n % 2 == 1 ? c.get(n / 2) : (c.get(n / 2 - 1) + c.get(n / 2)) / 2;
    }

    static String hora(Instant t) {
        return t.atZone(FUSO).format(DateTimeFormatter.ofPattern("HH:mm", Locale.ROOT));
    }
}
