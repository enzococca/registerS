#!/usr/bin/env python3
"""Costruisce il sito di RegisterS (enzococca.github.io/registerS) in sito/_pubblica/.

Pagine: index.html (scarica, italiano), en.html (download, inglese), privacy.html.
I nomi dei pacchetti contengono la versione (RegisterS-Setup-1.1.1.exe…) e Android e
desktop stanno in Release diverse, quindi i link non si scrivono a mano: si leggono
dalle Release di GitHub a ogni costruzione. L'action sito.yml la rilancia a ogni push
su sito/ e quando finiscono i workflow che pubblicano i pacchetti.

    python3 sito/genera.py            # usa GITHUB_TOKEN se c'è
"""
import json
import os
import pathlib
import re
import shutil
import urllib.request

REPO = "enzococca/registerS"
QUI = pathlib.Path(__file__).resolve().parent
OUT = QUI / "_pubblica"

# pacchetto -> espressione sul nome del file; vince la Release più recente che lo contiene
PACCHETTI = {
    "exe": r"^RegisterS-Setup-.*\.exe$",
    "appimage_x64": r"x86_64\.AppImage$",
    "appimage_arm": r"arm64\.AppImage$",
    "apk": r"\.apk$",
}


def release():
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/releases?per_page=50",
                                 headers={"Accept": "application/vnd.github+json"})
    if os.environ.get("GITHUB_TOKEN"):
        req.add_header("Authorization", f"Bearer {os.environ['GITHUB_TOKEN']}")
    with urllib.request.urlopen(req) as r:
        dati = json.load(r)
    dati = [x for x in dati if not x["draft"] and not x["prerelease"]]
    dati.sort(key=lambda x: x["published_at"], reverse=True)
    trovati = {}
    for chiave, regola in PACCHETTI.items():
        for rel in dati:
            a = next((a for a in rel["assets"] if re.search(regola, a["name"])), None)
            if a:
                trovati[chiave] = (a["browser_download_url"], a["name"], a["size"], rel["tag_name"])
                break
    return trovati


def mb(n):
    return f"{n / 1_000_000:.0f} MB"


