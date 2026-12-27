-- Nachbau der benutzten WoW-1.12-API fuer Lua 5.0. Zeichnet nichts, merkt sich
-- aber Zustand (sichtbar, Text, Groesse), damit Tests ihn abfragen koennen.
-- Unbekannte Fenster-Methoden loesen einen Fehler aus: so fallen Aufrufe auf,
-- die es in 1.12 nicht gibt.
WOW = { now = 1000, frames = {}, chat = {}, errors = {}, facing = 0,
  continent = 2, zone = 1, pos = { 0.5, 0.5 }, quests = {}, addons = {}, disabled = {} }

getn, tinsert, tremove, sort = table.getn, table.insert, table.remove, table.sort
strfind, strsub, strlen, strlower, strupper, format, gsub, strrep, strbyte, strchar = string.find, string.sub, string.len, string.lower, string.upper, string.format, string.gsub, string.rep, string.byte, string.char
floor, ceil, max, min, mod, abs, sqrt, random = math.floor, math.ceil, math.max, math.min, math.mod, math.abs, math.sqrt, math.random
-- In WoW rechnen die globalen Winkelfunktionen in Grad, math.* im Bogenmass
sin = function(x) return math.sin(math.rad(x)) end
cos = function(x) return math.cos(math.rad(x)) end
time, date = os.time, os.date
function getglobal(n) return _G[n] end
_G = _G or getfenv(0)
function setglobal(n, v) _G[n] = v end
function debugstack() return debug.traceback() end
function debugprofilestop() return os.clock() * 1000 end
function geterrorhandler() return function(e) table.insert(WOW.errors, e) end end
function seterrorhandler() end
function hooksecurefunc() error("gibt es in 1.12 nicht") end
hooksecurefunc = nil
string.gmatch, string.match, math.fmod = nil, nil, nil

local function bits(op)
  return function(a, b)
    local r, p = 0, 1
    while a > 0 or b > 0 do
      if op(math.mod(a, 2), math.mod(b, 2)) then r = r + p end
      a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
  end
end
bit = { band = bits(function(a, b) return a == 1 and b == 1 end), bor = bits(function(a, b) return a == 1 or b == 1 end), bxor = bits(function(a, b) return a ~= b end),
  lshift = function(a, n) return a * 2 ^ n end, rshift = function(a, n) return math.floor(a / 2 ^ n) end }

-- [[ Fenster ]]
local M = {}
local function noop() end
for name in string.gfind([[SetPoint ClearAllPoints SetAllPoints SetFrameStrata SetClampedToScreen SetMovable SetResizable SetMinResize SetMaxResize
 EnableMouse EnableMouseWheel EnableKeyboard RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing StartSizing SetBackdrop SetBackdropColor SetBackdropBorderColor
 SetTexCoord SetBlendMode SetDrawLayer SetGradientAlpha SetGradient SetJustifyH SetJustifyV SetShadowColor SetShadowOffset SetSpacing SetFontObject SetTextFontObject SetHighlightFontObject SetDisabledFontObject SetNonSpaceWrap
 SetNormalTexture SetPushedTexture SetHighlightTexture SetDisabledTexture SetCheckedTexture SetToplevel SetAutoFocus ClearFocus SetFocus HighlightText SetTextInsets SetMaxLetters SetNumeric SetMultiLine AddHistoryLine
 SetScrollChild UpdateScrollChildRect SetHitRectInsets Raise Lower SetPushedTextOffset LockHighlight UnlockHighlight SetAltArrowKeyMode
 SetOwner SetHyperlink SetInventoryItem SetBagItem SetUnit SetMinMaxValues SetValueStep SetOrientation SetThumbTexture SetStatusBarTexture SetStatusBarColor
 SetModel SetPosition SetFacing SetSequence AddMessage ScrollToBottom SetFading SetModelScale SetUserPlaced SetButtonState SetID_ Click_ SetFadeDuration SetTimeVisible SetInsertMode]], "[%w_]+") do M[name] = noop end

function M:GetObjectType() return self.kind end
function M:GetFrameType() return self.kind end
function M:IsObjectType(k) return self.kind == k end
function M:SetParent(p) self.parent_ = p end
function M:GetParent() return self.parent_ end
function M:GetName() return self.name_ end
function M:SetScript(n, f)
  self.scripts[n] = f
