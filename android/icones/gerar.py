#!/usr/bin/env python3
"""Gera os ícones do pacote Orbe Ícones a partir da tabela APPS.

Cada app vira 3 drawables (igual ao Vora): <nome>_fundo (degradê da cor do app), <nome>_frente
(símbolo branco: glifo da Nerd Font ou sigla em Inter ExtraBold) e <nome> (adaptive-icon com
background/foreground/monochrome). Também reescreve res/xml/appfilter.xml e res/xml/drawable.xml.

Uso: <venv com fonttools>/python gerar.py        (o Vora, feito à mão, é mantido)
Para incluir um app novo: acrescente uma linha em APPS e rode de novo + ./build.sh install
"""
import colorsys, io, os, re, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

ROOT = os.path.dirname(os.path.abspath(__file__))
DRAW = os.path.join(ROOT, "res", "drawable")
NERD = "/usr/share/fonts/TTF/JetBrainsMonoNerdFontMono-Bold.ttf"
INTER = os.path.expanduser("~/.local/share/fonts/orbe-clock/Inter[opsz,wght].ttf")

# componente: (símbolo, cor)   símbolo = nome do glifo da Nerd Font, ou "T:texto" para sigla
APPS = {
    "air.br.com.sueca.mobile/.AIRAppEntry": ("md-cards_spade", "#2E7D4F"),
    "ai.x.grok/.main.GrokActivity": ("T:Grok", "#2B2B2B"),
    "app.cordaya.android/com.rachit.healthdashboard.dashboard.DashboardActivity": ("md-heart_pulse", "#E5484D"),
    "appyweather.appyweather/com.appyweather.appyweather.android.MainActivity": ("md-weather_partly_cloudy", "#3BA3F5"),
    "br.com.amil.beneficiarios/br.com.amil.uhg.MainActivity": ("T:amil", "#1F4AA8"),
    "br.com.billingpay.app.pf/.MainActivity": ("md-receipt", "#13A38A"),
    "br.com.bradesco.cartoes/.kEpsEbDftncEo": ("md-credit_card", "#CC092F"),
    "br.com.brainweb.ifood/.AppIcon": ("T:ifood", "#EA1D2C"),
    "br.com.intermedium/.splash.SplashActivity": ("T:inter", "#FF7A00"),
    "br.com.linkfull/.SplashActivity": ("md-link_variant", "#1E9BD7"),
    "br.com.petlove.petlove/.refactor.ui.shared.activity.SplashActivity": ("md-paw", "#7B3FE4"),
    "br.com.vivo/.MainActivity": ("T:vivo", "#660099"),
    "br.gov.caixa.fgts.trabalhador/.ui.login.compose.SplashFgtsActivity": ("T:FGTS", "#005CA9"),
    "com.amazon.avod.thirdpartyclient/.LauncherActivity": ("T:prime", "#00A8E1"),
    "com.amazon.dee.app/.icon_alias.ClassicIconAlias": ("md-chat_outline", "#00B7E8"),
    "com.amazon.kindle/.UpgradePage": ("md-book_open_variant", "#22313F"),
    "com.amazon.mp3/.client.activity.LauncherActivity": ("md-music_note", "#1BB3C2"),
    "com.amazon.mShop.android.shopping/com.amazon.mShop.home.HomeActivity": ("fa-amazon", "#232F3E"),
    "com.android.axion.sandbox/.MainActivity": ("md-flask", "#5C6B7A"),
    "com.android.camera/.Camera": ("md-camera", "#3D4450"),
    "com.android.chrome/com.google.android.apps.chrome.Main": ("md-google_chrome", "#4285F4"),
    "com.android.dialer/.main.impl.MainActivity": ("md-phone", "#1E9E55"),
    "com.android.documentsui/.LauncherActivity": ("md-folder", "#3B82F6"),
    "com.android.gamebar/.GameBarLauncher": ("md-gamepad_variant", "#7C4DFF"),
    "com.android.settings/.Settings": ("md-cog", "#5B6472"),
    "com.android.stk/.StkMain": ("md-sim", "#5B6472"),
    "com.android.vending/.AssetBrowserActivity": ("md-google_play", "#01875F"),
    "com.anthropic.claude/.mainactivity.MainActivity": ("md-asterisk", "#D97757"),
    "com.backdrops.wallpapers/.WelcomeActivity": ("md-wallpaper", "#4F46E5"),
    "com.barryzea.unsplashapp/.ui.view.MainActivity": ("md-image", "#2B2B2B"),
    "com.beehomie.beewalls/.presentation.main.MainActivity": ("md-image_filter_hdr", "#E9A800"),
    "com.bradesco/br.com.bradesco.integrador.splash.SplashIconDefault": ("md-bank", "#CC092F"),
    "com.c6bank.app/com.c6bank.android.ui.feature.intro.IntroActivity": ("T:C6", "#242424"),
    "com.cerveceriamodelo.modelonow/.MainActivity": ("md-beer", "#C9961A"),
    "com.chiller3.bcr/.settings.SettingsActivityLauncher": ("md-record_circle", "#D93A3A"),
    "com.chipsea.btcontrol.en/com.chipsea.shell.MainActivity": ("md-scale_bathroom", "#14A3A3"),
    "com.cpuid.cpu_z/.MainActivity": ("md-chip", "#2D5BA8"),
    "com.crunchyroll.crunchyroid/com.ellation.crunchyroll.presentation.startup.StartupActivity": ("T:CR", "#F47521"),
    "com.discord/.main.MainDefault": ("fa-discord", "#5865F2"),
    "com.disney.disneyplus/com.bamtechmedia.dominguez.main.MainActivity": ("T:D+", "#0E3A8C"),
    "com.ekstech.ekaza/com.smart.ThingSplashActivity": ("md-home_automation", "#0FA3A3"),
    "com.epicoro.castleclashers/com.google.firebase.MessagingUnityPlayerActivity": ("md-castle", "#8B5E34"),
    "com.facebook.katana/.LoginActivity": ("fa-facebook_f", "#1877F2"),
    "com.feresr.walpy/.ui.MainActivity": ("md-palette", "#E0457B"),
    "com.fitbit.FitbitMobile/com.fitbit.HealthBrandedAlias": ("md-heart", "#00A6B4"),
    "com.fugo.wow/com.unity3d.player.UnityPlayerActivity": ("T:W", "#7A3FC2"),
    "com.github.android/.main.MainActivity": ("md-github", "#24292F"),
    "com.globo.globotv/.splashmobile.SplashActivity": ("md-play", "#F2306B"),
    "com.google.android.apps.agentspace/com.google.android.apps.cloud.sparkmobile.MainActivity": ("md-creation", "#3367D6"),
    "com.google.android.apps.bard/.shellapp.BardEntryPointActivity": ("md-star_four_points", "#5B6CF0"),
    "com.google.android.apps.chromecast.app/.DiscoveryActivity": ("md-google_home", "#4285F4"),
    "com.google.android.apps.docs/.app.NewMainProxyActivity": ("md-google_drive", "#1FA463"),
    "com.google.android.apps.docs.editors.docs/com.google.android.apps.docs.app.NewMainProxyActivity": ("md-file_document", "#4285F4"),
    "com.google.android.apps.docs.editors.sheets/com.google.android.apps.docs.app.NewMainProxyActivity": ("md-google_spreadsheet", "#0F9D58"),
    "com.google.android.apps.docs.editors.slides/com.google.android.apps.docs.app.NewMainProxyActivity": ("md-file_presentation_box", "#F4A400"),
    "com.google.android.apps.googleassistant/.AssistantActivity": ("md-google_assistant", "#4285F4"),
    "com.google.android.apps.maps/com.google.android.maps.MapsActivity": ("md-google_maps", "#34A853"),
    "com.google.android.apps.messaging/.ui.ConversationListActivity": ("md-message_text", "#1A73E8"),
    "com.google.android.apps.paidtasks/.activity.LaunchActivity": ("md-poll", "#1E8E3E"),
    "com.google.android.apps.photos/.home.HomeActivity": ("md-image_multiple", "#EA4335"),
    "com.google.android.apps.tachyon/.MainActivity": ("md-video", "#00897B"),
    "com.google.android.apps.tasks/.ui.TaskListsActivity": ("md-check_circle", "#1A73E8"),
    "com.google.android.apps.walletnfcrel/com.google.commerce.tapandpay.android.wallet.WalletActivity": ("md-wallet", "#1A73E8"),
    "com.google.android.apps.youtube.music/.activities.MusicActivity": ("md-play_circle_outline", "#E52521"),
    "com.google.android.calculator/com.android.calculator2.Calculator": ("md-calculator", "#3C6E8F"),
    "com.google.android.calendar/com.android.calendar.AllInOneActivity": ("md-calendar", "#1A73E8"),
    "com.google.android.contacts/com.android.contacts.activities.PeopleActivity": ("md-account_circle", "#1A73E8"),
    "com.google.android.deskclock/com.android.deskclock.DeskClock": ("md-clock_outline", "#3C4A63"),
    "com.google.android.gm/.ConversationListActivityGmail": ("md-gmail", "#EA4335"),
    "com.google.android.googlequicksearchbox/.SearchActivity": ("md-google", "#4285F4"),
    "com.google.android.keep/.activities.BrowseActivity": ("md-google_keep", "#F2A900"),
    "com.google.android.youtube/.app.honeycomb.Shell$HomeActivity": ("md-youtube", "#FF0000"),
    "com.google.ar.lens/com.google.vr.apps.ornament.app.lens.LensLauncherActivity": ("md-google_lens", "#4285F4"),
    "com.grewal.notgamemode/.GameModeActivity": ("md-speedometer", "#6D28D9"),
    "com.hisense.juconnect.connectlife/.MainActivity": ("md-washing_machine", "#00A3A6"),
    "com.huami.watch.hmwatchmanager/com.xiaomi.hm.health.activity.StartUpActivity": ("md-watch", "#FF6A13"),
    "com.instagram.android/.activity.MainTabActivity": ("fa-instagram", "#D62976"),
    "com.itau/br.com.itau.pf.modules.features.appUse.appStart.splash.view.SplashActivity": ("T:itaú", "#EC7000"),
    "com.kian.smart/com.smart.ThingSplashActivity": ("md-lightbulb_on", "#E8A400"),
    "com.lumina.wallpapers/.ui.SplashAPIActivity": ("md-palette_swatch", "#8B5CF6"),
    "com.lunaris.optimizer/.MainActivity": ("md-rocket_launch", "#2563EB"),
    "com.mercadolibre/.SplashActivityAliasDefault": ("md-handshake", "#E6B800"),
    "com.mercadopago.wallet/.SplashActivityAliasDefault": ("T:MP", "#009EE3"),
    "com.microsoft.appmanager/.StartUpCoreActivity": ("md-microsoft_windows", "#0078D4"),
    "com.miui.huanji/.MainActivity": ("md-swap_horizontal", "#FF6900"),
    "com.monkeyibrow.worldsoccerchamps/org.cocos2dx.cpp.AppActivity": ("md-soccer", "#2E9E3E"),
    "com.nebula.mahjongtile/com.unity3d.player.UnityPlayerActivity.Default": ("md-cards_diamond", "#C0392B"),
    "com.netease.newspike/com.netease.game.MessiahNativeActivity": ("md-crosshairs_gps", "#8E1B1B"),
    "com.netflix.mediaclient/.ui.launch.UIWebViewActivity": ("md-netflix", "#E50914"),
    "com.netflix.Speedtest/.MainActivity": ("md-speedometer", "#D81F26"),
    "com.obvia.park/.MainActivity": ("md-parking", "#2563EB"),
    "com.paget96.batteryguru/.activities.SplashScreen": ("md-battery_charging", "#16A34A"),
    "com.patreon.android/.screens.launcher.LauncherActivity": ("md-patreon", "#F96854"),
    "com.qcymall.googleearphonesetup/com.qcymall.earphonesetup.ui.FirstStartActivityV2": ("md-earbuds", "#2F80ED"),
    "com.ramondino.app/.MainActivity": ("T:R", "#475569"),
    "com.reddit.frontpage/launcher.default": ("fa-reddit_alien", "#FF4500"),
    "com.schibsted.bomnegocio.androidApp/com.olxbr.splash.implementation.presentation.SplashActivity": ("T:OLX", "#6E0AD6"),
    "com.shopee.br/com.shopee.app.ui.home.HomeActivity_": ("md-shopping", "#EE4D2D"),
    "com.splendapps.checkmate/.activity.MainActivity": ("md-format_list_checks", "#16A34A"),
    "com.taxis99/com.didi.sdk.splash.SplashActivity": ("T:99", "#F2B600"),
    "com.tencent.igfit/com.epicgames.ue4.SplashActivity": ("md-pistol", "#3F4A3C"),
    "com.twitter.android/com.x.android.main.MainActivity": ("T:X", "#111111"),
    "com.ubercab/.presidio.app.core.root.RootActivity": ("T:Uber", "#111111"),
    "com.wallapers.sillysmiles.live.wallpaper/.ui.homescreen.HomeScreenActivity": ("md-emoticon_happy", "#F59E0B"),
    "com.wbd.stream/com.wbd.fuse.appcore.FuseActivity": ("T:max", "#002BE7"),
    "com.whatsapp/.Main": ("fa-whatsapp", "#25D366"),
    "com.yoshi.rain/.MainActivity": ("md-weather_rainy", "#3B82F6"),
    "com.zhiliaoapp.musically/com.ss.android.ugc.aweme.splash.SplashActivity": ("md-music_note", "#111111"),
    "dev.airpulse.airrelay/dev.airpulse.fitbit_air_example.MainActivity": ("md-access_point", "#0EA5E9"),
    "dev.orbe.ponte/.Ponte": ("md-bridge", "#0EA5A4"),
    "gr.nikolasspyr.integritycheck/.MainActivity": ("md-shield_check", "#16A34A"),
    "io.chaldeaprjkt.gamespace/.settings.SettingsActivity": ("md-google_controller", "#7C3AED"),
    "mobi.lockdown.weather/.activity.SplashActivity": ("md-weather_sunny", "#F59E0B"),
    "org.jw.jwlibrary.mobile/.MainActivity": ("T:JW", "#4A6DA7"),
    "org.lunaris.dolby/.ui.DolbyActivity": ("md-dolby", "#1F2937"),
    "org.lunaris.lockstyles/.ui.LockScreenGalleryActivity": ("md-cellphone_lock", "#4F46E5"),
    "org.omnirom.logcat/com.pluscubed.logcat.ui.LogcatActivity": ("md-console", "#1F2937"),
    "org.omnirom.omnijaws/.ui.WeatherDashboardActivity": ("md-weather_cloudy", "#2E86DE"),
    "org.telegram.messenger/.DefaultIcon": ("fa-telegram", "#2AABEE"),
    "uz.unnarsx.cherrygram/.CG_Icon_Cherry": ("md-fruit_cherries", "#D7263D"),
}
# feitos à mão (não regerar): componente -> drawable
MANUAIS = {"com.vora.vorafitness/.MainActivity": "vora"}