T = {
    "it": dict(
        file="index.html", altro="en.html", altro_nome="English",
        title="RegisterS — registra lo schermo con un tasto",
        occhiello="Registratore di schermo · download",
        sommario="Un tasto per iniziare e fermarti, due interruttori per il microfono e la camera "
                 "frontale, la lista delle tue registrazioni. Ogni video si taglia, si comprime e si "
                 "condivide. Gratuita, senza pubblicità, senza account: le registrazioni restano sul "
                 "tuo dispositivo. Il sistema da cui stai leggendo è già evidenziato.",
        tuo="Il tuo sistema", sez_pc="Sul computer", sez_tel="Sul telefono e sul tablet",
        req="Requisiti", attesa="In revisione da Apple", presto="Presto sull'App Store",
        tutte="Tutte le versioni", sorgente="Codice sorgente su GitHub", privacy="Privacy e cookie",
        nota="I pacchetti si scaricano da GitHub: cliccando un pulsante il tuo browser si collega a "
             "github.com, che riceve il tuo indirizzo IP come per qualsiasi download. Questo sito "
             "non usa cookie né statistiche.",
        versione="versione",
        win=("Windows", "RegisterS per Windows",
             "Fai doppio click sull'installer. Non è firmato: la prima volta Windows mostra «PC "
             "protetto da Windows» → <b>Ulteriori informazioni</b> → <b>Esegui comunque</b>. Le "
             "registrazioni finiscono in <code>Video\\RegisterS</code>.",
             "Windows 10 o 11 a 64 bit.", "Scarica l'installer"),
        lin=("Linux", "RegisterS per Linux",
             "Un AppImage: un file solo, niente installazione. Rendilo eseguibile "
             "(<code>chmod +x RegisterS-*.AppImage</code>) e aprilo con un doppio click.",
             "Distribuzione Linux recente a 64 bit, Intel/AMD o ARM.", "Scarica per x86-64", "Per ARM64"),
        mac=("macOS", "RegisterS per Mac",
             "Registra tutto lo schermo, una sola finestra o un'area, con i clic del mouse evidenziati. "
             "Arriva dall'App Store.", "macOS 15 o più recente."),
        ios=("iPhone · iPad", "RegisterS per iPhone e iPad",
             "Registra tutto lo schermo anche quando passi ad altre app, con la tua voce e la tua "
             "faccia in una finestrella. L'app è in revisione da Apple: appena approvata sarà "
             "sull'App Store, e il link comparirà qui.", "iOS / iPadOS 17 o più recente."),
        andr=("Android", "RegisterS per Android",
              "Apri il file dal telefono: Android chiede una volta il permesso di installare app da "
              "questa origine. Al primo avvio concedi la registrazione dello schermo e, se ti servono, "
              "microfono e camera.", "Android 10 o più recente.", "Scarica l'APK"),
    ),
    "en": dict(
        file="en.html", altro="index.html", altro_nome="Italiano",
        title="RegisterS — record your screen with one button",
        occhiello="Screen recorder · download",
        sommario="One button to start and stop, two switches for the microphone and the front camera, "
                 "the list of your recordings. Every video can be trimmed, compressed and shared. Free, "
                 "no ads, no account: recordings stay on your device. The system you are reading from "
                 "is already highlighted.",
        tuo="Your system", sez_pc="On the computer", sez_tel="On phone and tablet",
        req="Requirements", attesa="In review by Apple", presto="Coming to the App Store",
        tutte="All versions", sorgente="Source code on GitHub", privacy="Privacy &amp; cookies",
        nota="Packages are downloaded from GitHub: when you click a button your browser connects to "
             "github.com, which receives your IP address as with any download. This site uses no "
             "cookies and no analytics.",
        versione="version",
        win=("Windows", "RegisterS for Windows",
             "Double-click the installer. It is not signed: the first time Windows shows “Windows "
             "protected your PC” → <b>More info</b> → <b>Run anyway</b>. Recordings go to "
             "<code>Videos\\RegisterS</code>.",
             "Windows 10 or 11, 64-bit.", "Download the installer"),
        lin=("Linux", "RegisterS for Linux",
             "An AppImage: a single file, nothing to install. Make it executable "
             "(<code>chmod +x RegisterS-*.AppImage</code>) and double-click it.",
             "A recent 64-bit Linux distribution, Intel/AMD or ARM.", "Download for x86-64", "For ARM64"),
        mac=("macOS", "RegisterS for Mac",
             "Records the whole screen, one window or an area, with mouse clicks highlighted. "
             "It comes from the App Store.", "macOS 15 or later."),
        ios=("iPhone · iPad", "RegisterS for iPhone and iPad",
             "Records the whole screen even when you switch to other apps, with your voice and your "
             "face in a small window. The app is in review by Apple: once approved it will be on the "
             "App Store, and the link will appear here.", "iOS / iPadOS 17 or later."),
        andr=("Android", "RegisterS for Android",
              "Open the file on the phone: Android asks once to allow installing apps from this "
              "source. On first launch allow screen recording and, if you need them, microphone and "
              "camera.", "Android 10 or later.", "Download the APK"),
    ),
}

CSS = (QUI / "stile.css").read_text(encoding="utf-8")
BARRA = (QUI / "barra.html").read_text(encoding="utf-8")

JS = """
(function(){
  var ua = navigator.userAgent || "", p = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || "";
  var s = null;
  if (/android/i.test(ua)) s = "and";
  else if (/iPhone|iPad|iPod/.test(ua) || (/Mac/.test(p) && navigator.maxTouchPoints > 1)) s = "ios";
  else if (/Win/i.test(p) || /Windows/.test(ua)) s = "win";
  else if (/Mac/i.test(p)) s = "mac";
  else if (/Linux|X11/i.test(p + ua)) s = "lin";
  var el = s && document.getElementById("s-" + s);
  if (el) el.classList.add("tuo");
})();
"""


