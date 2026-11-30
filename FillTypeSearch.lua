--
-- Fuelltyp-Suche
--
-- Am Silo, an Kauf- und Ladestationen reiht das Spiel alle Fruchtarten
-- nebeneinander auf, und bei vierzig Eintraegen klickt man sich mit den
-- Pfeilen endlos durch. Diese Mod oeffnet stattdessen ein Fenster mit
-- Suchfeld: tippt man "k", stehen nur noch die Fruchtarten mit K da, nach
-- "ka" bleibt Kalk uebrig. Enter oder ein Klick auf die Zeile laedt.
--
-- Zwei Wege fuehren dahin, und beide kommen ohne Wissen ueber die Karte oder
-- die verbauten Mods aus:
--
-- 1. Ladestationen gehen ueber LoadTrigger:toggleLoading, das die moeglichen
--    Fruchtarten sammelt und SiloDialog.show(callback, target, titel,
--    fillLevels, hasInfiniteCapacity) ruft. Davor haengt sich die Mod und
--    zeigt ihr eigenes Fenster; der Rueckruf bekommt am Ende denselben
--    Fruchtart-Index wie sonst.
--
-- 2. Alles andere - Palettenshops, Stationen aus Karten und Mods - bringt
--    sein eigenes Fenster mit. Dafuer horcht die Mod darauf, dass irgendein
--    Fenster aufgeht, und sieht nach, ob darin eine lange Reihe mit
--    Fruchtarten-Namen steckt. Nur dann legt sich das Suchfeld darueber.
--
-- Alles laeuft am eigenen Bildschirm, es wird nichts gesendet. Passt etwas
-- nicht, bleibt es beim Fenster des Spiels - die Station ist nie blockiert.
--
-- OGW
--

FuelltypSuche = {}

FuelltypSuche.MIN_ANZAHL = 5           -- ab so vielen Fruchtarten kommt das Suchfenster
FuelltypSuche.MENGE_FRAGEN = true      -- nach der Wahl nach der Menge in Litern fragen
FuelltypSuche.DIALOG_NAME = "FillTypeSearchDialog"
FuelltypSuche.DIALOG_XML = "gui/FillTypeSearchDialog.xml"

FuelltypSuche.letzterBegriff = nil     -- Vorgabe im Suchfeld
FuelltypSuche.offeneAktion = nil       -- vorgemerkt fuer den naechsten Frame
FuelltypSuche.configGelesen = false
FuelltypSuche.dialogGeladen = false
FuelltypSuche.abonniert = false        -- horcht auf geoeffnete Fenster
FuelltypSuche.preisQuelle = nil        -- Station zum gerade geoeffneten Fenster
FuelltypSuche.versuche = 0             -- Hook-Versuche, falls SiloDialog spaeter kommt
FuelltypSuche.modDir = g_currentModDirectory

local originalShow = nil

-- Umlaute und Co.: einmal auf den Grundbuchstaben, einmal auf die
-- ausgeschriebene Form. Damit findet "dunger", "duenger" und "dünger"
-- dieselbe Fruchtart.
local ERSATZ = {
    { "\195\164", "a", "ae" },   -- ae
    { "\195\132", "a", "ae" },
    { "\195\182", "o", "oe" },   -- oe
    { "\195\150", "o", "oe" },
    { "\195\188", "u", "ue" },   -- ue
    { "\195\156", "u", "ue" },
    { "\195\159", "s", "ss" },   -- sz
    { "\195\169", "e", "e" },    -- Akzente
    { "\195\168", "e", "e" },
    { "\195\161", "a", "a" },
    { "\195\160", "a", "a" },
    { "\195\167", "c", "c" },
    { "\195\177", "n", "n" },
}

function FuelltypSuche.getText(name, fallback)
    if g_i18n ~= nil and g_i18n.hasText ~= nil and g_i18n.getText ~= nil and g_i18n:hasText(name) then
        return g_i18n:getText(name)
    end
    return fallback
end

function FuelltypSuche.formatMenge(liter)
    local menge = math.floor((liter or 0) + 0.5)
    if g_i18n ~= nil and g_i18n.formatVolume ~= nil then
        return g_i18n:formatVolume(menge, 0)
    end
    return string.format("%d l", menge)
end