BOX_GLYPH = 46.0   # lado máximo do símbolo (viewport 108; zona segura = 66)
BOX_TEXT_W, BOX_TEXT_H = 54.0, 30.0


def comp(c):
    pkg, act = c.split("/", 1)
    if act.startswith("."):
        act = pkg + act
    return f"ComponentInfo{{{pkg}/{act}}}"


def nome(c):
    pkg = c.split("/")[0]
    n = re.sub(r"[^a-z0-9]+", "_", pkg.lower()).strip("_")
    return "app_" + n


def tons(hexcor):
    r, g, b = (int(hexcor[i:i + 2], 16) / 255 for i in (1, 3, 5))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    claro = colorsys.hls_to_rgb(h, min(1, l + 0.10), min(1, s * 1.05))
    escuro = colorsys.hls_to_rgb(h, max(0, l - 0.12), s)
    f = lambda t: "#FF" + "".join(f"{round(v * 255):02X}" for v in t)
    return f(claro), "#FF" + hexcor[1:].upper(), f(escuro)


class Fontes:
    def __init__(self):
        self.nerd = TTFont(NERD)
        from fontTools.varLib import instancer
        self.inter = instancer.instantiateVariableFont(TTFont(INTER), {"wght": 800, "opsz": 32})

    def caminho(self, font, glyphs, box_w, box_h):
        gs = font.getGlyphSet()
        cmap = font.getBestCmap()
        # sequência de glifos (texto) com avanço horizontal
        pecas, x = [], 0
        for g in glyphs:
            pecas.append((g, x))
            x += font["hmtx"][g][0]
        bp = BoundsPen(gs)
        for g, dx in pecas:
            gs[g].draw(TransformPen(bp, (1, 0, 0, 1, dx, 0)))
        if not bp.bounds:
            raise ValueError("glifo vazio: " + " ".join(glyphs))
        x0, y0, x1, y1 = bp.bounds
        w, h = x1 - x0, y1 - y0
        k = min(box_w / w, box_h / h)
        ox = 54 - (w * k) / 2 - x0 * k
        oy = 54 + (h * k) / 2 + y0 * k      # y invertido
        sp = SVGPathPen(gs, ntos=lambda v: f"{v:.2f}".rstrip("0").rstrip("."))
        for g, dx in pecas:
            gs[g].draw(TransformPen(sp, (k, 0, 0, -k, ox + dx * k, oy)))
        return sp.getCommands()

    def simbolo(self, s):
        if s.startswith("T:"):
            cmap = self.inter.getBestCmap()
            gl = [cmap[ord(ch)] for ch in s[2:]]
            return self.caminho(self.inter, gl, BOX_TEXT_W, BOX_TEXT_H)
        if s not in self.nerd.getGlyphOrder():
            raise KeyError("glifo não existe: " + s)
        return self.caminho(self.nerd, [s], BOX_GLYPH, BOX_GLYPH)


