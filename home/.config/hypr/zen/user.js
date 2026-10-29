// Orbe · preferências do Zen (instaladas pelo hypr/scripts/orbe-zen)
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);   // userChrome.css
user_pref("extensions.autoDisableScopes", 0);          // Pywalfox (posto na pasta do perfil) já vem ligado
user_pref("zen.welcome-screen.seen", true);
user_pref("browser.aboutConfig.showWarning", false);
user_pref("layout.css.prefers-color-scheme.content-override", 0);   // sites no modo escuro
user_pref("zen.view.compact.enable-at-startup", true);       // modo compacto: barras aparecem ao passar o mouse
user_pref("zen.view.compact.hide-toolbar", true);
user_pref("zen.tabs.vertical.right-side", false);
user_pref("widget.use-xdg-desktop-portal.file-picker", 1);          // janela de arquivos do sistema
user_pref("media.hardware-video-decoding.enabled", true);           // vídeo pela placa (menos bateria)
user_pref("browser.shell.checkDefaultBrowser", false);             // o padrão continua o Chrome (aulas)
user_pref("zen.theme.disable-lightweight", false);              // deixa o Pywalfox colorir (cor do Orbe)
user_pref("zen.widget.linux.transparency", true);               // a janela pode ser transparente no Wayland
user_pref("browser.tabs.allow_transparent_browser", true);      // o fundo do Zen deixa o blur aparecer