local function getFillTypeTitel(fillType)
    if g_fillTypeManager ~= nil and g_fillTypeManager.getFillTypeByIndex ~= nil then
        local ft = g_fillTypeManager:getFillTypeByIndex(fillType)
        if ft ~= nil and ft.title ~= nil then
            return ft.title
        end
    end
    return ""
end

-- lange Form = ausgeschriebene Umlaute (ue), sonst der Grundbuchstabe (u).
-- Leerzeichen, Binde- und Schraegstriche fallen weg, damit "zucker rueben"
-- auch Zuckerrueben findet.
local function normalisiere(eingabe, langeForm)
    if eingabe == nil or type(eingabe) ~= "string" then
        return ""
    end

    local s = eingabe
    for _, e in ipairs(ERSATZ) do
        local ersatz = e[2]
        if langeForm then
            ersatz = e[3]
        end
        s = string.gsub(s, e[1], ersatz)
    end

    s = string.lower(s)
    s = string.gsub(s, "[%s%-%._/]", "")

    return s
end

-- Konfiguration ---------------------------------------------------------
-- modSettings/FS25_FillTypeSearch/config.xml, wird beim ersten Fenster
-- gelesen und sonst mit der Vorgabe angelegt.
function FuelltypSuche.leseConfig()
    FuelltypSuche.configGelesen = true

    if getUserProfileAppPath == nil or XMLFile == nil then
        return
    end

    local basis = getUserProfileAppPath() .. "modSettings/"
    if createFolder ~= nil then
        createFolder(basis)
        createFolder(basis .. "FS25_FillTypeSearch/")
    end
    local pfad = basis .. "FS25_FillTypeSearch/config.xml"

    local xmlFile = nil
    if XMLFile.loadIfExists ~= nil then
        xmlFile = XMLFile.loadIfExists("ftsConfig", pfad)
    end

    if xmlFile == nil then
        if XMLFile.create ~= nil then
            xmlFile = XMLFile.create("ftsConfig", pfad, "fillTypeSearch")
            if xmlFile ~= nil then
                xmlFile:setInt("fillTypeSearch.search#minFillTypes", FuelltypSuche.MIN_ANZAHL)
                xmlFile:setBool("fillTypeSearch.unloadAmount#enabled", FuelltypSuche.MENGE_FRAGEN)
                xmlFile:save()
            end
        end
    else
        local anzahl = xmlFile:getInt("fillTypeSearch.search#minFillTypes", FuelltypSuche.MIN_ANZAHL)
        if anzahl ~= nil and anzahl >= 1 then
            FuelltypSuche.MIN_ANZAHL = anzahl
        end

        local fragen = xmlFile:getBool("fillTypeSearch.unloadAmount#enabled", FuelltypSuche.MENGE_FRAGEN)
        if fragen ~= nil then
            FuelltypSuche.MENGE_FRAGEN = fragen
        end
    end

    if xmlFile ~= nil then
        xmlFile:delete()
    end

    Logging.info("[FuelltypSuche] Suchfenster ab %d Fruchtarten, Mengenabfrage %s",
        FuelltypSuche.MIN_ANZAHL, FuelltypSuche.MENGE_FRAGEN and "an" or "aus")
end

-- Suche ------------------------------------------------------------------
function FuelltypSuche.sammleEintraege(fillLevels)
    local eintraege = {}
    if fillLevels == nil then
        return eintraege
    end

    for fillTypeIndex, fillLevel in pairs(fillLevels) do
        table.insert(eintraege, {
            index = fillTypeIndex,
            titel = getFillTypeTitel(fillTypeIndex),
            menge = fillLevel
        })
    end

    table.sort(eintraege, function(a, b)
        return a.titel < b.titel
    end)

    return eintraege
end

-- Letzter Versuch bei mehreren Woertern: jedes Wort muss im Namen stecken,
-- die Reihenfolge ist dann egal ("silage mais" findet Maissilage).
local function sucheAlleWoerter(eintraege, begriff)
    local woerter = {}
    for wort in string.gmatch(begriff, "%S+") do
        local kurz = normalisiere(wort, false)
        if kurz ~= "" then
            table.insert(woerter, { kurz, normalisiere(wort, true) })
        end
    end

    if #woerter < 2 then
        return {}
    end

    local treffer = {}
    for _, e in ipairs(eintraege) do
        local titelKurz = normalisiere(e.titel, false)
        local titelLang = normalisiere(e.titel, true)
        local alleDrin = true
        for _, w in ipairs(woerter) do
            if string.find(titelKurz, w[1], 1, true) == nil and string.find(titelLang, w[2], 1, true) == nil then
                alleDrin = false
                break
            end
        end
        if alleDrin then
            table.insert(treffer, e)
        end
    end

    return treffer