FUNDO = """<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:pathData="M0,0h108v108h-108z">
        <aapt:attr name="android:fillColor">
            <gradient android:type="linear" android:startX="0" android:startY="0" android:endX="108" android:endY="108">
                <item android:offset="0" android:color="{0}"/>
                <item android:offset="0.5" android:color="{1}"/>
                <item android:offset="1" android:color="{2}"/>
            </gradient>
        </aapt:attr>
    </path>
</vector>
"""
FRENTE = """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#FFFFFFFF" android:fillType="nonZero" android:pathData="{0}"/>
</vector>
"""
ADAPT = """<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/{0}_fundo"/>
    <foreground android:drawable="@drawable/{0}_frente"/>
    <monochrome android:drawable="@drawable/{0}_frente"/>
</adaptive-icon>
"""


def main():
    f = Fontes()
    for old in os.listdir(DRAW):
        if old.startswith("app_"):
            os.remove(os.path.join(DRAW, old))
    itens, erros = [], []
    for c, (sim, cor) in APPS.items():
        n = nome(c)
        try:
            d = f.simbolo(sim)
        except Exception as e:
            erros.append(f"{c}: {e}")
            continue
        open(os.path.join(DRAW, n + "_fundo.xml"), "w").write(FUNDO.format(*tons(cor)))
        open(os.path.join(DRAW, n + "_frente.xml"), "w").write(FRENTE.format(d))
        open(os.path.join(DRAW, n + ".xml"), "w").write(ADAPT.format(n))
        itens.append((comp(c), n))
    for c, n in MANUAIS.items():
        itens.append((comp(c), n))
    af = ['<?xml version="1.0" encoding="utf-8"?>', "<resources>",
          "    <!-- gerado por gerar.py: component = pacote/atividade principal, drawable = res/drawable -->"]
    af += [f'    <item component="{c}" drawable="{n}" />' for c, n in sorted(itens, key=lambda t: t[1])]
    af.append("</resources>")
    open(os.path.join(ROOT, "res", "xml", "appfilter.xml"), "w").write("\n".join(af) + "\n")
    dr = ['<?xml version="1.0" encoding="utf-8"?>', "<resources>", "    <version>1</version>", '    <category title="Orbe" />']
    dr += [f'    <item drawable="{n}" />' for _, n in sorted(itens, key=lambda t: t[1])]
    dr.append("</resources>")
    open(os.path.join(ROOT, "res", "xml", "drawable.xml"), "w").write("\n".join(dr) + "\n")
    print(f"{len(itens)} ícones ({len(MANUAIS)} manual)")
    for e in erros:
        print("ERRO", e)
    return 1 if erros else 0


if __name__ == "__main__":
    sys.exit(main())
