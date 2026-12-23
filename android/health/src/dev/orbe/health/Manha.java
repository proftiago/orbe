package dev.orbe.health;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.job.JobInfo;
import android.app.job.JobParameters;
import android.app.job.JobScheduler;
import android.app.job.JobService;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;

import java.time.LocalDate;
import java.time.LocalTime;

// Rotina de hora em hora (JobScheduler, sobrevive a reinícios):
// - entre 5h e 12h, assim que a noite chega do app Health, manda o resumo da
//   manhã (notificação com as notas e uma frase da IA), uma vez por dia;
// - a cada 3 h, recalcula para o widget e o histórico ficarem em dia.
public class Manha extends JobService {
    static final int JOB = 1;
    static final String CANAL = "manha";

    static void agendar(Context c) {
        JobScheduler js = c.getSystemService(JobScheduler.class);
        if (js.getPendingJob(JOB) != null) return;
        js.schedule(new JobInfo.Builder(JOB, new ComponentName(c, Manha.class))
            .setPeriodic(60 * 60 * 1000L)
            .setPersisted(true)
            .build());
    }

    @Override
    public boolean onStartJob(JobParameters params) {
        new Thread(() -> {
            try { rodar(this); } catch (Exception ignored) { }
            jobFinished(params, false);
        }).start();
        return true;
    }

    @Override
    public boolean onStopJob(JobParameters params) { return true; }

    static void rodar(Context c) {
        I18n.iniciar(c);
        SharedPreferences p = c.getSharedPreferences("manha", MODE_PRIVATE);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        int hora = LocalTime.now().getHour();
        boolean janela = Ajustes.resumoManha(c) && hora >= 5 && hora < 12 && !hoje.toString().equals(p.getString("enviado", ""));
        long agora = System.currentTimeMillis();
        boolean widget = agora - p.getLong("widget", 0) > 3 * 3600_000L;

        // 21h–23h: lembrete do diário, se hoje ainda não foi marcado nada
        int hl = Ajustes.horaLembrete(c);
        if (Ajustes.lembreteDiario(c) && hora >= hl && hora < hl + 2 && !hoje.toString().equals(p.getString("lembrete", ""))) {
            org.json.JSONArray marc = Diario.ler(c, "diario.json").get(hoje);
            if (marc == null || marc.length() == 0) {
                avisar(c, 11, I18n.t("Como foi o seu dia?"), I18n.t("Marque no diário em 10 segundos: café, treino, humor… É assim que o app descobre o que mexe com você."), 3, false);
            }
            p.edit().putString("lembrete", hoje.toString()).apply();
        }
        // Plano de emagrecimento: proteína baixa à tarde e relatório de domingo
        try { Emagrecer.avisos(c, hora, p, hoje); } catch (Exception ignored) { }
        // Fotos de comparação (frente, lado e costas): a partir de 06/01/2027, a cada 14 dias, de manhã
        LocalDate fotos = LocalDate.of(2027, 1, 6);
        if (!hoje.isBefore(fotos) && java.time.temporal.ChronoUnit.DAYS.between(fotos, hoje) % 14 == 0
            && hora >= 7 && hora < 12 && !hoje.toString().equals(p.getString("fotos", ""))) {
            avisar(c, 16, I18n.t("Dia das fotos de comparação"), I18n.t("Frente, lado e costas, com a mesma luz e a mesma roupa das outras vezes. Em jejum, logo depois de acordar."), 0, false);
            p.edit().putString("fotos", hoje.toString()).apply();
        }
        if (!janela && !widget) return;

        Dados dados = new Dados(c);
        if (!dados.permissoesFaltando().isEmpty() && dados.permissoesFaltando().size() == Dados.todasPermissoes().length) return;
        Dia.Fonte f = Dia.Fonte.buscar(dados, Dia.DIAS_BASE + 5);
        Dia d = new Dia(c, f, hoje).calcular();
        Historico.atualizar(c, f, d);
        Recordes.verificarNovos(c);
        Widget.atualizar(c, d);
        p.edit().putLong("widget", agora).apply();

        // Treino que acabou nas últimas 3 h sem resposta: pergunta como foi (uma vez por treino)
        for (Dia.Treino tr : d.treinos) {
            long fim = tr.id + tr.minutos * 60_000L;
            String chave = "perguntou" + tr.id;
            if (Ajustes.perguntaTreino(c) && agora - fim < 3 * 3600_000L && agora > fim && Diario.percebido(c, tr.id) == 0 && !p.getBoolean(chave, false)) {
                avisar(c, 12, I18n.t("Como foi a ") + tr.nome.toLowerCase(java.util.Locale.ROOT) + "?",
                    Health.horas(tr.minutos) + I18n.t(" às ") + tr.hora + I18n.t(". Toque para dizer se foi leve ou pesado."), 0, false);
                p.edit().putBoolean(chave, true).apply();
            }
        }

        // Esforço acima da meta: avisa a hora de deitar enquanto ainda dá tempo (uma vez por dia)
        if (Ajustes.avisoEsforco(c) && d.esforco > d.alvoMax && !hoje.toString().equals(p.getString("aviso_esforco", "")) && !Planejador.passou(d)) {
            avisar(c, 14, I18n.t("Esforço alto hoje: ") + Dia.e21(d.esforco),
                I18n.t("Seu corpo pede mais recuperação. Deite às ") + d.horaDeitar + I18n.t(" e durma ") + Health.horas(d.necessidadeSonoMin) + I18n.t(" para acordar às ") + d.horaAcordarRef + ".", 0, false);
            p.edit().putString("aviso_esforco", hoje.toString()).apply();
        }

        // VFC muito abaixo do seu normal: alerta uma vez por dia
        if (Ajustes.alertaSaude(c) && Saude.vfcBaixa(d) && !hoje.toString().equals(p.getString("aviso_vfc", ""))) {
            avisar(c, 15, I18n.t("VFC muito baixa hoje"), Saude.textoAlerta(d), 0, false);
            p.edit().putString("aviso_vfc", hoje.toString()).apply();
        }

        // a noite já chegou e acordou hoje: hora do resumo
        if (janela && d.temSono && Dia.dia(d.levantou).equals(hoje)) {
            String frase = null;
            IA ia = new IA(c);
            if (ia.chave() != null && Ajustes.iaAtiva(c)) {
                try {
                    org.json.JSONObject per = Perspectiva.deHoje(c);
                    if (per == null) per = Perspectiva.gerar(c, ia, d, Historico.ler(c));
                    frase = Perspectiva.paraAviso(per);
                } catch (Exception ignored) {
                }
            }
            if (frase == null || frase.isEmpty()) frase = I18n.t("Meta de esforço hoje: ") + Dia.e21(d.alvoMin) + "–" + Dia.e21(d.alvoMax) + I18n.t(". Deite às ") + d.horaDeitar + ".";
            notificar(c, d, Health.limparMarkdown(frase));
            p.edit().putString("enviado", hoje.toString()).apply();
        }
    }