end
function M:GetScript(n) return self.scripts[n] end
function M:RegisterEvent(e) self.events[e] = true end
function M:UnregisterEvent(e) self.events[e] = nil end
function M:UnregisterAllEvents() self.events = {} end
function M:Show() local was = self.shown; self.shown = true; if not was then WOW.run(self, "OnShow") end end
function M:Hide() local was = self.shown; self.shown = false; if was then WOW.run(self, "OnHide") end end
function M:IsShown() return self.shown and 1 or nil end
function M:IsVisible() local f = self while f do if not f.shown then return nil end f = f.parent_ end return 1 end
function M:SetWidth(w) assert(type(w) == "number" and w == w, "SetWidth: keine Zahl"); self.w = w end
function M:SetHeight(h) assert(type(h) == "number" and h == h, "SetHeight: keine Zahl"); self.h = h end
function M:GetWidth() return self.w end
function M:GetHeight() return self.h end
function M:GetLeft() return 100 end
function M:GetRight() return 100 + self.w end
function M:GetTop() return 500 end
function M:GetBottom() return 500 - self.h end
function M:GetCenter() return 100 + self.w / 2, 500 - self.h / 2 end
function M:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
function M:GetNumPoints() return 1 end
function M:SetScale(s) assert(tonumber(s) and tonumber(s) > 0); self.scale = tonumber(s) end
function M:GetScale() return self.scale end
function M:GetEffectiveScale() local s, f = 1, self while f do s = s * f.scale; f = f.parent_ end return s end
function M:SetAlpha(a) assert(type(a) == "number" and a == a, "SetAlpha: keine Zahl"); self.alpha = a end
function M:GetAlpha() return self.alpha end
function M:SetFrameLevel(l) assert(type(l) == "number"); self.level = l end
function M:GetFrameLevel() return self.level end
function M:GetFrameStrata() return "MEDIUM" end
function M:SetID(i) self.id = i end
function M:GetID() return self.id or 0 end
function M:GetChildren() return unpack(self.children) end
function M:GetNumChildren() return table.getn(self.children) end
function M:GetRegions() return unpack(self.regions) end
function M:Enable() self.enabled = true end
function M:Disable() self.enabled = false end
function M:IsEnabled() return self.enabled and 1 or 0 end
function M:SetText(t) self.text_ = t ~= nil and tostring(t) or nil; if self.kind == "EditBox" then WOW.run(self, "OnTextChanged") end end
function M:GetText() return self.text_ end
function M:GetStringWidth()
  local t = string.gsub(self.text_ or "", "|c%x%x%x%x%x%x%x%x", "")
  return string.len((string.gsub(t, "|r", ""))) * 6
end
function M:GetTextWidth() return M.GetStringWidth(self) end
function M:GetStringHeight() return 12 end
function M:SetTextColor(r, g, b) assert(type(r) == "number" and type(b) == "number") end
function M:SetFont(f, s, fl) assert(type(s) == "number", "SetFont: Groesse fehlt"); self.font = { f, s, fl } end
function M:GetFont() local f = self.font or { "Fonts\\FRIZQT__.TTF", 12 } return f[1], f[2], f[3] end
function M:SetTexture(t, g, b, a) self.tex_ = t; if type(t) == "number" then self.rgb = { t, g, b } end return 1 end
function M:GetTexture() return self.tex_ end
function M:SetVertexColor(r, g, b, a) assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetVertexColor: keine Farbe"); self.color_ = { r, g, b } end
function M:GetVertexColor() local c = self.color_ or { 1, 1, 1 } return c[1], c[2], c[3], 1 end
function M:SetDesaturated() return 1 end
function M:SetChecked(c) self.checked = c and c ~= 0 and 1 or nil end
function M:GetChecked() return self.checked end
function M:GetCheckedTexture() return nil end
function M:GetNormalTexture() self.nt = self.nt or self:CreateTexture() return self.nt end
M.GetHighlightTexture, M.GetPushedTexture, M.GetDisabledTexture = M.GetNormalTexture, M.GetNormalTexture, M.GetNormalTexture
function M:GetFacing() return WOW.facing end
function M:GetThumbTexture() self.nt = self.nt or self:CreateTexture() return self.nt end
function M:GetZoom() return 0 end
function M:SetZoom() end
function M:GetZoomLevels() return 5 end
function M:GetValue() return self.value or 0 end
function M:SetValue(v) self.value = v end
function M:GetMinMaxValues() return 0, 1 end
function M:NumLines() return table.getn(self.lines) end
function M:ClearLines() self.lines = {} end
function M:AddLine(t, r, g, b) table.insert(self.lines, tostring(t)) end
function M:AddDoubleLine(a, b) table.insert(self.lines, tostring(a) .. " | " .. tostring(b)) end
function M:IsOwned() return nil end
function M:GetScrollChild() return nil end
function M:SetVerticalScroll() end
function M:GetVerticalScroll() return 0 end
function M:GetVerticalScrollRange() return 0 end
function M:Click() WOW.click(self) end
function M:CreateTexture(name) local t = WOW.new("Texture", name, self) table.insert(self.regions, t) return t end
function M:CreateFontString(name) local t = WOW.new("FontString", name, self) table.insert(self.regions, t) return t end