end

-- Trefferliste zum Suchfeld. Namen, die mit dem Begriff anfangen, stehen
-- oben, danach die, die ihn irgendwo enthalten; beides alphabetisch, weil
-- die Ausgangsliste schon sortiert ist. Leeres Feld heisst alles.
function FuelltypSuche.filtereListe(eintraege, begriff)
    local alle = eintraege or {}

    if begriff == nil or type(begriff) ~= "string" or string.find(begriff, "%S") == nil then
        local kopie = {}
        for i, e in ipairs(alle) do
            kopie[i] = e
        end
        return kopie
    end

    local kurz = normalisiere(begriff, false)
    local lang = normalisiere(begriff, true)
    if kurz == "" then
        kurz = lang
    end

    local anfang, enthalten = {}, {}
    for _, e in ipairs(alle) do
        local titelKurz = normalisiere(e.titel, false)
        local titelLang = normalisiere(e.titel, true)
        if string.sub(titelKurz, 1, string.len(kurz)) == kurz or string.sub(titelLang, 1, string.len(lang)) == lang then
            table.insert(anfang, e)
        elseif string.find(titelKurz, kurz, 1, true) ~= nil or string.find(titelLang, lang, 1, true) ~= nil then
            table.insert(enthalten, e)
        end
    end

    for _, e in ipairs(enthalten) do
        table.insert(anfang, e)
    end

    if #anfang == 0 then
        return sucheAlleWoerter(alle, begriff)
    end

    return anfang
end

-- Eigenes Fenster --------------------------------------------------------
function FuelltypSuche.ladeDialog()
    if g_gui == nil or g_gui.guis == nil or g_gui.loadGui == nil then
        return false
    end
    -- nach einem Spielstandwechsel kann das Fenster weg sein
    if FuelltypSuche.dialogGeladen and g_gui.guis[FuelltypSuche.DIALOG_NAME] ~= nil then
        return true
    end
    if g_gui.guis[FuelltypSuche.DIALOG_NAME] ~= nil then
        FuelltypSuche.dialogGeladen = true
        return true
    end
    if FuelltypSucheDialog == nil or FuelltypSucheDialog.new == nil then
        return false
    end

    local pfad = (FuelltypSuche.modDir or "") .. FuelltypSuche.DIALOG_XML
    if fileExists ~= nil and not fileExists(pfad) then
        Logging.warning("[FuelltypSuche] Fenster-XML fehlt: %s", tostring(pfad))
        return false
    end

    g_gui:loadGui(pfad, FuelltypSuche.DIALOG_NAME, FuelltypSucheDialog.new(), false)
    FuelltypSuche.dialogGeladen = g_gui.guis[FuelltypSuche.DIALOG_NAME] ~= nil

    if not FuelltypSuche.dialogGeladen then
        Logging.warning("[FuelltypSuche] Fenster konnte nicht geladen werden - es bleibt beim Fenster des Spiels")
    end

    return FuelltypSuche.dialogGeladen
end

function FuelltypSuche.show(callbackFunc, callbackTarget, title, fillLevels, hasInfiniteCapacity)
    local function zeigeOriginal(levels)
        originalShow(callbackFunc, callbackTarget, title, levels, hasInfiniteCapacity)
    end

    -- fremde Aufrufform oder keine Liste: unveraendert durchlassen
    if type(callbackFunc) ~= "function" or type(fillLevels) ~= "table" then
        return zeigeOriginal(fillLevels)
    end

    if not FuelltypSuche.configGelesen then
        FuelltypSuche.leseConfig()
    end

    local eintraege = FuelltypSuche.sammleEintraege(fillLevels)
    if #eintraege < FuelltypSuche.MIN_ANZAHL or g_gui == nil or g_gui.showDialog == nil then
        return zeigeOriginal(fillLevels)
    end

    if not FuelltypSuche.ladeDialog() then
        return zeigeOriginal(fillLevels)
    end

    local dialog = g_gui:showDialog(FuelltypSuche.DIALOG_NAME)
    if dialog == nil or dialog.target == nil or dialog.target.setData == nil then
        return zeigeOriginal(fillLevels)
    end

    local ok = dialog.target:setData(eintraege, callbackFunc, callbackTarget, title,
        hasInfiniteCapacity == true, FuelltypSuche.letzterBegriff)

    if not ok then
        -- Fenster unbrauchbar (Element fehlt): zu und zurueck zum Spiel-Fenster
        if dialog.target.close ~= nil then
            dialog.target:close()
        end
        FuelltypSuche.offeneAktion = function()
            zeigeOriginal(fillLevels)
        end
    end
