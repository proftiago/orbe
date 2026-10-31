package dev.orbe.caderno;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.CookieManager;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import org.json.JSONObject;

// Orbe Caderno: o Caderno (caderno-tiago.netlify.app) como app, com login
// guardado, microfone para a captura por voz, atalhos (segurar o ícone) e o
// widget da tela inicial. Links de fora abrem no navegador.
//   ação CAPTURA          → abre a captura rápida (o mesmo Ctrl+J do site)
//   ação ABRIR caderno:/x → abre o caminho /x
//   SEND (texto)          → captura rápida já com o texto compartilhado
public class Caderno extends Activity {
    static final String SITE = "https://caderno-tiago.netlify.app";
    static final String HOST = "caderno-tiago.netlify.app";

    WebView web;
    ValueCallback<Uri[]> escolhaArquivo;
    PermissionRequest pedidoMic;
    String capturaPendente;   // null = nada; "" = abrir vazia; texto = abrir com texto
    boolean carregou;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setStatusBarColor(Color.parseColor("#0A0A0A"));
        getWindow().setNavigationBarColor(Color.parseColor("#0A0A0A"));
        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#0A0A0A"));
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setUserAgentString(s.getUserAgentString() + " OrbeCaderno/1.0");
        CookieManager.getInstance().setAcceptCookie(true);
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, true);

        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                String h = u.getHost() == null ? "" : u.getHost();
                if (h.equals(HOST) || h.endsWith(".supabase.co")) return false;
                try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception ignored) {}
                return true;
            }

            @Override
            public void onPageFinished(WebView v, String url) {
                carregou = true;
                CookieManager.getInstance().flush();
                if (capturaPendente != null) abrirCaptura();
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onPermissionRequest(PermissionRequest p) {
                if (!HOST.equals(p.getOrigin().getHost())) { p.deny(); return; }
                if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                    p.grant(p.getResources());
                } else {
                    pedidoMic = p;
                    requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, 1);
                }
            }

            @Override
            public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams params) {
                if (escolhaArquivo != null) escolhaArquivo.onReceiveValue(null);
                escolhaArquivo = cb;
                try {
                    startActivityForResult(params.createIntent(), 2);
                } catch (Exception e) {
                    escolhaArquivo = null;
                    return false;
                }
                return true;
            }
        });
        setContentView(web);
        web.setOnApplyWindowInsetsListener((v, ins) -> {
            int baixo = ins.getInsets(WindowInsets.Type.ime()).bottom;
            v.setPadding(0, 0, 0, 0);
            return ins;
        });

        String caminho = tratar(getIntent());
        web.loadUrl(SITE + (caminho != null ? caminho : "/today"));
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        setIntent(i);
        String caminho = tratar(i);
        if (caminho != null) web.loadUrl(SITE + caminho);
        else if (capturaPendente != null && carregou) abrirCaptura();
    }

    // Lê a intenção: devolve o caminho a abrir (ou null) e marca a captura.
    String tratar(Intent i) {
        if (i == null || i.getAction() == null) return null;
        switch (i.getAction()) {
            case "dev.orbe.caderno.CAPTURA":
                capturaPendente = "";
                return null;
            case Intent.ACTION_SEND:
                String t = i.getStringExtra(Intent.EXTRA_TEXT);
                capturaPendente = t == null ? "" : t;
                return null;
            case "dev.orbe.caderno.ABRIR":
                Uri d = i.getData();
                return d != null ? d.getSchemeSpecificPart() : null;
        }
        return null;
    }

    // Abre a captura rápida do site e, se houver, já escreve o texto nela.
    void abrirCaptura() {
        String texto = capturaPendente;
        capturaPendente = null;
        String js = "(function(){"
            + "window.dispatchEvent(new KeyboardEvent('keydown',{key:'j',code:'KeyJ',ctrlKey:true,bubbles:true}));"
            + "var t=" + JSONObject.quote(texto) + ";"
            + "if(!t)return;"
            + "setTimeout(function(){var a=document.querySelector('[role=dialog] textarea, textarea');"
            + "if(!a)return;var set=Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype,'value').set;"
            + "set.call(a,t);a.dispatchEvent(new Event('input',{bubbles:true}));a.focus();},350);"
            + "})()";
        web.postDelayed(() -> web.evaluateJavascript(js, null), 300);
    }

    @Override
    public void onRequestPermissionsResult(int cod, String[] perms, int[] res) {
        if (cod == 1 && pedidoMic != null) {
            if (res.length > 0 && res[0] == PackageManager.PERMISSION_GRANTED) pedidoMic.grant(pedidoMic.getResources());
            else pedidoMic.deny();
            pedidoMic = null;
        }
    }

    @Override
    protected void onActivityResult(int cod, int res, Intent dados) {
        if (cod == 2 && escolhaArquivo != null) {
            escolhaArquivo.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(res, dados));
            escolhaArquivo = null;
        }
    }

    @Override
    public void onBackPressed() {
        if (web.canGoBack()) web.goBack();
        else super.onBackPressed();
    }

    @Override
    protected void onPause() {
        super.onPause();
        CookieManager.getInstance().flush();
    }
}