local missing = {}
local meta = { __index = function(t, k)
  if M[k] then return M[k] end
  -- Methodennamen beginnen gross; Datenfelder duerfen fehlen
  if type(k) == "string" and (string.find(k, "^Set%u") or string.find(k, "^Get%u") or string.find(k, "^Is%u") or k == "HookScript") and not missing[k] then
    missing[k] = true
    table.insert(WOW.missing, k)
  end
end }
WOW.missing = {}

function WOW.new(kind, name, parent)
  local f = setmetatable({ kind = kind, name_ = name, parent_ = parent, scripts = {}, events = {}, shown = true, w = 0, h = 0, scale = 1, alpha = 1, level = 1, children = {}, regions = {}, lines = {}, enabled = true }, meta)
  if name then _G[name] = f end
  return f
end

function CreateFrame(kind, name, parent, template)
  assert(type(kind) == "string")
  local f = WOW.new(kind, name, parent)
  if parent then table.insert(parent.children, f); f.level = parent.level + 1 end
  f.template = template
  table.insert(WOW.frames, f)
  if name and template and kind == "GameTooltip" then
    for i = 1, 30 do WOW.new("FontString", name .. "TextLeft" .. i, f); WOW.new("FontString", name .. "TextRight" .. i, f) end
  end
  return f
end