end

-- Alle anderen Fenster ---------------------------------------------------
-- Laengst nicht jede Station fragt ueber den SiloDialog. Palettenshops auf
-- Karten, Kaufstationen aus Mods und was sonst noch verbaut ist, bringen ihr
-- eigenes Fenster mit einer Pfeilreihe mit, und wie diese Fenster heissen,
-- steht nirgends geschrieben. Deshalb horcht die Mod darauf, dass irgendein
-- Fenster aufgeht, sieht einen Frame spaeter nach, ob darin eine lange Reihe
-- mit Fruchtarten-Namen steckt, und legt nur dann das Suchfeld darueber.
-- Gewaehlt wird in der Reihe selbst: das Fenster darunter bleibt offen und
-- rechnet weiter wie immer. Passt nichts, merkt niemand etwas davon.

local originalRun = nil
local bekannteNamen = nil

-- Auswahlreihen eines Fensters einsammeln: alles mit Texten und setState
local function sammleReihen(element, gefunden)
    if type(element) ~= "table" then
        return
    end

    local texte = element.texts
    if type(texte) == "table" and type(texte[1]) == "string" and type(element.setState) == "function" then
        table.insert(gefunden, element)
    end

    if type(element.elements) == "table" then
        for _, kind in ipairs(element.elements) do
            sammleReihen(kind, gefunden)
        end
    end
end

-- Alle Fruchtarten-Namen des Spielstands, vereinfacht geschrieben. Daran
-- erkennt die Mod eine Auswahlreihe wieder, ganz gleich aus welchem Mod das
-- Fenster stammt. Die Liste steht erst nach dem Laden fest, darum wird sie
-- beim ersten Fenster gebaut und dann behalten.
local function ladeBekannteNamen()
    if bekannteNamen ~= nil then
        return bekannteNamen
    end
    if g_fillTypeManager == nil or type(g_fillTypeManager.fillTypes) ~= "table" then
        return nil
    end

    local namen = {}
    local anzahl = 0
    for _, fillType in pairs(g_fillTypeManager.fillTypes) do
        if type(fillType) == "table" and type(fillType.title) == "string" then
            local name = normalisiere(fillType.title, false)
            if name ~= "" and namen[name] == nil then
                namen[name] = true
                anzahl = anzahl + 1
            end
        end
    end

    if anzahl == 0 then
        return nil
    end

    bekannteNamen = namen
    return bekannteNamen
end

-- Preise, sofern es ein Palettenshop ist: Name (vereinfacht) -> Preis.
-- Fuer jedes andere Fenster bleibt die Spalte leer, dort kennt nur das
-- Fenster selbst seine Zahlen.
local function ladePreise(placeable)
    if type(placeable) ~= "table" or type(placeable.spec_palletBuyingStation) ~= "table" then
        return {}
    end

    local liste = placeable.spec_palletBuyingStation.pallets
    if type(liste) ~= "table" then
        return {}
    end

    local preise = {}
    for _, produkt in ipairs(liste) do
        if type(produkt.title) == "string" then
            preise[normalisiere(produkt.title, false)] = produkt.price or 0
        end
    end

    return preise
end

local function formatPreis(preis)
    if preis == nil or preis <= 0 then
        return ""
    end
    if g_i18n ~= nil and g_i18n.formatMoney ~= nil then
        return g_i18n:formatMoney(preis, 0, true, true)
    end
    return string.format("%d", preis)
end

