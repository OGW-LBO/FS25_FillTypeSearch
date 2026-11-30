--
-- Abgabemenge - zweiter Teil der Fuelltyp-Suche
--
-- Begrenzt die Menge, die ein Silo oder eine andere Ladestation mit
-- LoadTrigger beim Befuellen abgibt. Erst wird der Fuelltyp gesucht, dann
-- kommt hier das Eingabefeld des Spiels fuer die Liter; leer lassen heisst
-- alles. Wer nicht gefragt werden will, schaltet es in der config.xml ab
-- (fillTypeSearch.unloadAmount#enabled).
-- Mehr als im Silo liegt oder ins Fahrzeug passt geht nicht, dann wird die
-- Restmenge geladen.
--
-- Der Weg durch LoadTrigger.lua: der Client kommt von onFillTypeSelection
-- ueber setIsLoading in startLoading, danach fuellt der Server in update() mit
-- fillLitersPerMS * dt. Die Mod haengt sich in onFillTypeSelection, schickt
-- die Menge noch vor dem Start-Event ueber dieselbe Verbindung und drosselt
-- auf dem Server die Fuellrate auf den Rest.
--
-- KI-Helfer laufen ueber aiStartLoadingFromTrigger und nicht ueber
-- onFillTypeSelection, die werden also nie begrenzt.
--
-- OGW
--

SiloAbgabemenge = {}
SiloAbgabemenge.PENDING_MS = 10000       -- so lange gilt eine gesendete Menge

SiloAbgabemenge.letzteEigene = nil       -- zuletzt eingegebene Menge (Vorgabe im Eingabefeld)
SiloAbgabemenge.offeneEingabe = nil      -- vorgemerktes Eingabefeld (naechster Frame)

local function jetzt()
    if g_time ~= nil then
        return g_time
    end
    return 0
end

local function text(name, fallback)
    if g_i18n ~= nil and g_i18n.hasText ~= nil and g_i18n.getText ~= nil and g_i18n:hasText(name) then
        return g_i18n:getText(name)
    end
    return fallback
end

local function formatLiter(liter)
    local menge = math.floor(liter + 0.5)
    if g_i18n ~= nil and g_i18n.formatVolume ~= nil then
        return g_i18n:formatVolume(menge, 0)
    end
    return string.format("%d l", menge)
end

local function hinweis(meldung)
    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, meldung)
    end
end

local function getFarmId()
    if g_currentMission ~= nil and g_currentMission.getFarmId ~= nil then
        return g_currentMission:getFarmId()
    end
    return 1
end

-- Event Client -> Server: gewuenschte Menge fuer einen LoadTrigger ------
SiloAbgabemengeEvent = {}

local SiloAbgabemengeEvent_mt = Class(SiloAbgabemengeEvent, Event)
InitEventClass(SiloAbgabemengeEvent, "SiloAbgabemengeEvent")

function SiloAbgabemengeEvent.emptyNew()
    return Event.new(SiloAbgabemengeEvent_mt)
end

function SiloAbgabemengeEvent.new(loadTrigger, limit)
    local self = SiloAbgabemengeEvent.emptyNew()
    self.loadTrigger = loadTrigger
    self.limit = limit or 0
    return self
end

function SiloAbgabemengeEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.loadTrigger)
    streamWriteInt32(streamId, math.max(0, math.floor(self.limit or 0)))
end

function SiloAbgabemengeEvent:readStream(streamId, connection)
    self.loadTrigger = NetworkUtil.readNodeObject(streamId)
    self.limit = streamReadInt32(streamId)
    -- Stream ist vollstaendig gelesen, erst jetzt auswerten
    if g_currentMission ~= nil and g_currentMission:getIsServer() and self.loadTrigger ~= nil then
        SiloAbgabemenge.setPending(self.loadTrigger, self.limit)
    end
end

-- Hilfsfunktionen -------------------------------------------------------

-- Eingabe lesen: "1.500", "1500 l" -> 1500 (nur Ziffern zaehlen).
-- Rueckgabe: Menge in Litern, 0 = leer (alles), nil = ungueltig
function SiloAbgabemenge.leseEingabe(eingabe)
    if eingabe == nil then
        return 0
    end
    if type(eingabe) ~= "string" then
        return nil
    end
    if string.find(eingabe, "%S") == nil then
        return 0
    end
    local ziffern = string.gsub(eingabe, "%D", "")
    if ziffern == "" then
        return nil
    end
    local menge = tonumber(ziffern)
    if menge == nil or menge <= 0 then
        return nil
    end
    return menge
end