function WOW.run(f, script, a1, a2, a3, a4)
  local s = f.scripts[script]
  if not s then return end
  local ot, o1, o2, o3, o4 = this, arg1, arg2, arg3, arg4
  this, arg1, arg2, arg3, arg4 = f, a1, a2, a3, a4
  local ok, err = xpcall(s, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
  if not ok then table.insert(WOW.errors, script .. " " .. tostring(f.name_) .. ": " .. tostring(err)) end
  this, arg1, arg2, arg3, arg4 = ot, o1, o2, o3, o4
end

function WOW.click(f, button) WOW.run(f, "OnClick", button or "LeftButton") end
function WOW.fire(ev, a1, a2, a3)
  local n = table.getn(WOW.frames)
  for i = 1, n do
    local f = WOW.frames[i]
    if f.events[ev] then
      local old = event
      event = ev
      WOW.run(f, "OnEvent", a1, a2, a3)
      event = old
    end
  end
end
function WOW.tick(seconds, step)
  step = step or 0.05
  local stop = WOW.now + seconds
  while WOW.now < stop do
    WOW.now = WOW.now + step
    local n = table.getn(WOW.frames)
    for i = 1, n do
      local f = WOW.frames[i]
      if f.scripts.OnUpdate and f:IsVisible() then WOW.run(f, "OnUpdate", step) end
    end
  end
end

-- [[ Fenster des Clients ]]
UIParent = CreateFrame("Frame", "UIParent"); UIParent.w, UIParent.h = 1365, 768
WorldFrame = CreateFrame("Frame", "WorldFrame")
WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent); WorldMapFrame.shown = false; WorldMapFrame.w, WorldMapFrame.h = 1024, 768
WorldMapButton = CreateFrame("Button", "WorldMapButton", WorldMapFrame); WorldMapButton.w, WorldMapButton.h = 1002, 668
WorldMapDetailFrame = CreateFrame("Frame", "WorldMapDetailFrame", WorldMapFrame); WorldMapDetailFrame.w, WorldMapDetailFrame.h = 1002, 668
for name in string.gfind("WorldMapPositioningGuide WorldMapZoneMinimapDropDown WorldMapContinentDropDown WorldMapZoneDropDown WorldMapZoomOutButton WorldMapPlayer WorldMapPing WorldMapFrameAreaFrame WorldMapCorpse BlackoutWorld", "%a+") do CreateFrame("Frame", name, WorldMapFrame) end
WorldMapFrameAreaLabel = WorldMapFrame:CreateFontString("WorldMapFrameAreaLabel")
for i = 1, 12 do WorldMapFrame:CreateTexture("WorldMapDetailTile" .. i) end
for i = 1, 40 do WorldMapFrame:CreateTexture("WorldMapOverlay" .. i) end
Minimap = CreateFrame("Minimap", "Minimap", UIParent); Minimap.w, Minimap.h = 140, 140
minimapModel = CreateFrame("Model", nil, Minimap); minimapModel.GetModel = function() return "interface\\minimap\\minimaparrow" end
MinimapCluster = CreateFrame("Frame", "MinimapCluster", UIParent)
for name in string.gfind("GameTooltip WorldMapTooltip ItemRefTooltip ShoppingTooltip1 ShoppingTooltip2", "[%a%d]+") do CreateFrame("GameTooltip", name, UIParent, "GameTooltipTemplate"); _G[name].shown = false end
QuestLogFrame = CreateFrame("Frame", "QuestLogFrame", UIParent); QuestLogFrame.shown = false
QuestLogFrameCloseButton = CreateFrame("Button", "QuestLogFrameCloseButton", QuestLogFrame)
for name in string.gfind("QuestLogDetailScrollFrame QuestLogDetailScrollChildFrame QuestLogListScrollFrame QuestFrame QuestFrameGreetingPanel QuestFrameAcceptButton QuestFrameCompleteButton GossipFrame ChatFrameEditBox TargetFrame QuestWatchFrame QuestTimerFrame UIErrorsFrame FriendsFrame AtlasLootTooltip", "%a+") do CreateFrame("Frame", name, UIParent) end
for name in string.gfind("QuestLogDescriptionTitle QuestLogQuestTitle QuestLogObjectivesText QuestLogQuestDescription QuestLogQuestCount QuestTitleText GossipFrameNpcNameText", "%a+") do QuestLogFrame:CreateFontString(name) end
for i = 1, 25 do CreateFrame("Button", "QuestLogTitle" .. i, QuestLogFrame) end
for i = 1, 32 do CreateFrame("Button", "QuestTitleButton" .. i, UIParent); CreateFrame("Button", "GossipTitleButton" .. i, UIParent) end
CreateFrame("Frame", "ChatFrame1", UIParent)
DEFAULT_CHAT_FRAME = ChatFrame1
function DEFAULT_CHAT_FRAME:AddMessage(t) table.insert(WOW.chat, t) end
SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
GameFontWhite, GameFontNormal, GameFontNormalSmall, GameFontHighlight, GameFontHighlightSmall = WOW.new("Font"), WOW.new("Font"), WOW.new("Font"), WOW.new("Font"), WOW.new("Font")
NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
STANDARD_TEXT_FONT, UNIT_NAME_FONT = "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF"
QUESTLOG_QUESTS_DISPLAYED, UIDROPDOWNMENU_MENU_LEVEL = 6, 1
NUM_CHAT_WINDOWS = 1
QUESTS_DISPLAYED, MAX_NUM_QUESTS, UIMenus = 6, 20, {}
UISpecialFrames, StaticPopupDialogs, SlashCmdList, UIPanelWindows, ChatTypeInfo = {}, {}, {}, {}, {}
RAID_CLASS_COLORS = { WARRIOR = { r = 1, g = 1, b = 1 }, PALADIN = { r = 1, g = 1, b = 1 }, PRIEST = { r = 1, g = 1, b = 1 }, MAGE = { r = 1, g = 1, b = 1 } }
ITEM_QUALITY_COLORS = {}
for i = 0, 6 do ITEM_QUALITY_COLORS[i] = { r = 1, g = 1, b = 1, hex = "|cffffffff" } end
for name in string.gfind("SAVE CANCEL YES NO OKAY ACCEPT CLOSE QUIT_NOW QUEST_COMPLETE COMPLETE FAILED DONE", "[%a_]+") do _G[name] = name end
QUEST_MONSTERS_KILLED, QUEST_ITEMS_NEEDED, QUEST_OBJECTS_FOUND, QUEST_FACTION_NEEDED = "%s slain: %d/%d", "%s: %d/%d", "%s: %d/%d", "%s: %s / %s"
ERR_QUEST_COMPLETE_S = "%s completed."
MiniMapCompassRing = nil

