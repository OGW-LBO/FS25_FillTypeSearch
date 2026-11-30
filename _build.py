"""Build FS25_FillTypeSearch (Quellordner Codex/FuelltypSuche).

Zeichnet das Mod-Icon auf dem GIANTS-ModIcon-Template (512x512 DXT1 ohne
Mipmaps), prueft modDesc.xml und packt die ZIP. Die ZIP bleibt in diesem
Ordner und wird NICHT in den Mods-Ordner kopiert - das macht der Nutzer selbst.
"""

import os
import struct
import xml.dom.minidom
import zipfile

from PIL import Image, ImageDraw, ImageFilter

os.chdir(os.path.dirname(os.path.abspath(__file__)))

# Der ZIP-Name muss englisch sein (ModHub-Richtlinie 5.2: ein deutscher
# Dateiname ist ein Fail). Der Quellordner und die deutschen Bezeichner im
# Lua bleiben davon unberuehrt.
MOD_NAME = "FS25_FillTypeSearch"
ICON = "icon_FillTypeSearch.dds"
# FS25-ModHub-Hintergrund (dunkel), NICHT das alte FS19-Template
TEMPLATE = r"C:\Users\Admin\Downloads\FS25_ModHub_BG512.png"
DATEIEN = [
    "modDesc.xml",
    "FillTypeSearch.lua",
    "FillTypeSearchDialog.lua",
    "SiloUnloadAmount.lua",
    "gui/FillTypeSearchDialog.xml",
    ICON,
]

# --- Icon: die Auswahlreihe des Silo-Dialogs als Kachelband, darueber eine
# Lupe, die eine Kachel herausgreift. Dunkler Grund -> helles Motiv.
SIZE = 512
F = 2  # in doppelter Aufloesung zeichnen, dann glatt verkleinern
HELL = (232, 236, 240, 255)
GELB = (250, 180, 40, 255)
GRAU = (120, 130, 140, 255)


def motiv():
    ebene = Image.new("RGBA", (SIZE * F, SIZE * F), (0, 0, 0, 0))
    d = ImageDraw.Draw(ebene)

    def p(*w):
        return [v * F for v in w]

    # Kachelband: fuenf Eintraege, der dritte ist der gesuchte
    oben, unten = 196, 316
    x = 40
    for i in range(5):
        breite = 80
        farbe = GRAU
        if i == 2:
            farbe = GELB
        d.rounded_rectangle(p(x, oben, x + breite, unten), radius=10 * F, outline=farbe, width=12 * F)
        x = x + breite + 16

    # Pfeile links und rechts, durch die man sich sonst klickt
    d.polygon(p(30, 256, 8, 238, 8, 274), fill=HELL)
    d.polygon(p(482, 256, 504, 238, 504, 274), fill=HELL)

    # Lupe ueber der gefundenen Kachel
    d.ellipse(p(176, 128, 340, 292), outline=HELL, width=24 * F)
    d.line(p(326, 278, 420, 372), fill=HELL, width=30 * F)
    d.ellipse(p(212, 164, 304, 256), fill=(16, 18, 22, 160))

    # Eingezeichneter Suchbegriff: drei Striche im Glas
    for i, y in enumerate((186, 210, 234)):
        laenge = 64 - i * 16
        d.line(p(228, y, 228 + laenge, y), fill=GELB, width=14 * F)

    return ebene


grund = Image.open(TEMPLATE).convert("RGBA").resize((SIZE * F, SIZE * F), Image.LANCZOS)
m = motiv()
schatten = Image.new("RGBA", m.size, (0, 0, 0, 0))
schatten.putalpha(m.split()[3].point(lambda a: int(a * 0.55)))
schatten = schatten.filter(ImageFilter.GaussianBlur(10 * F))
versatz = Image.new("RGBA", m.size, (0, 0, 0, 0))
versatz.paste(schatten, (6 * F, 8 * F))
bild = Image.alpha_composite(Image.alpha_composite(grund, versatz), m)
bild = bild.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB")
bild.save("_icon_vorschau.png")  # Kontrollbild und zugleich icon_512.png fuer das Formular

tmp = ICON + ".tmp"
bild.save(tmp, format="DDS", pixel_format="DXT1")
with open(tmp, "rb") as f:
    daten = bytearray(f.read())
os.remove(tmp)

# DDS-Header auf TestRunner-Vorgabe (512x512 DXT1, keine Mipmaps)
daten = daten[: 128 + 131072]
struct.pack_into("<I", daten, 8, 0xA1007)
struct.pack_into("<I", daten, 28, 1)
struct.pack_into("<I", daten, 108, 0x1000)
struct.pack_into("<I", daten, 112, 0)

with open(ICON, "wb") as f:
    f.write(daten)

assert os.path.getsize(ICON) == 131200
print("Icon:", ICON, os.path.getsize(ICON), "Bytes")

# --- modDesc pruefen ---------------------------------------------------------
dom = xml.dom.minidom.parse("modDesc.xml")
assert dom.documentElement.getAttribute("descVersion") == "116"

quellen = [k.getAttribute("filename") for k in dom.getElementsByTagName("sourceFile")]
for q in quellen:
    assert os.path.exists(q), "fehlt: %s" % q

texte = {}
for t in dom.getElementsByTagName("text"):
    if t.getAttribute("name"):
        texte[t.getAttribute("name")] = t

# jeder l10n-Text braucht en, de und fr
for name, t in texte.items():
    sprachen = {k.tagName for k in t.childNodes if k.nodeType == k.ELEMENT_NODE}
    assert {"en", "de", "fr"} <= sprachen, "Sprache fehlt bei %s: %s" % (name, sprachen)

# Titel und Beschreibung ebenfalls dreisprachig
for tag in ("title", "description"):
    knoten = dom.getElementsByTagName(tag)[0]
    sprachen = {k.tagName for k in knoten.childNodes if k.nodeType == k.ELEMENT_NODE}
    assert {"en", "de", "fr"} <= sprachen, "Sprache fehlt bei %s: %s" % (tag, sprachen)

# jeder $l10n_-Verweis in der Hilfe muss existieren
for el in dom.getElementsByTagName("helpLines")[0].getElementsByTagName("*"):
    for attr in ("title", "text"):
        wert = el.getAttribute(attr)
        if wert.startswith("$l10n_"):
            assert wert[6:] in texte, "Hilfe-Text fehlt: %s" % wert

# PublicLuaCheck: diese Aufrufe lehnt der TestRunner ab
for datei in DATEIEN:
    if datei.endswith(".lua"):
        with open(datei, encoding="utf-8") as f:
            inhalt = f.read()
        for verboten in ("pcall", "xpcall", "loadstring", "collectgarbage"):
            assert verboten + "(" not in inhalt, "%s nutzt %s()" % (datei, verboten)

# die Fenster-XML muss ebenfalls wohlgeformt sein
for datei in DATEIEN:
    if datei.endswith(".xml"):
        xml.dom.minidom.parse(datei)

print("modDesc.xml ok:", len(quellen), "Skripte,", len(texte), "Texte")

# --- ZIP ---------------------------------------------------------------------
zip_name = MOD_NAME + ".zip"
if os.path.exists(zip_name):
    os.remove(zip_name)

with zipfile.ZipFile(zip_name, "w", zipfile.ZIP_DEFLATED) as z:
    for fn in DATEIEN:
        z.write(fn, fn)

print("ZIP:", zip_name, os.path.getsize(zip_name), "Bytes")
with zipfile.ZipFile(zip_name) as z:
    for i in z.namelist():
        print("  ", i)
