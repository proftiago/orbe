// Orbe · preferências do Firefox (instaladas pelo hypr/scripts/orbe-firefox)
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);   // userChrome.css
user_pref("extensions.autoDisableScopes", 0);                  // Pywalfox (na pasta do perfil) já vem ligado
user_pref("browser.aboutConfig.showWarning", false);
user_pref("browser.shell.checkDefaultBrowser", false);         // o padrão continua o Chrome (aulas)
// Abas verticais (como o Zen), que abrem ao passar o mouse
user_pref("sidebar.revamp", true);
user_pref("sidebar.verticalTabs", true);
user_pref("sidebar.visibility", "expand-on-hover");
user_pref("sidebar.main.tools", "history,bookmarks");
// Visual compacto e escuro
user_pref("browser.compactmode.show", true);
user_pref("browser.uidensity", 1);
user_pref("browser.toolbars.bookmarks.visibility", "never");
user_pref("layout.css.prefers-color-scheme.content-override", 0);   // sites no modo escuro
user_pref("browser.theme.content-theme", 0);
user_pref("browser.theme.toolbar-theme", 0);
// Página nova limpa (sem anúncios, notícias patrocinadas e Pocket)
user_pref("browser.newtabpage.activity-stream.showSponsored", false);
user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
user_pref("browser.newtabpage.activity-stream.showSponsoredCheckboxes", false);
user_pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
user_pref("browser.newtabpage.activity-stream.feeds.topsites", true);
user_pref("browser.newtabpage.activity-stream.showWeather", false);
user_pref("extensions.pocket.enabled", false);
user_pref("browser.urlbar.suggest.quicksuggest.sponsored", false);
user_pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
// Sistema
user_pref("widget.use-xdg-desktop-portal.file-picker", 1);    // janela de arquivos do sistema
user_pref("media.hardware-video-decoding.enabled", true);      // vídeo pela placa (menos bateria)
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");   // sem a página "novidades" a cada atualização
user_pref("browser.ipProtection.enabled", false);              // sem o botão "VPN" (propaganda da Mozilla)
user_pref("browser.newtabpage.activity-stream.widgets.enabled", false);       // sem palavra-cruzada, esportes, artigos…
user_pref("browser.newtabpage.activity-stream.widgets.system.enabled", false);
user_pref("browser.newtabpage.activity-stream.discoverystream.sections.enabled", false);
user_pref("browser.urlbar.tipShownCount.searchTip_onboard", 999);      // sem as dicas de primeira vez
user_pref("browser.urlbar.tipShownCount.searchTip_redirect", 999);
