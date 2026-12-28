if WW_Blocked then return end -- multi api compat
local compat = pfQuestCompat
local L = pfQuest_Loc

-- Performance: cache frequently-used globals
local pairs = pairs
local getn = table.getn

pfQuest_history = pfQuest_history or {}
pfQuest_colors = pfQuest_colors or {}
pfQuest_config = pfQuest_config or {}

local reset = {
  config = function()
    local dialog = StaticPopupDialogs["PFQUEST_RESET"]
    dialog.text = L["Do you really want to reset the configuration?"]
    dialog.OnAccept = function()
      pfQuest_config = nil
      ReloadUI()
    end

    StaticPopup_Show("PFQUEST_RESET")
  end,
  history = function()
    local dialog = StaticPopupDialogs["PFQUEST_RESET"]
    dialog.text = L["Do you really want to reset the quest history?"]
    dialog.OnAccept = function()
      pfQuest_history = nil
      ReloadUI()
    end

    StaticPopup_Show("PFQUEST_RESET")
  end,
  cache = function()
    local dialog = StaticPopupDialogs["PFQUEST_RESET"]
    dialog.text = L["Do you really want to reset the caches?"]
    dialog.OnAccept = function()
      pfQuest_questcache = nil
      ReloadUI()
    end

    StaticPopup_Show("PFQUEST_RESET")
  end,
  everything = function()
    local dialog = StaticPopupDialogs["PFQUEST_RESET"]
    dialog.text = L["Do you really want to reset everything?"]
    dialog.OnAccept = function()
      pfQuest_config, pfBrowser_fav, pfQuest_history, pfQuest_colors, pfQuest_server, pfQuest_questcache = nil
      ReloadUI()
    end

    StaticPopup_Show("PFQUEST_RESET")
  end,
}

StaticPopupDialogs["PFQUEST_DBURL"] = {
  text = L["Quest Database URL\nUse a homepage URL or a prefix ending with ?quest="],
  button1 = SAVE,
  button2 = CANCEL,
  hasEditBox = 1,
  maxLetters = 255,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
  OnShow = function()
    local editBox = getglobal(this:GetName() .. "EditBox")
    local saved = pfQuest_global and pfQuest_global["dburl"]
    editBox:SetText(saved and saved ~= "" and saved or "https://database.ravencraft.io/?quest=")
    editBox:HighlightText()
  end,
  OnAccept = function()
    local popup = this:GetParent()
    local editBox = popup and getglobal(popup:GetName() .. "EditBox")
    if not editBox then return end
    pfQuest_global = pfQuest_global or {}
    pfQuest_global["dburl"] = editBox:GetText()
  end,
  EditBoxOnEnterPressed = function()
    local parent = this:GetParent()
    pfQuest_global = pfQuest_global or {}
    pfQuest_global["dburl"] = this:GetText()
    parent:Hide()
  end,
}

local function OpenDatabaseURL()
  StaticPopup_Show("PFQUEST_DBURL")
end

local minimapRefreshMenu
local function OpenMinimapRefreshSelector()
  if not minimapRefreshMenu then
    minimapRefreshMenu = CreateFrame("Frame", "pfQuestMinimapRefreshMenu", UIParent, "UIDropDownMenuTemplate")
    local modeLabels = { smooth = L["Smooth"], balanced = L["Balanced"], performance = L["Performance"] }
    UIDropDownMenu_Initialize(minimapRefreshMenu, function()
      for _, mode in ipairs({ "smooth", "balanced", "performance" }) do
        local info = UIDropDownMenu_CreateInfo()
        info.text = modeLabels[mode] or mode
        info.value = mode
        info.checked = pfQuest_config["minimaprefresh"] == mode
        info.func = function()
          pfQuest_config["minimaprefresh"] = this.value
          if pfMap then
            pfMap.minimapTick = nil
            pfMap.minimapAnchorAt = nil
            pfMap:UpdateMinimap()
          end
        end
        UIDropDownMenu_AddButton(info)
      end
    end)
  end
  ToggleDropDownMenu(1, nil, minimapRefreshMenu, this, 0, 0)
end

