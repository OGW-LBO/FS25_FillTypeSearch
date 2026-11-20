--
-- Auswahlfenster mit Suchfeld
--
-- Oben wird getippt, darunter steht die Trefferliste und wird mit jedem
-- Buchstaben kuerzer. Enter nimmt die oberste bzw. die markierte Zeile, ein
-- Klick auf eine Zeile nimmt diese. Danach laeuft alles weiter wie nach der
-- Auswahl im Fenster des Spiels: der Rueckruf des LoadTriggers bekommt den
-- Index der Fruchtart.
--
-- Rahmen und Liste nach dem Muster der eigenen Fenster (HelferLohn,
-- Betriebsuebersicht): Class(x, MessageDialog), SmoothList mit
-- setDataSource/setDelegate.
--
-- OGW
--

FuelltypSucheDialog = {}

local FuelltypSucheDialog_mt = Class(FuelltypSucheDialog, MessageDialog)

function FuelltypSucheDialog.new(target, custom_mt)
    local self = FuelltypSucheDialog:superClass().new(target, custom_mt or FuelltypSucheDialog_mt)

    self.alle = {}
    self.zeilen = {}
    self.unendlich = false

    return self
end

function FuelltypSucheDialog:copyAttributes(src)
    FuelltypSucheDialog:superClass().copyAttributes(self, src)

    self.alle = {}
    self.zeilen = {}
    self.unendlich = false
end

function FuelltypSucheDialog:onGuiSetupFinished()
    FuelltypSucheDialog:superClass().onGuiSetupFinished(self)

    if self.ftsList ~= nil then
        self.ftsList:setDataSource(self)
        self.ftsList:setDelegate(self)
    end
end

-- Daten setzen. Rueckgabe false heisst: das Fenster taugt nicht (Element fehlt),
-- der Aufrufer nimmt dann wieder die Auswahl des Spiels.
function FuelltypSucheDialog:setData(eintraege, callbackFunc, callbackTarget, titel, unendlich, vorgabe)
    if self.ftsList == nil or self.ftsSearchInput == nil then
        return false
    end

    self.alle = eintraege or {}
    self.zeilen = {}
    self.unendlich = unendlich == true
    self.callbackFunc = callbackFunc
    self.callbackTarget = callbackTarget
    self.gewaehlt = nil

    if self.dialogTitleElement ~= nil and self.dialogTitleElement.setText ~= nil then
        self.dialogTitleElement:setText(tostring(titel or ""))
    end

    local begriff = vorgabe or ""
    self.ftsSearchInput:setText(begriff)
    self:zeigeTreffer(begriff)

    -- Eingabe sofort scharf schalten, damit man ohne Mausklick tippen kann
    if self.ftsSearchInput.setForcePressed ~= nil then
        self.ftsSearchInput:setForcePressed(true)
    end

    return true
end

function FuelltypSucheDialog:zeigeTreffer(begriff)
    self.zeilen = FuelltypSuche.filtereListe(self.alle, begriff)

    if self.ftsList.reloadData ~= nil then
        self.ftsList:reloadData()
    end
    if #self.zeilen > 0 and self.ftsList.setSelectedIndex ~= nil then
        self.ftsList:setSelectedIndex(1)
    end

    if self.ftsHintElement ~= nil and self.ftsHintElement.setText ~= nil then
        local hinweis = ""
        if #self.zeilen == 0 then
            hinweis = FuelltypSuche.getText("FTS_hintNone", "Kein Treffer - Suchbegriff loeschen zeigt wieder alles")
        elseif begriff ~= nil and begriff ~= "" then
            hinweis = string.format(
                FuelltypSuche.getText("FTS_hintSome", "%d von %d Fruchtarten"), #self.zeilen, #self.alle)
        else
            hinweis = string.format(
                FuelltypSuche.getText("FTS_hintAll", "%d Fruchtarten - Name eintippen zum Suchen"), #self.alle)
        end
        self.ftsHintElement:setText(hinweis)
    end
end

-- Auswahl abschliessen: Fenster zu, Rueckruf im naechsten Frame
function FuelltypSucheDialog:waehle(index)
    local eintrag = self.zeilen[index]
    if eintrag == nil then
        return
    end

    local func = self.callbackFunc
    local target = self.callbackTarget

    self:close()

    if func ~= nil then
        FuelltypSuche.letzterBegriff = self.ftsSearchInput:getText()
        FuelltypSuche.offeneAktion = function()
            func(target, eintrag.index)
        end
    end
end

function FuelltypSucheDialog:waehleMarkierte()
    local index = 1
    if self.ftsList ~= nil and type(self.ftsList.selectedIndex) == "number" and self.ftsList.selectedIndex > 0 then
        index = self.ftsList.selectedIndex
    end
    self:waehle(index)
end

-- Bedienung --------------------------------------------------------------
function FuelltypSucheDialog:onSearchChanged(element, eingabe)
    self:zeigeTreffer(eingabe or "")
end

function FuelltypSucheDialog:onSearchEnter(element)
    self:waehleMarkierte()
end

function FuelltypSucheDialog:onSearchEsc(element)
    -- Esc verlaesst nur das Eingabefeld, das Fenster bleibt offen
end

-- notifyClick liefert (list, section, index, element, wasAlreadySelected);
-- ohne Index nehmen wir die markierte Zeile.
function FuelltypSucheDialog:onListClick(list, section, index)
    if type(index) ~= "number" then
        self:waehleMarkierte()
        return
    end
    self:waehle(index)
end

function FuelltypSucheDialog:onListDoubleClick(list, section, index)
    self:onListClick(list, section, index)
end

function FuelltypSucheDialog:onClickOk()
    self:waehleMarkierte()
    return true
end

function FuelltypSucheDialog:onClickBack()
    self:close()
    return true
end

-- Liste ------------------------------------------------------------------
function FuelltypSucheDialog:getNumberOfSections()
    return 1
end

function FuelltypSucheDialog:getNumberOfItemsInSection(list, section)
    return #(self.zeilen or {})
end

function FuelltypSucheDialog:populateCellForItemInSection(list, section, index, cell)
    local eintrag = (self.zeilen or {})[index]
    if eintrag == nil or cell == nil or cell.getAttribute == nil then
        return
    end

    local name = cell:getAttribute("colName")
    if name ~= nil and name.setText ~= nil then
        name:setText(eintrag.titel or "")
    end

    local menge = cell:getAttribute("colAmount")
    if menge ~= nil and menge.setText ~= nil then
        if type(eintrag.text) == "string" then
            -- fertiger Text, am Palettenshop ist das der Preis
            menge:setText(eintrag.text)
        elseif self.unendlich then
            menge:setText("")
        else
            menge:setText(FuelltypSuche.formatMenge(eintrag.menge))
        end
    end
end