-- Die Reihe mit den Fruchtarten heraussuchen. Eine Mengen- oder
-- Seitenauswahl daneben faellt durch, weil in ihr keine Namen stehen, und
-- ein Fenster ohne solche Reihe bleibt unangetastet.
local function findeAuswahlReihe(fenster, namen)
    local reihen = {}
    sammleReihen(fenster, reihen)

    local beste, besteTreffer = nil, 0
    for _, reihe in ipairs(reihen) do
        local treffer = 0
        for _, text in ipairs(reihe.texts) do
            if namen[normalisiere(text, false)] then
                treffer = treffer + 1
            end
        end

        -- genug Namen fuer ein Suchfeld, und die Reihe muss ueberwiegend
        -- daraus bestehen
        if treffer >= FuelltypSuche.MIN_ANZAHL and treffer > besteTreffer and treffer * 2 >= #reihe.texts then
            beste = reihe
            besteTreffer = treffer
        end
    end

    return beste
end

-- Rueckruf des Suchfensters: in der Reihe umschalten. Das true sorgt dafuer,
-- dass das Kauffenster Bild und Preis nachzieht.
function FuelltypSuche.waehleInReihe(reihe, index)
    if type(reihe) == "table" and type(reihe.setState) == "function" then
        reihe:setState(index, true)
    end
end

-- Ueberschrift: der Name der Station, wo die Mod ihn kennt, sonst die
-- Ueberschrift des Fensters darunter.
local function holeTitel(fenster, placeable)
    if type(placeable) == "table" and type(placeable.getName) == "function" then
        local name = placeable:getName()
        if type(name) == "string" and name ~= "" then
            return name
        end
    end

    local ziel = fenster.target
    if type(ziel) == "table" then
        for _, feld in ipairs({ "dialogTitleElement", "titleElement", "dialogTextElement" }) do
            local element = ziel[feld]
            if type(element) == "table" and type(element.text) == "string" and element.text ~= "" then
                return element.text
            end
        end
    end

    return FuelltypSuche.getText("FTS_title", "Suchen")
end