-- Moegliche Menge = min(Siloinhalt dieser Fruchtart, freier Platz im Fahrzeug)
function SiloAbgabemenge.getMoeglicheMenge(loadTrigger, fillType)
    local moeglich = math.huge
    local farmId = getFarmId()

    local source = loadTrigger.source
    if not loadTrigger.hasInfiniteCapacity and source ~= nil and source.getAllFillLevels ~= nil then
        local levels = source:getAllFillLevels(farmId)
        if levels ~= nil and levels[fillType] ~= nil then
            moeglich = math.min(moeglich, levels[fillType])
        end
    end

    local object = loadTrigger.validFillableObject
    local fillUnitIndex = loadTrigger.validFillableFillUnitIndex
    if object ~= nil and fillUnitIndex ~= nil and object.getFillUnitFreeCapacity ~= nil then
        local frei = object:getFillUnitFreeCapacity(fillUnitIndex, fillType, farmId)
        if frei ~= nil then
            moeglich = math.min(moeglich, frei)
        end
    end

    return moeglich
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

local function getFuellstand(object, fillUnitIndex)
    if object ~= nil and fillUnitIndex ~= nil and object.getFillUnitFillLevel ~= nil then
        return object:getFillUnitFillLevel(fillUnitIndex)
    end
    return nil
end

-- Zeitraffer: das Spiel multipliziert die Fuellmenge je Frame damit
local function getZeitfaktor(loadTrigger)
    if loadTrigger.useTimeScale and g_currentMission ~= nil
       and g_currentMission.getEffectiveTimeScale ~= nil then
        local skala = g_currentMission:getEffectiveTimeScale()
        if skala ~= nil and skala > 0 then
            return skala
        end
    end
    return 1
end

-- Server-Seite ----------------------------------------------------------
function SiloAbgabemenge.setPending(loadTrigger, limit)
    loadTrigger.saPending = { limit = math.max(0, limit or 0), zeit = jetzt() }
end

function SiloAbgabemenge.triggerStartLoading(self, superFunc, fillType, fillableObject, fillUnitIndex)
    local warAktiv = self.isLoading
    superFunc(self, fillType, fillableObject, fillUnitIndex)

    if self.isServer and not warAktiv and self.isLoading then
        local pending = self.saPending
        self.saPending = nil
        self.saLimit = nil
        self.saGeladen = 0
        if pending ~= nil and pending.limit > 0
           and (jetzt() - pending.zeit) <= SiloAbgabemenge.PENDING_MS then
            self.saLimit = pending.limit
        end
    end
end

function SiloAbgabemenge.triggerStopLoading(self, superFunc)
    local warAktiv = self.isLoading
    superFunc(self)

    if warAktiv and not self.isLoading then
        self.saLimit = nil
        self.saGeladen = 0
    end
end

function SiloAbgabemenge.triggerUpdate(self, superFunc, dt)
    local limit = self.saLimit
    if not self.isServer or not self.isLoading or limit == nil or limit <= 0
       or self.currentFillableObject == nil then
        return superFunc(self, dt)
    end

    local rest = limit - (self.saGeladen or 0)
    if rest <= 0.001 then
        self:setIsLoading(false)
        self:raiseActive()
        return
    end

    local object = self.currentFillableObject
    local fillUnitIndex = self.fillUnitIndex
    local vorher = getFuellstand(object, fillUnitIndex)

    -- Fuellrate fuer diesen Frame auf den Rest drosseln, danach zuruecksetzen.
    -- Der Zeitraffer vervielfacht die Menge je Frame, also hier herausrechnen.
    local origSpeed = self.fillLitersPerMS
    local schritt = dt * getZeitfaktor(self)
    local gedrosselt = origSpeed
    if origSpeed ~= nil and schritt > 0 then
        gedrosselt = math.min(origSpeed, rest / schritt)
        self.fillLitersPerMS = gedrosselt
    end

    superFunc(self, dt)
    self.fillLitersPerMS = origSpeed

    local nachher = getFuellstand(object, fillUnitIndex)
    if vorher ~= nil and nachher ~= nil and nachher > vorher then
        self.saGeladen = (self.saGeladen or 0) + (nachher - vorher)
    elseif vorher == nil or nachher == nil then
        -- Fuellstand nicht lesbar: hoechstens die gedrosselte Menge annehmen
        self.saGeladen = (self.saGeladen or 0) + math.min(rest, (gedrosselt or 0) * schritt)
    end

    if self.isLoading and limit - (self.saGeladen or 0) <= 0.001 then
        self:setIsLoading(false)
    end
end

-- Client-Seite ----------------------------------------------------------
function SiloAbgabemenge.sendeLimit(loadTrigger, limit)
    if g_currentMission:getIsServer() then
        SiloAbgabemenge.setPending(loadTrigger, limit)
    elseif NetworkUtil.getObjectId(loadTrigger) ~= nil then
        g_client:getServerConnection():sendEvent(SiloAbgabemengeEvent.new(loadTrigger, limit))
    end
end

