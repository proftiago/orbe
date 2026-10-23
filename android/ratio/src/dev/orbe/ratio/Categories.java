package dev.orbe.ratio;

import android.content.pm.ApplicationInfo;

/** Categorias da Biblioteca de Apps: palavras no nome do pacote e, se não achar, a categoria do Android. */
final class Categories {
    private static final String[][] RULES = {
        {"IA", "openai", "anthropic", "perplexity", "grok", "apps.bard", "gemini", "copilot"},
        {"Social", "whatsapp", "telegram", "cherrygram", "instagram", "facebook", "twitter", "discord",
            "musically", "kwai", "substack", "patreon", "tachyon", "threads", "reddit", "linkedin", "snapchat"},
        {"Finanças", "itau", "bradesco", "c6bank", "intermedium", "caixa", "fgts", "mercadopago", "nubank",
            "nbu.paisa", "walletnfcrel", "picpay", "infinitepay", "cloudwalk", "serasa", "billingpay", "paypal",
            "buymeacoffee", "santander", "inter."},
        {"Compras", "shopee", "mercadolibre", "mshop", "bomnegocio", "petlove", "supercompras", "mercafacil",
            "muambator", "crmbonus", "valedesconto", "tid.enjoy", "aliexpress", "shein", "temu", "magalu"},
        {"Comida", "ifood", "burgerking", "mcdonalds", "foodtosave", "airfryer", "receitas", "rappi"},
        {"Viagem", "ubercab", "taxis99", "waze", "apps.maps", "easyvan", "obvia", "apparquibav", "airbnb", "booking"},
        {"Entretenimento", "netflix", "disney", "globo", "crunchyroll", "wbd.stream", "avod", "youtube", "appletv",
            "android.videos", "spotify", "ahshow", "storm.lightning", "coloros.video", "kindle", "apps.books",
            "mangeek", "twitch", "deezer"},
        {"Saúde e fitness", "fitbit", "shealth", "yazio", "myfitnesspal", "elfie", "huami", "healthdata",
            "sonarapp", "vorafitness", "amil", "simplehealth", "strava"},
        {"Produtividade", "apps.docs", "notion", "obsidian", "android.keep", "apps.tasks", "calendar", "cron.",
            "calcom", "android.gm", "wps", "camscanner", "drivesync", "github", "paidtasks", "outlook", "office",
            "jwlibrary", "scaaluno"},
        {"Jogos", ".game", "games", "ea.gp", "fortnite", "king.", "konami", "netease", "mahjong", "busjam",
            "merge", "oakever", "brainiton", "soccer", "xboxone", "puzzle", "solitaire", "fugo"},
        {"Utilitários", "calculator", "nbu.files", "rarlab", "cpu_z", "rulering", "bestlevel", "integritycheck",
            "rikka.appops", "kdeconnect", "tailscale", "ntfy", "pushover", "authenticator", "remote", "flud",
            "speedtest", "wallpaper", "walls", "walpy", "backdrops", "keymate", "unsplash", "zyper", "weather",
            "yoshi.rain", "melody", "watchmanager", "wearable", "bip6", "btcontrol", "earphone", "easymover",
            "appmanager", "chromecast", "apps.adm", "batteryguru", "pdfviewer", "lens", "ar.core", "htms",
            "membership", "clouddpc", "verifier", "safetycore", "contactkeys", "searchselector", "accessibility",
            "marvin", "soundamplifier", "hearing", "voiceaccess", "switchaccess", "resukisu", "sukisu"},
    };

    static String of(ApplicationInfo ai, String pkg) {
        String p = pkg.toLowerCase();
        for (String[] r : RULES)
            for (int i = 1; i < r.length; i++)
                if (p.contains(r[i])) return r[0];
        if (ai != null) switch (ai.category) {
            case ApplicationInfo.CATEGORY_GAME: return "Jogos";
            case ApplicationInfo.CATEGORY_AUDIO:
            case ApplicationInfo.CATEGORY_VIDEO: return "Entretenimento";
            case ApplicationInfo.CATEGORY_IMAGE: return "Criatividade";
            case ApplicationInfo.CATEGORY_SOCIAL: return "Social";
            case ApplicationInfo.CATEGORY_NEWS: return "Notícias";
            case ApplicationInfo.CATEGORY_MAPS: return "Viagem";
            case ApplicationInfo.CATEGORY_PRODUCTIVITY: return "Produtividade";
            case ApplicationInfo.CATEGORY_ACCESSIBILITY: return "Utilitários";
        }
        if (ai != null && (ai.flags & ApplicationInfo.FLAG_SYSTEM) != 0) return "Utilitários";
        return "Outros";
    }
}