-- Ein Fenster ist aufgegangen: taugt es fuer die Suche, legt sich das
-- Suchfeld darueber.
function FuelltypSuche.pruefeFenster()
    -- gilt nur fuer dieses eine Fenster
    local preisQuelle = FuelltypSuche.preisQuelle
    FuelltypSuche.preisQuelle = nil

    if g_gui == nil or g_gui.dialogs == nil or g_gui.showDialog == nil then
        return
    end

    local fenster = g_gui.dialogs[#g_gui.dialogs]
    if type(fenster) ~= "table" or fenster.name == FuelltypSuche.DIALOG_NAME then
        return
    end
    -- das eigene Fenster nie ueber sich selbst legen
    if type(fenster.target) == "table" and fenster.target.ftsList ~= nil then
        return
    end

    local namen = ladeBekannteNamen()
    if namen == nil then
        return
    end

    if not FuelltypSuche.configGelesen then
        FuelltypSuche.leseConfig()
    end

    local reihe = findeAuswahlReihe(fenster, namen)
    if reihe == nil then
        return
    end

    if not FuelltypSuche.ladeDialog() then
        return
    end

    local preise = ladePreise(preisQuelle)
    local eintraege = {}
    for i, text in ipairs(reihe.texts) do
        table.insert(eintraege, {
            index = i,
            titel = text,
            text = formatPreis(preise[normalisiere(text, false)])
        })
    end

    table.sort(eintraege, function(a, b)
        return a.titel < b.titel
    end)

    local titel = holeTitel(fenster, preisQuelle)

    local dialog = g_gui:showDialog(FuelltypSuche.DIALOG_NAME)
    if dialog == nil or dialog.target == nil or dialog.target.setData == nil then
        return
    end

    local ok = dialog.target:setData(eintraege, FuelltypSuche.waehleInReihe, reihe, titel, true,
        FuelltypSuche.letzterBegriff)

    -- Fenster unbrauchbar: wieder zu, dann bleibt die Pfeilreihe darunter
    if not ok and dialog.target.close ~= nil then
        dialog.target:close()
    end
end

-- Das Spiel meldet jedes geoeffnete Fenster ueber das MessageCenter. Beim
-- eigenen Fenster passiert nichts, sonst wird im naechsten Frame
-- nachgesehen - dann stehen die Eintraege der Reihe fest.
function FuelltypSuche:onFensterGeoeffnet(guiName)
    if guiName == FuelltypSuche.DIALOG_NAME then
        return
    end

    FuelltypSuche.offeneAktion = FuelltypSuche.pruefeFenster
end

-- Hook -------------------------------------------------------------------
function FuelltypSuche.setzeHook()
    if originalShow ~= nil then
        return true
    end
    if SiloDialog == nil or type(SiloDialog.show) ~= "function" then
        return false
    end

    originalShow = SiloDialog.show
    SiloDialog.show = FuelltypSuche.show

    return true
end

-- Das Spiel sagt selbst Bescheid, wenn ein Fenster aufgeht - dafuer braucht
-- es keinen Eingriff in die Menues des Spiels.
function FuelltypSuche.setzeAbo()
    if FuelltypSuche.abonniert then
        return true
    end
    if g_messageCenter == nil or g_messageCenter.subscribe == nil then
        return false
    end
    if MessageType == nil or MessageType.GUI_DIALOG_OPENED == nil then
        return false
    end

    g_messageCenter:subscribe(MessageType.GUI_DIALOG_OPENED, FuelltypSuche.onFensterGeoeffnet, FuelltypSuche)
    FuelltypSuche.abonniert = true

    return true
end

-- Nur fuer die Preisspalte: der Palettenshop kennt seine Preise, das Fenster
-- selbst gibt sie nicht her.
function FuelltypSuche.setzeShopHook()
    if originalRun ~= nil then
        return true
    end
    if PalletBuyingStationActivatable == nil or type(PalletBuyingStationActivatable.run) ~= "function" then
        return false
    end

    originalRun = PalletBuyingStationActivatable.run

    PalletBuyingStationActivatable.run = function(self, ...)
        FuelltypSuche.preisQuelle = self.placeable
        return originalRun(self, ...)
    end

    return true
end

-- Beim Laden eines Spielstands faengt alles von vorne an: ein anderer Hof
-- hat andere Fruchtarten, und das Abo von vorhin gilt nicht mehr.
function FuelltypSuche:loadMap(name)
    -- Die Einstellungen stehen hier schon fest, nicht erst beim ersten
    -- Fenster: die Mengenabfrage braucht ihren Schalter frueher.
    FuelltypSuche.configGelesen = false
    FuelltypSuche.leseConfig()

    bekannteNamen = nil
    FuelltypSuche.preisQuelle = nil
    FuelltypSuche.offeneAktion = nil
    FuelltypSuche.abonniert = false
    FuelltypSuche.versuche = 0

    FuelltypSuche.setzeHook()
    FuelltypSuche.setzeShopHook()
    FuelltypSuche.setzeAbo()
end

function FuelltypSuche:deleteMap()
    if g_messageCenter ~= nil and g_messageCenter.unsubscribeAll ~= nil then
        g_messageCenter:unsubscribeAll(FuelltypSuche)
    end

    bekannteNamen = nil
    FuelltypSuche.preisQuelle = nil
    FuelltypSuche.offeneAktion = nil
    FuelltypSuche.abonniert = false
end

-- Mod-Event-Listener: vorgemerkte Aktion im naechsten Frame ausfuehren.
-- Solange SiloDialog und Co. noch fehlen, wird hier nachgeholt.
function FuelltypSuche:update(dt)
    if (originalShow == nil or not FuelltypSuche.abonniert or originalRun == nil) and FuelltypSuche.versuche < 300 then
        FuelltypSuche.versuche = FuelltypSuche.versuche + 1

        local vorher = FuelltypSuche.abonniert
        FuelltypSuche.setzeHook()
        FuelltypSuche.setzeShopHook()
        FuelltypSuche.setzeAbo()

        if not vorher and FuelltypSuche.abonniert then
            Logging.info("[FuelltypSuche] Suchfenster aktiv")
        elseif FuelltypSuche.versuche == 300 and not FuelltypSuche.abonniert then
            Logging.warning("[FuelltypSuche] Kein Zugriff auf die Fenster des Spiels - Mod inaktiv")
        end
    end

    local aktion = FuelltypSuche.offeneAktion
    if aktion ~= nil then
        FuelltypSuche.offeneAktion = nil
        aktion()
    end
end

addModEventListener(FuelltypSuche)
FuelltypSuche.setzeHook()
FuelltypSuche.setzeShopHook()
FuelltypSuche.setzeAbo()