function SiloAbgabemenge.triggerOnFillTypeSelection(self, superFunc, fillType)
    -- nur Spieler-Auswahl aus dem Silo-Dialog; autoStart (ohne Dialog) unveraendert.
    -- automaticFilling wird bewusst NICHT geprueft: auch dann zeigt toggleLoading den Silo-Dialog.
    local objekt = self.validFillableObject
    if g_client == nil or g_gui == nil or self.autoStart or fillType == nil or fillType == FillType.UNKNOWN
       or objekt == nil or not self:getAllowsActivation(objekt) then
        return superFunc(self, fillType)
    end

    -- in der config.xml abgeschaltet: befuellen wie ohne die Mod
    if FuelltypSuche ~= nil and FuelltypSuche.MENGE_FRAGEN == false then
        return superFunc(self, fillType)
    end

    local moeglich = SiloAbgabemenge.getMoeglicheMenge(self, fillType)
    if moeglich < 1 then
        -- weniger als 1 l moeglich: nichts zu waehlen, das Spiel stoppt von selbst
        SiloAbgabemenge.sendeLimit(self, 0)
        return superFunc(self, fillType)
    end

    local trigger = self
    local function starte(limit)
        SiloAbgabemenge.sendeLimit(trigger, limit)
        superFunc(trigger, fillType)
    end

    -- erst im naechsten Frame oeffnen, damit sich der Silo-Dialog vorher schliessen kann
    SiloAbgabemenge.offeneEingabe = { moeglich = moeglich, fillType = fillType, starte = starte }
end

-- Eingabefeld des Spiels (TextInputDialog)
function SiloAbgabemenge.oeffneEingabe(e)
    local moeglich = e.moeglich

    local function fertig(...)
        -- Argumente robust lesen: erster String = Text, erster Boolean = bestaetigt
        local eingabe, bestaetigt = nil, nil
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if eingabe == nil and type(v) == "string" then
                eingabe = v
            elseif bestaetigt == nil and type(v) == "boolean" then
                bestaetigt = v
            end
        end
        if bestaetigt == false then
            return
        end
        local menge = SiloAbgabemenge.leseEingabe(eingabe)
        if menge == nil then
            hinweis(text("SA_ungueltig", "Ungueltige Menge - bitte eine Zahl in Litern eingeben."))
            return
        end
        if menge == 0 or menge >= moeglich - 0.5 then
            -- leer oder mehr als moeglich: alles bzw. die Restmenge laden
            e.starte(0)
        else
            SiloAbgabemenge.letzteEigene = menge
            e.starte(menge)
        end
    end

    local dialog = nil
    if g_gui ~= nil and g_gui.showDialog ~= nil then
        dialog = g_gui:showDialog("TextInputDialog")
    end
    if dialog == nil or dialog.target == nil or dialog.target.setCallback == nil then
        hinweis(text("SA_keineEingabe", "Mengen-Eingabe nicht verfuegbar - es wird alles geladen."))
        e.starte(0)
        return
    end

    if dialog.target.setText ~= nil then
        local maxText = "-"
        if moeglich < math.huge then
            maxText = formatLiter(moeglich)
        end
        dialog.target:setText(string.format(
            text("SA_eingabeText", "%s: Menge in Litern (hoechstens %s, leer = alles)"),
            getFillTypeTitel(e.fillType), maxText))
    end

    local vorgabe = ""
    if SiloAbgabemenge.letzteEigene ~= nil and SiloAbgabemenge.letzteEigene < moeglich then
        vorgabe = tostring(math.floor(SiloAbgabemenge.letzteEigene))
    end
    dialog.target:setCallback(fertig, nil, vorgabe)
end

-- Mod-Event-Listener: vorgemerktes Eingabefeld im naechsten Frame oeffnen
function SiloAbgabemenge:update(dt)
    local e = SiloAbgabemenge.offeneEingabe
    if e ~= nil then
        SiloAbgabemenge.offeneEingabe = nil
        SiloAbgabemenge.oeffneEingabe(e)
    end
end

-- Hooks -----------------------------------------------------------------
local function init()
    if LoadTrigger == nil or LoadTrigger.update == nil or LoadTrigger.startLoading == nil
       or LoadTrigger.stopLoading == nil or LoadTrigger.onFillTypeSelection == nil then
        Logging.warning("[SiloAbgabemenge] LoadTrigger nicht gefunden - Mod inaktiv")
        return
    end

    LoadTrigger.onFillTypeSelection = Utils.overwrittenFunction(LoadTrigger.onFillTypeSelection, SiloAbgabemenge.triggerOnFillTypeSelection)
    LoadTrigger.startLoading = Utils.overwrittenFunction(LoadTrigger.startLoading, SiloAbgabemenge.triggerStartLoading)
    LoadTrigger.stopLoading = Utils.overwrittenFunction(LoadTrigger.stopLoading, SiloAbgabemenge.triggerStopLoading)
    LoadTrigger.update = Utils.overwrittenFunction(LoadTrigger.update, SiloAbgabemenge.triggerUpdate)

    addModEventListener(SiloAbgabemenge)
end

init()