    // Aviso simples que abre uma aba do app
    static void avisar(Context c, int id, String titulo, String texto, int aba, boolean ontem) {
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        NotificationChannel ch = new NotificationChannel("lembretes", "Lembretes", NotificationManager.IMPORTANCE_DEFAULT);
        ch.setDescription(I18n.t("Lembrete do diário e pergunta depois do treino"));
        nm.createNotificationChannel(ch);
        Intent abrir = new Intent(c, Health.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("aba", aba).putExtra("ontem", ontem);
        nm.notify(id, new Notification.Builder(c, "lembretes")
            .setSmallIcon(R.drawable.notificacao)
            .setColor(Tema.SONO)
            .setContentTitle(titulo)
            .setContentText(texto)
            .setStyle(new Notification.BigTextStyle().bigText(texto))
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(c, id, abrir, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT))
            .build());
    }

    static void notificar(Context c, Dia d, String frase) {
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        NotificationChannel ch = new NotificationChannel(CANAL, "Resumo da manhã", NotificationManager.IMPORTANCE_DEFAULT);
        ch.setDescription(I18n.t("As notas do dia e um conselho da IA quando você acorda"));
        nm.createNotificationChannel(ch);
        String titulo = I18n.t("Bom dia · Recuperação ") + (d.recuperacao < 0 ? "—" : d.recuperacao + "%") + I18n.t(" · Sono ") + (d.sono < 0 ? "—" : d.sono + "%");
        Intent abrir = new Intent(c, Health.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("aba", 0).putExtra("panorama", true);
        Notification n = new Notification.Builder(c, CANAL)
            .setSmallIcon(R.drawable.notificacao)
            .setColor(Tema.RECUPERACAO)
            .setContentTitle(titulo)
            .setContentText(frase)
            .setStyle(new Notification.BigTextStyle().bigText(frase))
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(c, 1, abrir, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT))
            // botão para marcar o diário de ontem (o que aconteceu antes desta noite)
            .addAction(new Notification.Action.Builder(null, I18n.t("Marcar o diário de ontem"), PendingIntent.getActivity(c, 2,
                new Intent(c, Health.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    .putExtra("aba", 3).putExtra("ontem", true), PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT)).build())
            .build();
        nm.notify(10, n);
    }
}