-- [[ Funktionen des Clients ]]
function SecondsToTime(s) return s .. " s" end
function TEXT(t) return t end
function GetTime() return WOW.now end
function GetLocale() return "enUS" end
function GetBuildInfo() return "1.12.1", "5875", "Sep 19 2006", 11200 end
function GetCVar() return "0" end
function SetCVar() end
function IsAddOnLoaded(n) return WOW.addons[n] end
function DisableAddOn(n) WOW.disabled[n] = true end
function EnableAddOn() end
function LoadAddOn() end
function GetNumAddOns() return 0 end
function GetAddOnInfo() end
function GetAddOnMetadata(a, f) return WOW.toc and WOW.toc[f] end
function ReloadUI() WOW.reloaded = true end
function UnitName(u) return u == "player" and "Tester" or nil end
function UnitLevel(u) return WOW.level or 20 end
function UnitRace() return "Human", "Human" end
function UnitClass() return "Paladin", "PALADIN" end
function UnitSex() return 2 end
function UnitXP() return 100 end
function UnitXPMax() return 1000 end
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitExists() return nil end
function UnitIsPlayer() end
function UnitIsDead() return WOW.dead end
function UnitIsGhost() return nil end
function UnitIsUnit() end
function UnitInParty() end
function UnitInRaid() end
function UnitIsConnected() end
function UnitOnTaxi() end
function UnitAffectingCombat() end
function UnitBuff() end
function UnitDebuff() end
function UnitCreatureType() end
function GetRealmName() return "Testreich" end
function GetNumPartyMembers() return 0 end
function GetNumRaidMembers() return 0 end
function GetGuildInfo() end
function GetNumSkillLines() return 0 end
function GetSkillLineInfo() end
function GetNumTrackingTypes() return 0 end
function GetTrackingTexture() end
function GetInventoryItemLink() end
function GetContainerNumSlots() return 0 end
function GetContainerItemLink() end
function GetContainerItemInfo() end
function GetItemInfo() end
function GetItemQualityColor() return 1, 1, 1, "|cffffffff" end
function GetNumFactions() return 0 end
function GetFactionInfo() end
function GetInstanceInfo() end
function IsInInstance() end
function IsShiftKeyDown() return WOW.shift end
function IsControlKeyDown() return WOW.ctrl end
function IsAltKeyDown() return WOW.alt end
function MouseIsOver(f) return WOW.over == f end
function GetMouseFocus() return WOW.over end
function GetCursorPosition() return 400, 300 end
function GetScreenWidth() return 1365 end
function GetScreenHeight() return 768 end
function GetFramerate() return 60 end
function GetNetStats() return 0, 0, 0 end
function PlaySound() end
function PlaySoundFile() end
function SendAddonMessage() end
function SendChatMessage() error("Test darf nicht chatten") end
function GetMinimapShape() end
function GameTooltip_SetDefaultAnchor() end
function StaticPopup_Show(n) assert(StaticPopupDialogs[n], n); WOW.popup = n; return WOW.new("Frame", "StaticPopup1") end
function ShowUIPanel(f) f:Show() end
function HideUIPanel(f) f:Hide() end
function ToggleWorldMap() if WorldMapFrame:IsShown() then WorldMapFrame:Hide() else WorldMapFrame:Show() end end
for name in string.gfind("QuestLog_Update QuestLog_UpdateQuestDetails QuestWatch_Update WorldMapFrame_Update WorldMapFrame_OnUpdate UIDropDownMenu_Initialize UIDropDownMenu_AddButton UIDropDownMenu_SetWidth UIDropDownMenu_SetSelectedID UIDropDownMenu_SetText UIDropDownMenu_SetButtonWidth UIDropDownMenu_JustifyText ToggleDropDownMenu CloseDropDownMenus ChatFrame_OnEvent ChatFrame_OnHyperlinkShow SetItemRef ContainerFrameItemButton_OnClick QuestLogTitleButton_OnClick QuestLogTitleButton_OnEnter QuestFrameProgressPanel_OnShow WorldMapZoneButton_OnClick WorldMapButton_OnClick WorldMapButton_OnUpdate QuestLog_SetSelection AbandonQuest SetAbandonQuest AcceptQuest CompleteQuest GetQuestReward PanelTemplates_TabResize UIFrameFadeIn UIFrameFadeOut GetLootSourceInfo WorldMapFrame_UpdateUnits RunScript ScrollFrameTemplate_OnMouseWheel StaticPopup_EditBoxOnTextChanged PanelTemplates_SetTab AddQuestWatch RemoveQuestWatch InitializeQuestLog", "[%w_]+") do _G[name] = noop end
function UIDropDownMenu_CreateInfo() return {} end
function GetQuestGreenRange() return 5 end
function GetDifficultyColor(level) assert(type(level) == "number") return { r = 1, g = 0.82, b = 0 } end