-- default config
pfQuest_defconfig = {
  { -- 1: All Quests; 2: Tracked; 3: Manual; 4: Hide; 5: Current Zone Only
    config = "trackingmethod",
    text = nil,
    default = 1,
    type = nil,
  },
  {
    config = "questpinlevelrange",
    text = nil,
    default = "off",
    type = nil,
  },
  {
    config = "questpinleveldirection",
    text = nil,
    default = "lower",
    type = nil,
  },

  { text = L["Interface"], default = nil, type = "header", page = "general" },
  { text = L["Enable World Map Menu"], default = "1", type = "checkbox", config = "worldmapmenu" },
  { text = L["Enable Minimap Button"], default = "1", type = "checkbox", config = "minimapbutton" },
  { text = L["Enable Quest Log Buttons"], default = "1", type = "checkbox", config = "questlogbuttons" },
  { text = L["Enable Quest Link Support"], default = "1", type = "checkbox", config = "questlinks" },
  { text = L["Information & Tooltips"], default = nil, type = "header", page = "general" },
  { text = L["Quest Database URL"], default = "1", type = "button", func = OpenDatabaseURL },
  { text = L["Show Database IDs"], default = "0", type = "checkbox", config = "showids" },
  { text = L["Draw Favorites On Login"], default = "0", type = "checkbox", config = "favonlogin" },
  { text = L["Minimum Item Drop Chance"], default = "1", type = "text", config = "mindropchance", tooltip = L["Filters known item drop sources below this percentage. Vendors are unaffected. Active quest markers refresh after saving; repeat a database search to refresh its existing markers."] },
  { text = L["Show Tooltips"], default = "1", type = "checkbox", config = "showtooltips" },
  { text = L["Show Help On Tooltips"], default = "1", type = "checkbox", config = "tooltiphelp" },
  { text = L["Show Level On Quest Log"], default = "0", type = "checkbox", config = "questloglevel" },

  { text = L["Quest Tracker"], default = nil, type = "header", page = "tracker" },
  { text = L["Enable Quest Tracker"], default = "1", type = "checkbox", config = "showtracker" },
  { text = L["Lock Position"], default = "1", type = "checkbox", config = "trackerlock", tooltip = L["Tracker, arrow and minimap button cannot be moved while this is checked."] },
  { text = L["Sort Quests By"], default = "level", type = "choice", config = "trackerquestsort", choices = {
    { "level", L["Level"] }, { "distance", L["Distance"] }, { "zone", L["Zone"] },
  } },
  { text = L["Unfold All Objectives"], default = "0", type = "checkbox", config = "trackerexpand", tooltip = L["Quests in progress are always unfolded until you fold them yourself."] },
  { text = L["Show Quest Level"], default = "1", type = "checkbox", config = "trackerlevel" },
  { text = L["Show Distance"], default = "1", type = "checkbox", config = "trackerdistance", tooltip = L["Distance to the nearest objective of each quest, or the name of its zone."] },
  { text = L["Appearance"], default = nil, type = "header", page = "tracker" },
  { text = L["Font Size"], default = "12", type = "number", config = "trackerfontsize", min = 8, max = 20, step = 1 },
  { text = L["Maximum Width"], default = "300", type = "number", config = "trackerwidth", min = 160, max = 500, step = 20 },
  { text = L["Background Opacity"], default = "0", type = "number", config = "trackeralpha", min = 0, max = 1, step = 0.1 },

  { text = L["Navigation Arrow"], default = nil, type = "header", page = "arrow" },
  { text = L["Show Arrow"], default = "1", type = "checkbox", config = "arrow" },
  { text = L["Arrow Size"], default = "1.0", type = "number", config = "arrowscale", min = 0.5, max = 3, step = 0.1 },
  { text = L["Arrow Points To"], default = "area", type = "choice", config = "arrowpoint", choices = {
    { "area", L["Area Center"] }, { "spawn", L["Closest Spawn"] },
  }, tooltip = L["Area Center leads you to where most targets are. Closest Spawn leads you to the nearest single target."] },
  { text = L["Switch To Closer Objectives"], default = "1", type = "checkbox", config = "arrowswitch", tooltip = L["While no quest is selected, the arrow changes to another objective as soon as that one is clearly closer."] },
  { text = L["Guide Across Zones"], default = "1", type = "checkbox", config = "arrowzones", tooltip = L["Also points to objectives in other zones of the same continent."] },
  { text = L["Follow Moving NPCs Live"], default = "1", type = "checkbox", config = "livetrack", tooltip = L["Points to where an NPC really is, as long as you target it or hover over it. Needs UnitXP_SP3 or SuperWoW."] },
  { text = L["Target Quest NPCs Automatically"], default = "1", type = "checkbox", config = "livetarget", tooltip = L["Targets the quest giver the arrow leads to as soon as it is close. Only outside combat and only while you have no target."] },
  { text = L["Fade Other Quests On The Map"], default = "1", type = "checkbox", config = "arrowdim", tooltip = L["While a quest is selected, markers of all other quests are shown faded."] },
  { text = L["Reset Arrow Position"], default = "1", type = "button", func = function()
    pfQuest_config["arrowpos"] = nil
    pfQuest.route.arrow:ClearAllPoints()
    pfQuest.route.arrow:SetPoint("CENTER", 0, -100)
  end },
  { text = L["Quest Markers"], default = nil, type = "header", page = "questing" },
  { text = L["Quest Objective Spawn Points (World Map)"], default = "1", type = "checkbox", config = "showspawn" },
  {
    text = L["Quest Objective Spawn Points (Mini Map)"],
    default = "1",
    type = "checkbox",
    config = "showspawnmini",
  },
  { text = L["Quest Objective Icons (World Map)"], default = "1", type = "checkbox", config = "showcluster" },
  { text = L["Quest Objective Icons (Mini Map)"], default = "0", type = "checkbox", config = "showclustermini" },
  { text = L["Hide Quest Pins In Unexplored Areas"], default = "0", type = "checkbox", config = "hideunexplored" },
  { text = L["Display Available Quest Givers"], default = "1", type = "checkbox", config = "allquestgivers" },
  { text = L["Display Current Quest Givers"], default = "1", type = "checkbox", config = "currentquestgivers" },
  { text = L["Display Low Level Quest Givers"], default = "0", type = "checkbox", config = "showlowlevel" },
  { text = L["Display Level+3 Quest Givers"], default = "0", type = "checkbox", config = "showhighlevel" },
  { text = L["Display Event & Daily Quests"], default = "0", type = "checkbox", config = "showfestival" },
  { text = L["Display Repeatable Quests"] .. " |cffffcc00[Beta]|r", default = "0", type = "checkbox", config = "showrepeatable", tooltip = L["Show known repeatable quest offers with blue exclamation marks. Existing quest requirements still apply. Updates after accepting or turning in a quest are still being tested. Some repeatable quests may be missing; please report them with the quest name and ID if known."] },

  { text = L["Marker Size"], default = nil, type = "header", page = "map" },
  { text = L["Icons (World Map)"], default = "20", type = "number", config = "pinsize", min = 8, max = 40, step = 1 },
  { text = L["Spawn Points (World Map)"], default = "9", type = "number", config = "spawnsize", min = 4, max = 30, step = 1 },
  { text = L["Icons (Minimap)"], default = "16", type = "number", config = "minipinsize", min = 8, max = 32, step = 1 },
  { text = L["Spawn Points (Minimap)"], default = "10", type = "number", config = "minispawnsize", min = 4, max = 24, step = 1 },

  { text = L["Map & Minimap"], default = nil, type = "header", page = "map" },
  { text = L["Quest Color Around Icons"], default = "1", type = "checkbox", config = "clusterring" },
  { text = L["Enable Minimap Nodes"], default = "1", type = "checkbox", config = "minimapnodes" },
  { text = L["Minimap Marker Refresh"], default = "smooth", type = "button", func = OpenMinimapRefreshSelector },
  { text = L["Use Icons For Tracking Nodes"], default = "1", type = "checkbox", config = "trackingicons" },
  { text = L["Use Monochrome Cluster Icons"], default = "0", type = "checkbox", config = "clustermono" },
  { text = L["Use Cut-Out Minimap Node Icons"], default = "1", type = "checkbox", config = "cutoutminimap" },
  { text = L["Use Cut-Out World Map Node Icons"], default = "0", type = "checkbox", config = "cutoutworldmap" },
  { text = L["Color Map Nodes By Spawn"], default = "0", type = "checkbox", config = "spawncolors" },
  { text = L["World Map Node Transparency"], default = "1.0", type = "number", config = "worldmaptransp", min = 0.1, max = 1, step = 0.1 },
  { text = L["Minimap Node Transparency"], default = "1.0", type = "number", config = "minimaptransp", min = 0.1, max = 1, step = 0.1 },
  { text = L["Node Fade Transparency"], default = "0.3", type = "number", config = "nodefade", min = 0.1, max = 1, step = 0.1 },
  { text = L["Highlight Nodes On Mouseover"], default = "1", type = "checkbox", config = "mouseover" },

  { text = L["Routing"], default = nil, type = "header", page = "arrow" },
  { text = L["Show Route Between Objects"], default = "1", type = "checkbox", config = "routes" },
  { text = L["Include Unified Quest Locations"], default = "1", type = "checkbox", config = "routecluster" },
  { text = L["Include Quest Enders"], default = "1", type = "checkbox", config = "routeender" },
  { text = L["Include Quest Starters"], default = "0", type = "checkbox", config = "routestarter" },
  { text = L["Show Route On Minimap"], default = "0", type = "checkbox", config = "routeminimap" },

  { text = L["Quest Information"], default = nil, type = "header", page = "questing" },
  { text = L["Quest List On The World Map"], default = "1", type = "checkbox", config = "maplist", tooltip = L["Button on the map that opens a list of all quests in the shown zone, sorted by quest chain."] },
  { text = L["Show Finished Quests In The List"], default = "1", type = "checkbox", config = "listdone" },
  { text = L["Show Rewards In Tooltips"], default = "1", type = "checkbox", config = "rewardtips" },

  { text = L["Creature Loot"], default = nil, type = "header", page = "features" },
  { text = L["Show Loot In Creature Tooltips"], default = "1", type = "checkbox", config = "loottips", tooltip = L["Hold Ctrl+Alt over a creature to open the complete list."] },
  { text = L["Number Of Items"], default = "5", type = "number", config = "lootlines", min = 1, max = 15, step = 1 },
  { text = L["Minimum Quality"], default = "0", type = "choice", config = "lootquality", choices = {
    { "0", L["Poor"] }, { "1", L["Common"] }, { "2", L["Uncommon"] }, { "3", L["Rare"] }, { "4", L["Epic"] },
  } },

  { text = L["Data & Reset"], default = nil, type = "header", page = "general" },
  { text = L["Reset Configuration"], default = "1", type = "button", func = reset.config },
  { text = L["Reset Quest History"], default = "1", type = "button", func = reset.history },
  { text = L["Reset Cache"], default = "1", type = "button", func = reset.cache },
  { text = L["Reset Everything"], default = "1", type = "button", func = reset.everything },
}