def scheda(t, id_, dati, pulsanti, stato=None):
    sist, titolo, testo, req = dati[:4]
    corpo = "".join(
        f'<a class="pulsante{" primo" if i == 0 else ""}" href="{u}">{n}</a>' for i, (n, u) in enumerate(pulsanti))
    if stato:
        corpo = f'<span class="stato">{stato}</span>'
    return f'''<article class="scheda" id="s-{id_}">
  <span class="tuo-etichetta">{t["tuo"]}</span>
  <p class="sist">{sist}</p>
  <h3>{titolo}</h3>
  <p>{testo}</p>
  <p class="req"><b>{t["req"]}:</b> {req}</p>
  <div class="pulsanti">{corpo}</div>
</article>'''


def pagina(lang, t, pk):
    def link(chiave, etichetta):
        if chiave not in pk:
            return []
        url, nome, peso, tag = pk[chiave]
        return [(f'{etichetta} <small>{tag.split("v")[-1]} · {mb(peso)}</small>', url)]

    tutte = f"https://github.com/{REPO}/releases"
    pc = [
        scheda(t, "win", t["win"], link("exe", t["win"][4]) or [(t["tutte"], tutte)]),
        scheda(t, "mac", t["mac"], [], stato=t["presto"]),
        scheda(t, "lin", t["lin"], (link("appimage_x64", t["lin"][4]) + link("appimage_arm", t["lin"][5]))
               or [(t["tutte"], tutte)]),
    ]
    tel = [
        scheda(t, "and", t["andr"], link("apk", t["andr"][4]) or [(t["tutte"], tutte)]),
        scheda(t, "ios", t["ios"], [], stato=t["attesa"]),
    ]
    altra = "en" if lang == "it" else "it"
    priv = "privacy.html" if lang == "it" else "privacy.html#en"
    barra = BARRA.replace("{LINGUA}", lang).replace("{PRIVACY}", priv)
    if lang == "en":
        barra = (barra.replace("Questo sito non usa cookie né strumenti di tracciamento.",
                               "This site uses no cookies and no tracking.")
                 .replace("Informativa privacy", "Privacy notice")
                 .replace("Chiudi l'avviso", "Close the notice"))
    return f'''<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{t["title"]}</title>
<meta name="description" content="{t["sommario"].split(".")[0]}.">
<link rel="alternate" hreflang="{altra}" href="{t["altro"]}">
<style>{CSS}</style>
</head>
<body>
<div class="foglio">
<nav class="barra"><span class="marchio">RegisterS</span><a href="{t["altro"]}" lang="{altra}">{t["altro_nome"]}</a></nav>
<header>
  <p class="occhiello">{t["occhiello"]}</p>
  <h1>RegisterS</h1>
  <p class="sommario">{t["sommario"]}</p>
</header>
<main>
<h2>{t["sez_pc"]}</h2>
<div class="griglia">
{chr(10).join(pc)}
</div>
<h2>{t["sez_tel"]}</h2>
<div class="griglia">
{chr(10).join(tel)}
</div>
</main>
<footer>
  <p><a href="{tutte}">{t["tutte"]}</a> · <a href="https://github.com/{REPO}">{t["sorgente"]}</a> · <a href="{priv}">{t["privacy"]}</a> · <a href="https://enzococca.github.io/">enzococca.github.io</a></p>
  <p>{t["nota"]}</p>
</footer>
</div>
<script>{JS}</script>
{barra}</body>
</html>
'''


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir()
    pk = release()
    for lang, t in T.items():
        (OUT / t["file"]).write_text(pagina(lang, t, pk), encoding="utf-8")
    priv = (QUI / "privacy.html").read_text(encoding="utf-8")
    priv = priv.replace("{BARRA}", BARRA.replace("{LINGUA}", "it").replace("{PRIVACY}", "#sito"))
    (OUT / "privacy.html").write_text(priv, encoding="utf-8")
    (OUT / ".nojekyll").write_text("")
    for k, v in sorted(pk.items()):
        print(f"{k:14} {v[3]:16} {v[1]}")
    print("sito scritto in", OUT)


if __name__ == "__main__":
    main()