-- Karte
WOW.zones = { { }, { } }
function GetMapContinents() return "Kalimdor", "Eastern Kingdoms" end
function GetMapZones(c) return unpack(WOW.zones[c] or {}) end
function GetCurrentMapContinent() return WOW.continent end
function GetCurrentMapZone() return WOW.zone end
function GetMapInfo() return "Map" .. WOW.continent .. "_" .. WOW.zone, 1002, 668 end
function GetRealZoneText() return WOW.realzone or WOW.zones[WOW.home[1]][WOW.home[2]] end
GetZoneText, GetMinimapZoneText = GetRealZoneText, GetRealZoneText
function GetSubZoneText() return "" end
function SetMapZoom(c, z) WOW.continent, WOW.zone = c, z or 0; WOW.fire("WORLD_MAP_UPDATE") end
function SetMapToCurrentZone() if WOW.continent ~= WOW.home[1] or WOW.zone ~= WOW.home[2] then SetMapZoom(WOW.home[1], WOW.home[2]) end end
function GetPlayerMapPosition(u)
  if u ~= "player" or WOW.continent ~= WOW.home[1] or WOW.zone ~= WOW.home[2] then return 0, 0 end
  return WOW.pos[1], WOW.pos[2]
end
function GetCorpseMapPosition() if WOW.dead then return 0.6, 0.6 end return 0, 0 end
function GetNumMapLandmarks() return 0 end
function GetNumMapOverlays() return 0 end
function GetMapOverlayInfo() end
function UpdateMapHighlight() end

-- Questlog: WOW.quests = { { title, level, header, complete, objectives = { { text, type, done } } } }
function GetNumQuestLogEntries() local q = 0 for _, d in ipairs(WOW.quests) do if not d.header then q = q + 1 end end return table.getn(WOW.quests), q end
function GetQuestLogTitle(i)
  local q = WOW.quests[i]
  if not q then return nil end
  return q.title, q.level or 0, nil, q.header and 1 or nil, nil, q.complete and 1 or nil
end
function GetNumQuestLeaderBoards(i) local q = WOW.quests[i or WOW.selected or 0] return q and q.objectives and table.getn(q.objectives) or 0 end
function GetQuestLogLeaderBoard(n, i) local q = WOW.quests[i or WOW.selected or 0] local o = q and q.objectives and q.objectives[n] if o then return o[1], o[2], o[3] and 1 or nil end end
function GetQuestLogSelection() return WOW.selected or 0 end
function SelectQuestLogEntry(i) WOW.selected = i end
function GetQuestLogQuestText() local q = WOW.quests[WOW.selected or 0] return q and q.desc or "", q and q.obj or "" end
function GetQuestLogPushable() end
function GetQuestLogTimeLeft() end
function GetQuestLogRequiredMoney() return 0 end
function GetAbandonQuestName() end
function IsQuestWatched() return nil end
function GetNumQuestWatches() return 0 end
function GetQuestIndexForWatch() end
function GetNumQuestItems() return 0 end
function ExpandQuestHeader() end
function CollapseQuestHeader() end
function GetMoney() return 0 end
function GetTitleText() return "" end

-- [[ Addon laden ]]
function WOW.load(root)
  WOW.toc = {}
  local files = {}
  for line in io.lines(root .. "Wegweiser.toc") do
    line = string.gsub(line, "\r", "")
    local _, _, key, value = string.find(line, "^## ([%w%-]+): (.*)$")
    if key then WOW.toc[key] = value elseif line ~= "" and not string.find(line, "^#") then table.insert(files, (string.gsub(line, "\\", "/"))) end
  end
  for _, file in ipairs(files) do
    local chunk, err = loadfile(root .. file)
    if not chunk then error(err) end
    local ok, e = xpcall(chunk, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
    if not ok then table.insert(WOW.errors, "LADEN " .. file .. ": " .. tostring(e)) end
  end
  return table.getn(files)
end
function WOW.login()
  WOW.fire("ADDON_LOADED", "Wegweiser")
  WOW.fire("VARIABLES_LOADED")
  WOW.fire("PLAYER_LOGIN")
  WOW.fire("PLAYER_ENTERING_WORLD")
  WOW.fire("QUEST_LOG_UPDATE")
end