StaticPopupDialogs["PFQUEST_RESET"] = {
  button1 = YES,
  button2 = NO,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

StaticPopupDialogs["PFQUEST_RELOAD_REQUIRED"] = {
  text = L["This setting requires a UI reload to take effect."],
  button1 = L["Reload UI"],
  button2 = L["Later"],
  OnAccept = ReloadUI,
  timeout = 0,
  whileDead = 1,
  hideOnEscape = 1,
}

pfQuestConfig = CreateFrame("Frame", "pfQuestConfig", UIParent)
pfQuestConfig:Hide()
pfQuestConfig:SetWidth(280)
pfQuestConfig:SetHeight(550)
pfQuestConfig:SetPoint("CENTER", 0, 0)
pfQuestConfig:SetFrameStrata("HIGH")
pfQuestConfig:SetMovable(true)
pfQuestConfig:EnableMouse(true)
pfQuestConfig:SetClampedToScreen(true)

pfQuestConfig:SetScript("OnMouseDown", function()
  this:StartMoving()
end)

pfQuestConfig:SetScript("OnMouseUp", function()
  this:StopMovingOrSizing()
end)

pfQuestConfig:SetScript("OnShow", function()
  this:UpdateConfigEntries()
  if pfQuestChangelog then pfQuestChangelog:UpdateButton() end
end)

pfQuestConfig.vpos = 40

pfUI.api.CreateBackdrop(pfQuestConfig, nil, true, 0.75)
table.insert(UISpecialFrames, "pfQuestConfig")

-- detect current addon path
pfQuestConfig.path = "Interface\\AddOns\\Wegweiser"
pfQuestConfig.version = tostring(GetAddOnMetadata("Wegweiser", "Version") or "unknown")

pfQuestConfig.title = pfQuestConfig:CreateFontString("Status", "LOW", "GameFontNormal")
pfQuestConfig.title:SetFontObject(GameFontWhite)
pfQuestConfig.title:SetPoint("TOP", pfQuestConfig, "TOP", 0, -8)
pfQuestConfig.title:SetJustifyH("LEFT")
pfQuestConfig.title:SetFont(pfUI.font_default, 14)
pfQuestConfig.title:SetText("Wegweiser " .. L["Config"])

pfQuestConfig.close = CreateFrame("Button", "pfQuestConfigClose", pfQuestConfig)
pfQuestConfig.close:SetPoint("TOPRIGHT", -5, -5)
pfQuestConfig.close:SetHeight(20)
pfQuestConfig.close:SetWidth(20)
pfQuestConfig.close.texture = pfQuestConfig.close:CreateTexture("pfQuestionDialogCloseTex")
pfQuestConfig.close.texture:SetTexture(pfQuestConfig.path .. "\\compat\\close")
pfQuestConfig.close.texture:ClearAllPoints()
pfQuestConfig.close.texture:SetPoint("TOPLEFT", pfQuestConfig.close, "TOPLEFT", 4, -4)
pfQuestConfig.close.texture:SetPoint("BOTTOMRIGHT", pfQuestConfig.close, "BOTTOMRIGHT", -4, 4)

pfQuestConfig.close.texture:SetVertexColor(1, 0.25, 0.25, 1)
pfUI.api.SkinButton(pfQuestConfig.close, 1, 0.5, 0.5)
local function CloseConfigWindow()
  if pfQuestConfig.mapAppearancePending and pfMap and pfMap.ApplyMapAppearance then
    pfMap:ApplyMapAppearance()
    pfQuestConfig.mapAppearancePending = nil
  end
  if pfQuestConfig.trackingIconsPending and pfMap and pfMap.RefreshTrackingIcons then
    pfMap:RefreshTrackingIcons()
    pfQuestConfig.trackingIconsPending = nil
  end
  if pfQuestConfig.continentSettingsPending and pfMap and pfMap.ApplyContinentSettings then
    pfMap:ApplyContinentSettings(pfQuestConfig.continentSettingsPending)
    pfQuestConfig.continentSettingsPending = nil
  end
  if pfQuestConfig.trackerAppearancePending and pfQuest.tracker and pfQuest.tracker.ApplyAppearance then
    pfQuest.tracker.ApplyAppearance(pfQuestConfig.trackerAppearancePending)
    pfQuestConfig.trackerAppearancePending = nil
  end
  if pfQuestConfig.questFiltersPending then
    if pfDatabase and pfDatabase.InvalidateHDBQuestGiverRequest then
      pfDatabase:InvalidateHDBQuestGiverRequest()
    end
    pfQuest.updateQuestGivers = true
    pfQuestConfig.questFiltersPending = nil
  end
  if pfQuestConfig.partySettingsPending and pfMap and pfMap.ApplyPartySettings then
    pfMap:ApplyPartySettings(pfQuestConfig.partySettingsPending)
    pfQuestConfig.partySettingsPending = nil
  end
  if pfQuestConfig.itemSourceSettingsPending and pfQuest.RefreshItemSourceSettings then
    pfQuest:RefreshItemSourceSettings()
    pfQuestConfig.itemSourceSettingsPending = nil
  end
  if pfQuestConfig.lootSettingsPending and pfQuestLoot and pfQuestLoot.ApplySettings then
    pfQuestLoot.ApplySettings()
    pfQuestConfig.lootSettingsPending = nil
  end
  pfQuestConfig:Hide()
  if pfQuestConfig.reloadRequired then
    if pfUI and pfUI.api and pfUI.api.CreateQuestionDialog then
      pfUI.api.CreateQuestionDialog(
        L["This setting requires a UI reload to take effect."],
        { L["Reload UI"], ReloadUI },
        { L["Later"], function() end }
      )
    else
      StaticPopup_Show("PFQUEST_RELOAD_REQUIRED")
    end
  end
end
pfQuestConfig.close:SetScript("OnClick", function()
  CloseConfigWindow()
end)

pfQuestConfig.welcome = CreateFrame("Button", "pfQuestConfigWelcome", pfQuestConfig)
pfQuestConfig.welcome:SetWidth(160)
pfQuestConfig.welcome:SetHeight(28)
pfQuestConfig.welcome:SetPoint("BOTTOMLEFT", 10, 10)
pfQuestConfig.welcome:SetScript("OnClick", function()
  pfQuestConfig:Hide()
  pfQuestInit:Show()
end)
pfQuestConfig.welcome.text = pfQuestConfig.welcome:CreateFontString("Caption", "LOW", "GameFontWhite")
pfQuestConfig.welcome.text:SetAllPoints(pfQuestConfig.welcome)
pfQuestConfig.welcome.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
pfQuestConfig.welcome.text:SetText(L["Welcome Screen"])
pfUI.api.SkinButton(pfQuestConfig.welcome)

-- Match the footer actions; unread highlighting is static, with no timer.
pfQuestConfig.changelog = CreateFrame("Button", "pfQuestConfigChangelog", pfQuestConfig)
pfQuestConfig.changelog:SetWidth(120)
pfQuestConfig.changelog:SetHeight(28)
pfQuestConfig.changelog:SetPoint("LEFT", pfQuestConfig.welcome, "RIGHT", 8, 0)
pfQuestConfig.changelog:SetScript("OnClick", function() pfQuestChangelog:Show() end)
pfQuestConfig.changelog.text = pfQuestConfig.changelog:CreateFontString("Caption", "LOW", "GameFontWhite")
pfQuestConfig.changelog.text:SetAllPoints(pfQuestConfig.changelog)
pfQuestConfig.changelog.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
pfQuestConfig.changelog.text:SetText(L["Changelog"])
pfUI.api.SkinButton(pfQuestConfig.changelog)
local unread = CreateFrame("Frame", nil, pfQuestConfig.changelog)
pfQuestConfig.changelog.unreadBorder = unread
unread:SetAllPoints(pfQuestConfig.changelog)
unread:SetFrameLevel(pfQuestConfig.changelog:GetFrameLevel() + 1)
for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
  local edge = unread:CreateTexture(nil, "OVERLAY")
  edge:SetTexture("Interface\\Buttons\\WHITE8X8")
  edge:SetVertexColor(0.2, 1, 0.8, 0.9)
  if side == "TOP" or side == "BOTTOM" then
    edge:SetPoint(side .. "LEFT", unread, side .. "LEFT", -2, side == "TOP" and 2 or -2)
    edge:SetPoint(side .. "RIGHT", unread, side .. "RIGHT", 2, side == "TOP" and 2 or -2)
    edge:SetHeight(2)
  else
    edge:SetPoint("TOP" .. side, unread, "TOP" .. side, side == "LEFT" and -2 or 2, 2)
    edge:SetPoint("BOTTOM" .. side, unread, "BOTTOM" .. side, side == "LEFT" and -2 or 2, -2)
    edge:SetWidth(2)
  end
end
unread:Hide()

pfQuestConfig.save = CreateFrame("Button", "pfQuestConfigReload", pfQuestConfig)
pfQuestConfig.save:SetWidth(160)
pfQuestConfig.save:SetHeight(28)
pfQuestConfig.save:SetPoint("BOTTOMRIGHT", -10, 10)
pfQuestConfig.save:SetScript("OnClick", function()
  CloseConfigWindow()
end)
pfQuestConfig.save.text = pfQuestConfig.save:CreateFontString("Caption", "LOW", "GameFontWhite")
pfQuestConfig.save.text:SetAllPoints(pfQuestConfig.save)
pfQuestConfig.save.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
pfQuestConfig.save.text:SetText(L["Save & Close"])
pfUI.api.SkinButton(pfQuestConfig.save)

-- Most settings already update their saved value as soon as the control is
-- clicked. Keep rendering work coalesced instead of rebuilding every quest
-- node for each checkbox in a row.
local refreshFrame = CreateFrame("Frame")
refreshFrame:Hide()

function pfQuestConfig:RequestRefresh(kind)
  if kind == "full" then
    self.pendingRefresh = "full"
  elseif kind == "appearance" and self.pendingRefresh ~= "full" then
    self.pendingRefresh = "appearance"
  elseif not self.pendingRefresh then
    self.pendingRefresh = "map"
  end
  self.refreshAt = GetTime() + 0.15
  refreshFrame:Show()
end

refreshFrame:SetScript("OnUpdate", function()
  if not pfQuestConfig.refreshAt or pfQuestConfig.refreshAt > GetTime() then
    return
  end

  local kind = pfQuestConfig.pendingRefresh
  pfQuestConfig.pendingRefresh = nil
  pfQuestConfig.refreshAt = nil
  this:Hide()

  if kind == "full" then
    pfQuest:ResetAll()
  elseif kind and pfMap then
    if kind == "appearance" and pfMap.ApplyMapAppearance then pfMap:ApplyMapAppearance() end
    pfMap:UpdateNodes()
    if pfMap.UpdateMinimap then pfMap:UpdateMinimap() end
  end
end)

local fullRefreshSettings = {
  allquestgivers = true,
  currentquestgivers = true,
  showlowlevel = true,
  showhighlevel = true,
  showfestival = true,
  showrepeatable = true,
}

local reloadSettings = {
  worldmapmenu = true,
  minimapbutton = true,
  questlogbuttons = true,
}

function pfQuestConfig:IsReloadSetting(config)
  return reloadSettings[config]
end

function pfQuestConfig:UpdateReloadRequired()
  pfQuestConfig.reloadRequired = nil
  if not pfQuestConfig.loadedReloadSettings then return end
  for config in pairs(reloadSettings) do
    if pfQuest_config[config] ~= pfQuestConfig.loadedReloadSettings[config] then
      pfQuestConfig.reloadRequired = true
      return
    end
  end
end

-- Wirken sofort, ohne auf "Save & Close" zu warten.
local appearanceSettings = {
  pinsize = true,
  spawnsize = true,
  minipinsize = true,
  minispawnsize = true,
  clusterring = true,
}
local trackerSettings = {
  trackerfontsize = true,
  trackeralpha = true,
  trackerlevel = true,
  trackerexpand = true,
}
local function ApplyNewSetting(config)
  if appearanceSettings[config] then
    pfQuestConfig:RequestRefresh("appearance")
  elseif trackerSettings[config] then
    if pfQuest.tracker then pfQuest.tracker.ApplyAppearance({ [config] = true }) end
  elseif config == "trackerquestsort" or config == "trackerwidth" or config == "trackerdistance" then
    if pfQuest.tracker then pfQuest.tracker.ApplySort() end
  elseif config == "arrowscale" then
    if ResizeArrow then ResizeArrow() end
  elseif config == "arrowpoint" or config == "arrowzones" or config == "arrowswitch" then
    if pfQuest.route then pfQuest.route.recalculate = true end
  elseif config == "arrowdim" then
    pfQuestConfig:RequestRefresh("map")
  elseif config == "maplist" or config == "listdone" then
    if pfQuest.RefreshQuestList then pfQuest:RefreshQuestList() end
  elseif config ~= "trackerlock" and config ~= "livetrack" and config ~= "livetarget" and config ~= "rewardtips" and config ~= "loottips"
    and config ~= "lootlines" and config ~= "lootquality" then
    return nil
  end
  return true
end

local mapRefreshSettings = {
  showspawn = true,
  showspawnmini = true,
  showcluster = true,
  showclustermini = true,
  minimapnodes = true,
  trackingicons = true,
  clustermono = true,
  cutoutminimap = true,
  cutoutworldmap = true,
  spawncolors = true,
  mouseover = true,
  hideunexplored = true,
  continentClickThrough = true,
}

function pfQuestConfig:LoadConfig()
  if not pfQuest_config then
    pfQuest_config = {}
  end
  for id, data in pairs(pfQuest_defconfig) do
    if data.config and not pfQuest_config[data.config] then
      pfQuest_config[data.config] = data.default
    end
  end
  -- pfQuest merkte sich die Sperre als Wahrheitswert
  if pfQuest_config["lock"] ~= nil then
    pfQuest_config["trackerlock"] = pfQuest_config["lock"] and "1" or "0"
    pfQuest_config["lock"] = nil
  end
  -- einmalig ab 1.3.0: Quests der Gruppe aus, Fenster fest
  if not pfQuest_config["migrated130"] then
    pfQuest_config["migrated130"] = "1"
    pfQuest_config["showPartyProgress"] = "0"
    pfQuest_config["showPartyQuestPins"] = "0"
    pfQuest_config["showPartyQuestPinsRoutable"] = "0"
    pfQuest_config["trackerlock"] = "1"
  end
  local mode = pfQuest_config["minimaprefresh"] or "smooth"
  if mode ~= "smooth" and mode ~= "balanced" and mode ~= "performance" then mode = "smooth" end
  pfQuest_config["minimaprefresh"] = mode
end

function pfQuestConfig:MigrateHistory()
  if not pfQuest_history then
    return
  end

  local match = false

  for entry, data in pairs(pfQuest_history) do
    if type(entry) == "string" then
      for id in pairs(pfDatabase:GetIDByName(entry, "quests")) do
        pfQuest_history[id] = { 0, 0 }
        pfQuest_history[entry] = nil
        match = true
      end
    elseif data == true then
      pfQuest_history[entry] = { 0, 0 }
    elseif type(data) == "table" and not data[1] then
      pfQuest_history[entry] = { 0, 0 }
    end
  end

  if match == true then
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Wegweiser|r: " .. L["Quest history migration completed."])
  end
end

local CONFIG_ENTRY_HEIGHT = 22
local CONFIG_COLUMNS = 2
local CONFIG_HEADER_INDENT = 10
local CONFIG_ITEM_INDENT = 20
local configframes = {}
local configentries = {}
local configtabs = {}
local CONFIG_PAGES = {
  { key = "general", label = L["General"] or "General" },
  { key = "tracker", label = L["Tracker"] },
  { key = "arrow", label = L["Arrow & Route"] },
  { key = "map", label = L["Map & Minimap"] or "Map" },
  { key = "questing", label = L["Questing"] or "Questing" },
  { key = "features", label = L["Features"] },
}

local function SetCheckboxVisual(input, checked)
  input:SetChecked(checked)
  local templateCheck = input.GetCheckedTexture and input:GetCheckedTexture()
  if templateCheck then templateCheck:Hide() end
  if input.checkmark then
    if checked then input.checkmark:Show() else input.checkmark:Hide() end
  end
end

local function ClearConfigEntries()
  for _, frame in ipairs(configentries) do
    frame:Hide()
    frame:SetParent(nil)
  end
  configframes = {}
  configentries = {}
  for _, frame in ipairs(configtabs) do
    frame:Hide()
    frame:SetParent(nil)
  end
  configtabs = {}
end

local function SetActiveConfigPage(page)
  pfQuestConfig.activePage = page
  for _, frame in ipairs(configentries) do
    if frame.configPage == page then frame:Show() else frame:Hide() end
  end
  for _, tab in ipairs(configtabs) do
    local active = tab.configPage == page
    tab.text:SetTextColor(active and 0.3 or 1, active and 1 or 0.82, active and 0.8 or 0.3)
    if active then tab:Disable() else tab:Enable() end
  end
end

local function CreateConfigTabs(availablePages)
  local visiblePages = {}
  for _, page in ipairs(CONFIG_PAGES) do
    if availablePages[page.key] then table.insert(visiblePages, page) end
  end
  local tabWidth = 112
  local totalWidth = table.getn(visiblePages) * tabWidth
  for index, page in ipairs(visiblePages) do
    local tab = CreateFrame("Button", nil, pfQuestConfig)
    tab:SetWidth(tabWidth - 4)
    tab:SetHeight(22)
    tab:SetPoint("TOP", pfQuestConfig, "TOP", -totalWidth / 2 + tabWidth * (index - 0.5), -27)
    tab.configPage = page.key
    tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontWhite")
    tab.text:SetAllPoints(tab)
    tab.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
    tab.text:SetText(page.label)
    tab:SetScript("OnClick", function() SetActiveConfigPage(this.configPage) end)
    pfUI.api.SkinButton(tab)
    table.insert(configtabs, tab)
  end
end

local function AddConfigTooltip(frame, data)
  if not data.tooltip then return end
  local function ShowTooltip()
    GameTooltip_SetDefaultAnchor(GameTooltip, this)
    GameTooltip:SetText(data.text)
    GameTooltip:AddLine(data.tooltip, 1, 1, 1, true)
    GameTooltip:SetWidth(260)
    GameTooltip:Show()
  end
  frame:EnableMouse(true)
  frame:SetScript("OnEnter", ShowTooltip)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
  if frame.input then
    frame.input:SetScript("OnEnter", ShowTooltip)
    frame.input:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
end

local function HandleConfigToggle(input)
  local previous = pfQuest_config[input.config]
  local checked = pfQuest_config[input.config] ~= "1"
  pfQuest_config[input.config] = checked and "1" or "0"
  input.lastVisualValue = pfQuest_config[input.config]
  SetCheckboxVisual(input, checked)

  if reloadSettings[input.config] then
    -- A late config-panel rebuild must never erase the value that was active
    -- when the session began. Seed it from the pre-click value if an older
    -- client did not populate the normal ADDON_LOADED snapshot.
    pfQuestConfig.loadedReloadSettings = pfQuestConfig.loadedReloadSettings or {}
    if pfQuestConfig.loadedReloadSettings[input.config] == nil then
      pfQuestConfig.loadedReloadSettings[input.config] = previous
    end
    pfQuestConfig:UpdateReloadRequired()
    if input.config == "minimapbutton" and pfBrowserIcon then
      if checked then pfBrowserIcon:Show() else pfBrowserIcon:Hide() end
    end
  elseif input.config == "showtracker" and pfQuest.tracker then
    if checked then pfQuest.tracker:Show() else pfQuest.tracker:Hide() end
  elseif ApplyNewSetting(input.config) then
    return
  elseif fullRefreshSettings[input.config] then
    pfQuestConfig:RequestRefresh("full")
  elseif input.config == "hideChickenQuests" or input.config == "hideFelwoodFlowers"
      or input.config == "hidePvPQuests" or input.config == "hideDonationQuests" then
    pfQuestConfig.questFiltersPending = true
  elseif input.config == "showPartyProgress" or input.config == "showPartyQuestPins" or input.config == "showPartyQuestPinsRoutable" then
    pfQuestConfig.partySettingsPending = pfQuestConfig.partySettingsPending or {}
    pfQuestConfig.partySettingsPending[input.config] = true
  elseif input.config and string.find(input.config, "^lootPanel") then
    pfQuestConfig.lootSettingsPending = true
  elseif input.config == "continentPins" then
    pfQuestConfig.continentSettingsPending = pfQuestConfig.continentSettingsPending or {}
    pfQuestConfig.continentSettingsPending.visibility = true
  elseif mapRefreshSettings[input.config] then
    if input.config == "trackingicons" then pfQuestConfig.trackingIconsPending = true end
    if input.config == "minimapnodes" or input.config == "cutoutminimap"
        or input.config == "cutoutworldmap" or input.config == "spawncolors"
        or input.config == "clustermono" then
      pfQuestConfig.mapAppearancePending = true
    else
      pfQuestConfig:RequestRefresh("map")
    end
  elseif input.config == "routes" or input.config == "routecluster" or input.config == "routeender"
    or input.config == "routestarter" or input.config == "routeminimap" or input.config == "arrow" then
    if input.config == "arrow" and not checked and pfQuest.route and pfQuest.route.arrow then
      pfQuest.route.arrow:Hide()
    end
    if pfQuest.route then pfQuest.route:Reset() end
    if checked and pfMap and pfMap.UpdateNodes then pfMap:UpdateNodes() end
  end
end

local function HandleConfigTextChanged(input)
  local saved = input.globalconfig and pfQuest_global or pfQuest_config
  saved[input.globalconfig or input.config] = input:GetText()

  if ApplyNewSetting(input.config) then
    return
  elseif input.config == "mindropchance" then
    pfQuestConfig.itemSourceSettingsPending = true
  elseif input.config == "continentNodeSize" or input.config == "continentUtilityNodeSize" then
    pfQuestConfig.continentSettingsPending = pfQuestConfig.continentSettingsPending or {}
    pfQuestConfig.continentSettingsPending.size = true
  elseif input.config == "worldmaptransp" or input.config == "minimaptransp" or input.config == "nodefade" then
    if input.config ~= "nodefade" and pfMap and pfMap.highlightdb then
      local value = tonumber(input:GetText()) or 1
      for frame in pairs(pfMap.highlightdb) do
        local matches = (input.config == "worldmaptransp" and frame.worldmap)
          or (input.config == "minimaptransp" and frame.minimap)
        if matches then
          frame.defalpha = value
          if not frame.texture and not frame.cluster then frame:SetAlpha(value) end
        end
      end
    end
    pfQuestConfig:RequestRefresh("map")
  end
end

local function StepButton(parent, caption, width)
  local button = CreateFrame("Button", nil, parent)
  button:SetWidth(width)
  button:SetHeight(16)
  button.text = button:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  button.text:SetAllPoints(button)
  button.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
  button.text:SetText(caption)
  pfUI.api.SkinButton(button)
  return button
end

-- Zahl mit Minus und Plus statt eines freien Textfelds: kein Tippen, keine
-- unbrauchbaren Werte.
local function CreateNumberControl(frame, data)
  local control = { config = data.config }
  local text = frame:CreateFontString(nil, "OVERLAY", "GameFontWhite")
  text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
  text:SetTextColor(0.2, 1, 0.8)
  text:SetWidth(34)

  local plus = StepButton(frame, "+", 18)
  local minus = StepButton(frame, "-", 18)
  plus:SetPoint("RIGHT", -CONFIG_ITEM_INDENT, 0)
  text:SetPoint("RIGHT", plus, "LEFT", -2, 0)
  minus:SetPoint("RIGHT", text, "LEFT", -2, 0)

  function control:GetText() return pfQuest_config[data.config] end
  frame.refresh = function()
    text:SetText(tonumber(pfQuest_config[data.config]) or data.default)
  end

  local function Step(direction)
    local value = (tonumber(pfQuest_config[data.config]) or tonumber(data.default)) + direction * data.step
    value = math.max(data.min, math.min(data.max, value))
    -- 0.1-Schritte summieren sich sonst zu 0.30000000000000004
    pfQuest_config[data.config] = tostring(math.floor(value * 100 + 0.5) / 100)
    frame.refresh()
    HandleConfigTextChanged(control)
  end
  minus:SetScript("OnClick", function() Step(-1) end)
  plus:SetScript("OnClick", function() Step(1) end)
  frame.minus, frame.plus = minus, plus
  frame.refresh()
end

local function CreateChoiceControl(frame, data)
  local button = StepButton(frame, "", 100)
  button:SetPoint("RIGHT", -CONFIG_ITEM_INDENT, 0)

  local function Current()
    for index, choice in ipairs(data.choices) do
      if choice[1] == pfQuest_config[data.config] then return index end
    end
    return 1
  end
  frame.refresh = function() button.text:SetText(data.choices[Current()][2]) end

  button:SetScript("OnClick", function()
    local index = math.mod(Current(), getn(data.choices)) + 1
    pfQuest_config[data.config] = data.choices[index][1]
    frame.refresh()
    HandleConfigTextChanged({ config = data.config, GetText = function() return pfQuest_config[data.config] end })
  end)
  frame.choice = button
  frame.refresh()
end

local function ControlWidth(data)
  if data.type == "number" then return 78 end
  if data.type == "choice" then return 100 end
  return data.inputwidth or 32
end

function pfQuestConfig:CreateConfigEntries(config)
  ClearConfigEntries()
  local maxtext, ordered = 130, {}

  for _, data in ipairs(config) do
    if data.type then
      -- basic frame
      local frame = CreateFrame("Frame", nil, pfQuestConfig)
      configframes[data] = frame
      table.insert(configentries, frame)

      -- caption
      frame.caption = frame:CreateFontString("Status", "LOW", "GameFontWhite")
      frame.caption:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
      frame.caption:SetPoint("LEFT", CONFIG_ITEM_INDENT, 0)
      frame.caption:SetJustifyH("LEFT")
      frame.caption:SetText(data.text)
      maxtext = max(maxtext, frame.caption:GetStringWidth() + ControlWidth(data) - 32)

      -- header
      if data.type == "header" then
        frame.caption:SetPoint("LEFT", CONFIG_HEADER_INDENT, 0)
        frame.caption:SetTextColor(0.3, 1, 0.8)
        frame.caption:SetFont(pfUI.font_default, pfUI_config.global.font_size + 2, "OUTLINE")

      -- checkbox
      elseif data.type == "checkbox" then
        frame.input = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        frame.input:SetNormalTexture("")
        frame.input:SetPushedTexture("")
        frame.input:SetHighlightTexture("")
        pfUI.api.CreateBackdrop(frame.input, nil, true)
        frame.input.checkmark = frame.input:CreateTexture(nil, "OVERLAY")
        frame.input.checkmark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        frame.input.checkmark:SetAllPoints(frame.input)
        local templateCheck = frame.input.GetCheckedTexture and frame.input:GetCheckedTexture()
        if templateCheck then templateCheck:Hide() end

        frame.input:SetWidth(16)
        frame.input:SetHeight(16)
        frame.input:SetPoint("RIGHT", -CONFIG_ITEM_INDENT, 0)

        frame.input.config = data.config
        frame.input.lastVisualValue = pfQuest_config[data.config]
        SetCheckboxVisual(frame.input, pfQuest_config[data.config] == "1")

        frame.input:SetScript("OnClick", function() HandleConfigToggle(this) end)
        frame.input:SetScript("OnUpdate", function()
          local value = pfQuest_config[this.config]
          if this.lastVisualValue ~= value then
            this.lastVisualValue = value
            SetCheckboxVisual(this, value == "1")
          end
        end)
      elseif data.type == "text" then
        -- input field
        frame.input = CreateFrame("EditBox", nil, frame)
        frame.input:SetTextColor(0.2, 1, 0.8, 1)
        frame.input:SetJustifyH("RIGHT")
        frame.input:SetTextInsets(5, 5, 5, 5)
        frame.input:SetWidth(data.inputwidth or 32)
        frame.input:SetHeight(16)
        frame.input:SetPoint("RIGHT", -CONFIG_ITEM_INDENT, 0)
        frame.input:SetFontObject(GameFontNormal)
        frame.input:SetAutoFocus(false)
        frame.input:SetScript("OnEscapePressed", function(self)
          this:ClearFocus()
        end)

        frame.input.config = data.config
        frame.input.globalconfig = data.globalconfig
        local saved = data.globalconfig and pfQuest_global or pfQuest_config
        frame.input:SetText(saved[data.globalconfig or data.config] or data.default)

        frame.input:SetScript("OnTextChanged", function() HandleConfigTextChanged(this) end)

        pfUI.api.CreateBackdrop(frame.input, nil, true)
      elseif data.type == "number" then
        CreateNumberControl(frame, data)
      elseif data.type == "choice" then
        CreateChoiceControl(frame, data)
      elseif data.type == "button" and data.func then
        frame.input = CreateFrame("Button", nil, frame)
        frame.input:SetWidth(32)
        frame.input:SetHeight(16)
        frame.input:SetPoint("RIGHT", -CONFIG_ITEM_INDENT, 0)
        frame.input:SetScript("OnClick", data.func)
        frame.input.text = frame.input:CreateFontString("Caption", "LOW", "GameFontWhite")
        frame.input.text:SetAllPoints(frame.input)
        frame.input.text:SetFont(pfUI.font_default, pfUI_config.global.font_size, "OUTLINE")
        frame.input.text:SetText(L["OK"])
        pfUI.api.SkinButton(frame.input)
      end

      -- increase size and zoom back due to blizzard backdrop reasons...
      if frame.input and pfUI.api.emulated then
        frame.input:SetWidth(frame.input:GetWidth() / 0.6)
        frame.input:SetHeight(frame.input:GetHeight() / 0.6)
        frame.input:SetScale(0.8)
        if frame.input.SetTextInsets then
          frame.input:SetTextInsets(8, 8, 8, 8)
        end
      end

      AddConfigTooltip(frame, data)
      maxtext = max(maxtext, frame.caption:GetStringWidth() + ControlWidth(data) - 32)
      table.insert(ordered, { frame = frame, data = data })
    end
  end

  -- Keep each header and its options together while balancing the four columns.
  local sections, current, currentPage = {}, nil, "general"
  for _, entry in ipairs(ordered) do
    if entry.data.type == "header" or not current then
      if entry.data.page then currentPage = entry.data.page end
      -- Extension headers without an explicit page belong to Features.
      if entry.data.type == "header" and not entry.data.page then currentPage = "features" end
      current = { entries = {}, rows = 0, index = table.getn(sections) + 1, page = currentPage }
      table.insert(sections, current)
    end
    entry.frame.configPage = current.page
    table.insert(current.entries, entry)
    current.rows = current.rows + 1
  end

  local availablePages, pageLayouts = {}, {}
  for _, section in ipairs(sections) do
    availablePages[section.page] = true
    pageLayouts[section.page] = pageLayouts[section.page] or {}
    table.insert(pageLayouts[section.page], section)
  end

  -- alle Reiter muessen nebeneinander passen
  local width = max(maxtext + 100, (getn(CONFIG_PAGES) * 112 - 20) / 2)
  local maximumRows = 0
  for page, pageSections in pairs(pageLayouts) do
    local largestFirst = {}
    for _, section in ipairs(pageSections) do table.insert(largestFirst, section) end
    table.sort(largestFirst, function(a, b) return a.rows > b.rows end)

    local columnRows, columnSections = {}, {}
    for column = 1, CONFIG_COLUMNS do
      columnRows[column], columnSections[column] = 0, {}
    end
    for _, section in ipairs(largestFirst) do
      local best = 1
      for column = 2, CONFIG_COLUMNS do
        local gap = columnRows[column] > 0 and 1 or 0
        local bestGap = columnRows[best] > 0 and 1 or 0
        if columnRows[column] + gap < columnRows[best] + bestGap then best = column end
      end
      local gap = columnRows[best] > 0 and 1 or 0
      columnRows[best] = columnRows[best] + gap + section.rows
      table.insert(columnSections[best], section)
    end
    for column = 1, CONFIG_COLUMNS do
      table.sort(columnSections[column], function(a, b) return a.index < b.index end)
      local row = 0
      for _, section in ipairs(columnSections[column]) do
        if row > 0 then row = row + 1 end
        for _, entry in ipairs(section.entries) do
          row = row + 1
          local spacer = (column - 1) * 20
          local x, y = (column - 1) * width, -(row - 1) * CONFIG_ENTRY_HEIGHT
          entry.frame:SetWidth(width)
          entry.frame:SetHeight(CONFIG_ENTRY_HEIGHT)
          entry.frame:ClearAllPoints()
          entry.frame:SetPoint("TOPLEFT", pfQuestConfig, "TOPLEFT", x + spacer + 10, y - 60)
        end
      end
      maximumRows = max(maximumRows, row)
    end
  end

  local spacer = (CONFIG_COLUMNS - 1) * 20
  pfQuestConfig:SetWidth(CONFIG_COLUMNS * width + spacer + 20)
  pfQuestConfig:SetHeight(maximumRows * CONFIG_ENTRY_HEIGHT + 125)
  CreateConfigTabs(availablePages)
  local activePage = pfQuestConfig.activePage
  if not activePage or not availablePages[activePage] then activePage = "general" end
  SetActiveConfigPage(activePage)
  return true
end

function pfQuestConfig:UpdateConfigEntries()
  for _, data in ipairs(pfQuest_defconfig) do
    if data.type and configframes[data] then
      if configframes[data].refresh then
        configframes[data].refresh()
      elseif data.type == "checkbox" then
        local value = pfQuest_config[data.config]
        local checked = value == "1"
        configframes[data].input.lastVisualValue = value
        SetCheckboxVisual(configframes[data].input, checked)
      elseif data.type == "text" then
        local saved = data.globalconfig and pfQuest_global or pfQuest_config
        configframes[data].input:SetText(saved[data.globalconfig or data.config] or data.default)
      end
    end
  end
end

-- Fenster gleich auf der passenden Seite oeffnen (Tracker, Pfeil).
function pfQuestConfig:ShowPage(page)
  self:Show()
  SetActiveConfigPage(page)
end

function pfQuestConfig:RebuildConfigUI()
  return self:CreateConfigEntries(pfQuest_defconfig)
end

-- Register ADDON_LOADED event handler after all methods are defined
-- This ensures LoadConfig, MigrateHistory, CreateConfigEntries exist when called
pfQuestConfig:RegisterEvent("ADDON_LOADED")
pfQuestConfig:SetScript("OnEvent", function()
  if arg1 == "Wegweiser" then
    pfQuestConfig:LoadConfig()
    if pfMap and pfMap.BindSavedMaps then pfMap:BindSavedMaps() end
    pfQuestConfig.loadedReloadSettings = {}
    for config in pairs(reloadSettings) do
      pfQuestConfig.loadedReloadSettings[config] = pfQuest_config[config]
    end
    pfQuestConfig.reloadRequired = nil
    pfQuestConfig:MigrateHistory()
    pfQuestConfig:CreateConfigEntries(pfQuest_defconfig)

    pfQuest_questcache = pfQuest_questcache or {}
    pfQuest_history = pfQuest_history or {}
    pfQuest_colors = pfQuest_colors or {}
    pfQuest_config = pfQuest_config or {}
    pfQuest_track = pfQuest_track or {}
    pfBrowser_fav = pfBrowser_fav or { ["units"] = {}, ["objects"] = {}, ["items"] = {}, ["quests"] = {} }

    -- clear quest history on new characters
    if UnitXP("player") == 0 and UnitLevel("player") == 1 then
      pfQuest_history = {}
    end

    if pfBrowserIcon and pfQuest_config["minimapbutton"] == "0" then
      pfBrowserIcon:Hide()
    end
  end
end)

do -- welcome/init popup dialog
  local config_stage = {
    arrow = 1,
    mode = 2,
  }

  local desaturate = function(texture, state)
    local supported = texture:SetDesaturated(state)
    if not supported then
      if state then
        texture:SetVertexColor(0.5, 0.5, 0.5)
      else
        texture:SetVertexColor(1.0, 1.0, 1.0)
      end
    end
  end

  -- create welcome/init window
  pfQuestInit = CreateFrame("Frame", "pfQuestInit", UIParent)
  pfQuestInit:Hide()
  pfQuestInit:SetWidth(400)
  pfQuestInit:SetHeight(270)
  pfQuestInit:SetMovable(true)
  pfQuestInit:EnableMouse(true)
  pfQuestInit:SetPoint("CENTER", 0, 0)
  pfQuestInit:RegisterEvent("PLAYER_ENTERING_WORLD")
  pfQuestInit:SetScript("OnMouseDown", function()
    this:StartMoving()
  end)

  pfQuestInit:SetScript("OnMouseUp", function()
    this:StopMovingOrSizing()
  end)

  pfQuestInit:SetScript("OnEvent", function()
    if pfQuest_config.welcome ~= "1" then
      -- parse current config
      if pfQuest_config["showspawn"] == "0" and pfQuest_config["showcluster"] == "1" then
        config_stage.mode = 1
      elseif pfQuest_config["showspawn"] == "1" and pfQuest_config["showcluster"] == "0" then
        config_stage.mode = 3
      end

      if pfQuest_config["arrow"] == "0" then
        config_stage.arrow = nil
      end

      pfQuestInit:Show()
    end
    this:UnregisterAllEvents()
  end)

  pfQuestInit:SetScript("OnShow", function()
    -- reload ui elements
    desaturate(pfQuestInit[1].bg, true)
    desaturate(pfQuestInit[2].bg, true)
    desaturate(pfQuestInit[3].bg, true)
    desaturate(pfQuestInit[config_stage.mode].bg, false)
    pfQuestInit.checkbox:SetChecked(config_stage.arrow)
  end)

  pfUI.api.CreateBackdrop(pfQuestInit, nil, true, 0.85)

  -- welcome title
  pfQuestInit.title = pfQuestInit:CreateFontString("Status", "LOW", "GameFontWhite")
  pfQuestInit.title:SetPoint("TOP", pfQuestInit, "TOP", 0, -17)
  pfQuestInit.title:SetJustifyH("LEFT")
  pfQuestInit.title:SetText(L["Please select your preferred |cffffcc00Wegweiser|r mode:"])

  -- questing mode
  local buttons = {
    {
      caption = L["Simple Markers"],
      texture = "\\img\\init\\simple",
      position = { "TOPLEFT", 10, -40 },
      tooltip = L["Only show cluster icons with summarized objective locations based on spawn points"],
    },
    {
      caption = L["Combined"],
      texture = "\\img\\init\\combined",
      position = { "TOP", 0, -40 },
      tooltip = L["Show cluster icons with summarized locations and also display all spawn points of each quest objective"],
    },
    {
      caption = L["Spawn Points"],
      texture = "\\img\\init\\spawns",
      position = { "TOPRIGHT", -10, -40 },
      tooltip = L["Display all spawn points of each quest objective and hide summarized cluster icons."],
    },
  }

  for i, button in pairs(buttons) do
    pfQuestInit[i] = CreateFrame("Button", "pfQuestInitLeft", pfQuestInit)
    pfQuestInit[i]:SetWidth(120)
    pfQuestInit[i]:SetHeight(160)
    pfQuestInit[i]:SetPoint(unpack(button.position))
    pfQuestInit[i]:SetID(i)

    pfQuestInit[i].bg = pfQuestInit[i]:CreateTexture(nil, "NORMAL")
    pfQuestInit[i].bg:SetWidth(200)
    pfQuestInit[i].bg:SetHeight(200)
    pfQuestInit[i].bg:SetPoint("CENTER", 0, 0)
    pfQuestInit[i].bg:SetTexture(pfQuestConfig.path .. button.texture)

    pfQuestInit[i].caption = pfQuestInit:CreateFontString("Status", "LOW", "GameFontWhite")
    pfQuestInit[i].caption:SetPoint("TOP", pfQuestInit[i], "BOTTOM", 0, -5)
    pfQuestInit[i].caption:SetJustifyH("LEFT")
    pfQuestInit[i].caption:SetText(button.caption)

    pfUI.api.SkinButton(pfQuestInit[i])

    pfQuestInit[i]:SetScript("OnClick", function()
      desaturate(pfQuestInit[1].bg, true)
      desaturate(pfQuestInit[2].bg, true)
      desaturate(pfQuestInit[3].bg, true)
      desaturate(pfQuestInit[this:GetID()].bg, false)
      config_stage.mode = this:GetID()
    end)

    local OnEnter = pfQuestInit[i]:GetScript("OnEnter")
    pfQuestInit[i]:SetScript("OnEnter", function()
      if OnEnter then
        OnEnter()
      end
      GameTooltip_SetDefaultAnchor(GameTooltip, this)

      GameTooltip:SetText(this.caption:GetText())
      GameTooltip:AddLine(buttons[this:GetID()].tooltip, 1, 1, 1, true)
      GameTooltip:SetWidth(100)
      GameTooltip:Show()
    end)

    local OnLeave = pfQuestInit[i]:GetScript("OnLeave")
    pfQuestInit[i]:SetScript("OnLeave", function()
      if OnLeave then
        OnLeave()
      end
      GameTooltip:Hide()
    end)
  end

  -- show arrows
  pfQuestInit.checkbox = CreateFrame("CheckButton", nil, pfQuestInit, "UICheckButtonTemplate")
  pfQuestInit.checkbox:SetPoint("BOTTOMLEFT", 10, 10)
  pfQuestInit.checkbox:SetNormalTexture("")
  pfQuestInit.checkbox:SetPushedTexture("")
  pfQuestInit.checkbox:SetHighlightTexture("")
  pfQuestInit.checkbox:SetWidth(22)
  pfQuestInit.checkbox:SetHeight(22)
  pfUI.api.CreateBackdrop(pfQuestInit.checkbox, nil, true)

  pfQuestInit.checkbox.caption = pfQuestInit:CreateFontString("Status", "LOW", "GameFontWhite")
  pfQuestInit.checkbox.caption:SetPoint("LEFT", pfQuestInit.checkbox, "RIGHT", 5, 0)
  pfQuestInit.checkbox.caption:SetJustifyH("LEFT")
  pfQuestInit.checkbox.caption:SetText(L["Show Navigation Arrow"])
  pfQuestInit.checkbox:SetScript("OnClick", function()
    config_stage.arrow = this:GetChecked()
  end)

  pfQuestInit.checkbox:SetScript("OnEnter", function()
    GameTooltip_SetDefaultAnchor(GameTooltip, this)
    GameTooltip:SetText(L["Navigation Arrow"])
    GameTooltip:AddLine(L["Show navigation arrow that points you to the nearest quest location."], 1, 1, 1, true)
    GameTooltip:SetWidth(100)
    GameTooltip:Show()
  end)

  pfQuestInit.checkbox:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  -- save button
  pfQuestInit.save = CreateFrame("Button", nil, pfQuestInit)
  pfQuestInit.save:SetWidth(100)
  pfQuestInit.save:SetHeight(24)
  pfQuestInit.save:SetPoint("BOTTOMRIGHT", -10, 10)
  pfQuestInit.save.text = pfQuestInit.save:CreateFontString("Caption", "LOW", "GameFontWhite")
  pfQuestInit.save.text:SetAllPoints(pfQuestInit.save)
  pfQuestInit.save.text:SetText(L["Save & Close"])

  pfUI.api.SkinButton(pfQuestInit.save)

  pfQuestInit.save:SetScript("OnClick", function()
    -- write current config
    if config_stage.mode == 1 then
      pfQuest_config["showspawn"] = "0"
      pfQuest_config["showspawnmini"] = "0"
      pfQuest_config["showcluster"] = "1"
      pfQuest_config["showclustermini"] = "1"
    elseif config_stage.mode == 2 then
      pfQuest_config["showspawn"] = "1"
      pfQuest_config["showspawnmini"] = "1"
      pfQuest_config["showcluster"] = "1"
      pfQuest_config["showclustermini"] = "0"
    elseif config_stage.mode == 3 then
      pfQuest_config["showspawn"] = "1"
      pfQuest_config["showspawnmini"] = "1"
      pfQuest_config["showcluster"] = "0"
      pfQuest_config["showclustermini"] = "0"
    end

    if config_stage.arrow then
      pfQuest_config["arrow"] = "1"
    else
      pfQuest_config["arrow"] = "0"
    end

    -- save welcome flag and reload
    pfQuest_config["welcome"] = "1"
    pfQuest:ResetAll()
    pfQuestInit:Hide()
  end)
end
