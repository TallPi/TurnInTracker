-- Turn-In Tracker
-- A dedicated window that lists ONLY quests that are ready to hand in.
--   Left-click a quest   : open the world map where it is turned in
--                          (flashes the turn-in NPC when Questie is installed)
--   Right-click a quest  : focus / unfocus it (super-track)
--   Sort button          : choose sort order
--   Right-click title    : options menu (sort, sound, lock, ...)
--   Drag the title bar   : move the window
-- Slash: /turnin  (show | hide | lock | unlock | empty | reset | sort <mode> | sound <name>)

local ADDON_NAME = ...

local WIDTH      = 290
local ROW_HEIGHT = 32
local ZONE_H     = 18
local CONT_H     = 22
local HEADER_H   = 24
local PAD        = 6

---------------------------------------------------------------------------
-- Sort modes and sounds
---------------------------------------------------------------------------
local SORTS = {
    { key = "level_asc",  label = "Level (low to high)",  short = "Lvl low"  },
    { key = "level_desc", label = "Level (high to low)",  short = "Lvl high" },
    { key = "zone",       label = "Zone (by continent)",  short = "Zone"     },
    { key = "xp_desc",    label = "XP (high to low)",     short = "XP high"  },
    { key = "xp_asc",     label = "XP (low to high)",     short = "XP low"   },
}

-- SOUNDKIT names with numeric fallbacks (classic sound kit IDs).
local SOUNDS = {
    { key = "quest",   label = "Quest complete", kit = "IG_QUEST_LIST_COMPLETE", id = 878  },
    { key = "ready",   label = "Ready check",    kit = "READY_CHECK",            id = 8960 },
    { key = "warning", label = "Raid warning",   kit = "RAID_WARNING",           id = 8959 },
    { key = "levelup", label = "Level up",       kit = "LEVELUP",                id = 888  },
    { key = "ping",    label = "Map ping",       kit = "MAP_PING",               id = 3175 },
    { key = "none",    label = "No sound" },
}

local DEFAULTS = {
    point = { "RIGHT", "RIGHT", -280, 140 },
    hidden = false,        -- closed by the user
    collapsed = false,     -- list folded into the title bar
    locked = false,
    hideWhenEmpty = true,  -- vanish while nothing is ready
    sort = "level_asc",
    sound = "quest",
    announce = true,       -- chat message when a quest becomes ready
}

local db
local quests = {}
local questRows, zoneRows, contRows = {}, {}, {}

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Turn-In Tracker:|r " .. msg)
end

local function FindByKey(list, key)
    for _, v in ipairs(list) do
        if v.key == key then return v end
    end
end

local function PlayReadySound(key)
    local s = FindByKey(SOUNDS, key or db.sound)
    if not s or not s.id then return end
    local kit = (SOUNDKIT and SOUNDKIT[s.kit]) or s.id
    pcall(PlaySound, kit, "Master")
end

---------------------------------------------------------------------------
-- Questie helpers (optional). Everything is guarded and pcall'd so the
-- addon still works without Questie or if Questie changes its internals.
---------------------------------------------------------------------------
local function QuestieReady()
    return QuestieLoader and C_AddOns and C_AddOns.IsAddOnLoaded("Questie")
end

local function QuestieModule(name)
    local ok, mod = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
    return ok and mod or nil
end

-- Turn-in NPC/object name, zone name and uiMapID, if Questie knows them.
local function GetFinisherInfo(questID)
    if not QuestieReady() then return end
    local ok, name, zoneName, mapID = pcall(function()
        local QuestieDB = QuestieModule("QuestieDB")
        local DistanceUtils = QuestieModule("DistanceUtils")
        local ZoneDB = QuestieModule("ZoneDB")
        if not (QuestieDB and QuestieDB.GetQuest and DistanceUtils and DistanceUtils.GetNearestFinisherOrStarter) then return end
        local quest = QuestieDB.GetQuest(questID)
        if not (quest and quest.Finisher) then return end
        local _, areaID, npcName = DistanceUtils.GetNearestFinisherOrStarter(quest.Finisher)
        local zone, uiMapID
        if areaID and ZoneDB and ZoneDB.GetUiMapIdByAreaId then
            uiMapID = ZoneDB:GetUiMapIdByAreaId(areaID)
            local info = uiMapID and C_Map.GetMapInfo(uiMapID)
            zone = info and info.name
        end
        return npcName, zone, uiMapID
    end)
    if ok then return name, zoneName, mapID end
end

---------------------------------------------------------------------------
-- Map helpers: which zone and continent a map belongs to
---------------------------------------------------------------------------
local MAPTYPE_CONTINENT = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or 2
local MAPTYPE_ZONE      = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3

-- Walks up the map tree from uiMapID to the first map of the given type
-- (dungeons and sub-zones resolve to their zone, zones to their continent).
-- Returns that map's info table ({ mapID, name, ... }) or nil.
local ancestorCache = {}
local function FindAncestor(uiMapID, mapType)
    if not uiMapID or uiMapID == 0 then return end
    local key = uiMapID .. ":" .. mapType
    local cached = ancestorCache[key]
    if cached ~= nil then return cached or nil end
    local found = false
    local id = uiMapID
    for _ = 1, 12 do -- the map tree is shallow; the limit only guards against loops
        local info = C_Map.GetMapInfo(id)
        if not info then break end
        if info.mapType == mapType then
            found = info
            break
        end
        if not info.parentMapID or info.parentMapID == 0 then break end
        id = info.parentMapID
    end
    ancestorCache[key] = found
    return found or nil
end

-- The game's own map for a quest (used when Questie doesn't know the finisher).
local function GetQuestMapID(questID)
    local mapID = GetQuestUiMapID and GetQuestUiMapID(questID)
    if (not mapID or mapID == 0) and C_QuestLog.GetNextWaypoint then
        mapID = C_QuestLog.GetNextWaypoint(questID)
    end
    if mapID and mapID ~= 0 then return mapID end
end

-- Quest XP reward (Questie's database, adjusted for your level). 0 if unknown.
local function GetQuestXP(questID)
    if not QuestieReady() then return 0 end
    local ok, xp = pcall(function()
        local QuestXP = QuestieModule("QuestXP")
        if QuestXP and QuestXP.GetQuestLogRewardXP and QuestXP.db then
            return QuestXP:GetQuestLogRewardXP(questID, false)
        end
    end)
    return (ok and tonumber(xp)) or 0
end

-- Opens the map on the finisher's zone and flashes its icon. Returns true on success.
local function QuestieShowFinisher(questID)
    if not QuestieReady() then return false end
    local ok, shown = pcall(function()
        local QuestieDB = QuestieModule("QuestieDB")
        local TrackerUtils = QuestieModule("TrackerUtils")
        local DistanceUtils = QuestieModule("DistanceUtils")
        if not (QuestieDB and TrackerUtils and TrackerUtils.ShowFinisherOnMap and DistanceUtils) then return false end
        local quest = QuestieDB.GetQuest(questID)
        if not (quest and quest.Finisher) then return false end
        local _, areaID = DistanceUtils.GetNearestFinisherOrStarter(quest.Finisher)
        if not areaID then return false end
        TrackerUtils:ShowFinisherOnMap(quest)
        return true
    end)
    return ok and shown
end

---------------------------------------------------------------------------
-- Map / focus actions
---------------------------------------------------------------------------
local function ShowOnMap(questID)
    if InCombatLockdown() then
        Print("Can't open the map in combat.")
        return
    end
    if QuestieShowFinisher(questID) then return end

    -- Fallback: let the game's own quest POIs show the turn-in point.
    C_QuestLog.SetSelectedQuest(questID)
    local mapID = GetQuestUiMapID and GetQuestUiMapID(questID)
    if (not mapID or mapID == 0) and C_QuestLog.GetNextWaypoint then
        mapID = C_QuestLog.GetNextWaypoint(questID)
    end
    if not mapID or mapID == 0 then
        mapID = C_Map.GetBestMapForUnit("player")
    end
    if C_Map.OpenWorldMap then
        C_Map.OpenWorldMap(mapID)
    else
        if not WorldMapFrame:IsShown() then ShowUIPanel(WorldMapFrame) end
        if mapID then WorldMapFrame:SetMapID(mapID) end
    end
end

local function ToggleFocus(questID)
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID) then return end
    local cur = C_SuperTrack.GetSuperTrackedQuestID()
    C_SuperTrack.SetSuperTrackedQuestID(cur == questID and 0 or questID)
end

local function IsFocused(questID)
    return C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID
        and C_SuperTrack.GetSuperTrackedQuestID() == questID
end

---------------------------------------------------------------------------
-- Collecting and sorting ready quests
---------------------------------------------------------------------------
local function ByLevel(a, b, desc)
    local la, lb = a.level or 0, b.level or 0
    if la ~= lb then
        if desc then return la > lb end
        return la < lb
    end
    return a.title < b.title
end

local COMPARE = {
    level_asc  = function(a, b) return ByLevel(a, b, false) end,
    level_desc = function(a, b) return ByLevel(a, b, true) end,
    -- Continent first (yours on top), then zone (yours on top), then level,
    -- so the list follows a route instead of bouncing between continents.
    zone = function(a, b)
        if a.contRank ~= b.contRank then return a.contRank < b.contRank end
        if a.continent ~= b.continent then return a.continent < b.continent end
        if a.zoneRank ~= b.zoneRank then return a.zoneRank < b.zoneRank end
        if a.zone ~= b.zone then return a.zone < b.zone end
        return ByLevel(a, b, false)
    end,
    xp_desc = function(a, b)
        if a.xp ~= b.xp then return a.xp > b.xp end
        return ByLevel(a, b, true)
    end,
    xp_asc = function(a, b)
        if a.xp ~= b.xp then return a.xp < b.xp end
        return ByLevel(a, b, false)
    end,
}

-- Fills `quests` with ready quests; returns a set of every quest ID in the log.
local function CollectReadyQuests()
    wipe(quests)
    local inLog = {}
    local numEntries = C_QuestLog.GetNumQuestLogEntries()
    local header

    -- Where the player is, so their own continent and zone sort first.
    local playerMap = C_Map.GetBestMapForUnit("player")
    local playerZone = FindAncestor(playerMap, MAPTYPE_ZONE)
    local playerCont = FindAncestor(playerMap, MAPTYPE_CONTINENT)

    for i = 1, numEntries do
        local info = C_QuestLog.GetInfo(i)
        if info then
            if info.isHeader then
                header = info.title
            elseif info.questID and info.questID > 0 then
                inLog[info.questID] = true
                if not info.isHidden
                    and C_QuestLog.IsComplete(info.questID)
                    and not (C_QuestLog.IsFailed and C_QuestLog.IsFailed(info.questID)) then
                    local npc, zone, uiMapID = GetFinisherInfo(info.questID)
                    uiMapID = uiMapID or GetQuestMapID(info.questID)
                    local zoneInfo = FindAncestor(uiMapID, MAPTYPE_ZONE)
                    local contInfo = FindAncestor(uiMapID, MAPTYPE_CONTINENT)
                    local sub
                    if npc then
                        sub = npc .. ((zone and zone ~= "") and (" - " .. zone) or "")
                    else
                        sub = (C_QuestLog.GetNextWaypointText and C_QuestLog.GetNextWaypointText(info.questID))
                            or (GetQuestLogCompletionText and GetQuestLogCompletionText(i))
                            or header or ""
                    end
                    quests[#quests + 1] = {
                        id = info.questID,
                        title = info.title or ("Quest " .. info.questID),
                        level = info.level,
                        sub = sub,
                        zone = (zoneInfo and zoneInfo.name) or (zone ~= "" and zone) or header or "Other",
                        zoneRank = (zoneInfo and playerZone and zoneInfo.mapID == playerZone.mapID) and 0 or 1,
                        continent = contInfo and contInfo.name or "Other",
                        -- 0 = your continent, 1 = other continents, 2 = unknown (listed last)
                        contRank = not contInfo and 2
                            or ((playerCont and contInfo.mapID == playerCont.mapID) and 0 or 1),
                        xp = GetQuestXP(info.questID),
                    }
                end
            end
        end
    end
    table.sort(quests, COMPARE[db.sort] or COMPARE.level_asc)
    return inLog
end

---------------------------------------------------------------------------
-- "Quest just became ready" detection
---------------------------------------------------------------------------
local prevReady, prevInLog = {}, {}

-- Only quests that were already in the log and not ready last time count as
-- "just completed". Newly accepted quests and the first scan after login are
-- ignored, so you don't get a sound storm when logging in.
local function DetectNewlyReady(inLog)
    local nowReady = {}
    local newly = {}
    for _, q in ipairs(quests) do
        nowReady[q.id] = true
        if prevInLog[q.id] and not prevReady[q.id] then
            newly[#newly + 1] = q
        end
    end
    prevReady, prevInLog = nowReady, inLog
    if #newly > 0 then
        PlayReadySound()
        if db.announce then
            for _, q in ipairs(newly) do
                Print("|cff4dff66Ready to turn in:|r " .. q.title)
            end
        end
    end
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local frame = CreateFrame("Frame", "TurnInTrackerFrame", UIParent, "BackdropTemplate")
frame:SetSize(WIDTH, HEADER_H + PAD)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:Hide()
frame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
})
frame:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
frame:SetBackdropBorderColor(0.3, 0.8, 0.4, 0.6)

local titleBar = CreateFrame("Button", nil, frame)
titleBar:SetPoint("TOPLEFT")
titleBar:SetPoint("TOPRIGHT")
titleBar:SetHeight(HEADER_H)
titleBar:RegisterForDrag("LeftButton")
titleBar:RegisterForClicks("RightButtonUp")

local titleBg = titleBar:CreateTexture(nil, "BACKGROUND")
titleBg:SetAllPoints()
titleBg:SetColorTexture(0.2, 0.6, 0.3, 0.35)

local titleText = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
titleText:SetPoint("LEFT", 8, 0)
titleText:SetText("Ready to Turn In")

local closeBtn = CreateFrame("Button", nil, titleBar, "UIPanelCloseButton")
closeBtn:SetSize(22, 22)
closeBtn:SetPoint("RIGHT", 0, 0)

local collapseBtn = CreateFrame("Button", nil, titleBar)
collapseBtn:SetSize(16, 16)
collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
local collapseText = collapseBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
collapseText:SetPoint("CENTER")

local sortBtn = CreateFrame("Button", nil, titleBar)
sortBtn:SetHeight(18)
sortBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -4, 0)
local sortBg = sortBtn:CreateTexture(nil, "BACKGROUND")
sortBg:SetAllPoints()
sortBg:SetColorTexture(0, 0, 0, 0.35)
sortBtn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
sortBtn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.1)
local sortText = sortBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
sortText:SetPoint("CENTER")

local emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
emptyText:SetPoint("TOPLEFT", PAD + 4, -(HEADER_H + PAD))
emptyText:SetText("Nothing ready to turn in.")

local Refresh -- forward

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint(1)
    db.point = { point, relPoint, x, y }
end

local function ApplyPosition()
    local p = db.point
    frame:ClearAllPoints()
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------
local function SetSort(key)
    db.sort = key
    Refresh()
end

local function SetSound(key)
    db.sound = key
    PlayReadySound(key) -- preview
end

local function AddSortRadios(root)
    for _, s in ipairs(SORTS) do
        local key = s.key
        root:CreateRadio(s.label, function() return db.sort == key end, function() SetSort(key) end)
    end
end

local function AddSoundRadios(root)
    for _, s in ipairs(SOUNDS) do
        local key = s.key
        root:CreateRadio(s.label, function() return db.sound == key end, function() SetSound(key) end)
    end
end

local function OpenSortMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Print("Use /turnin sort level | leveldesc | zone | xp | xpasc")
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Sort by")
        AddSortRadios(root)
    end)
end

local function OpenOptionsMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Print("Type /turnin help for options.")
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Turn-In Tracker")
        local sortMenu = root:CreateButton("Sort by")
        AddSortRadios(sortMenu)
        local soundMenu = root:CreateButton("Completion sound")
        AddSoundRadios(soundMenu)
        root:CreateDivider()
        root:CreateCheckbox("Chat message on completion", function() return db.announce end,
            function() db.announce = not db.announce end)
        root:CreateCheckbox("Hide when empty", function() return db.hideWhenEmpty end,
            function() db.hideWhenEmpty = not db.hideWhenEmpty; Refresh() end)
        root:CreateCheckbox("Lock position", function() return db.locked end,
            function() db.locked = not db.locked end)
        root:CreateCheckbox("Collapsed", function() return db.collapsed end,
            function() db.collapsed = not db.collapsed; Refresh() end)
    end)
end

---------------------------------------------------------------------------
-- Title bar scripts
---------------------------------------------------------------------------
titleBar:SetScript("OnDragStart", function()
    if not db.locked then frame:StartMoving() end
end)
titleBar:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    SavePosition()
end)
titleBar:SetScript("OnClick", function(self) OpenOptionsMenu(self) end)
titleBar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Turn-In Tracker")
    GameTooltip:AddLine(db.locked and "Locked" or "Drag to move", 1, 1, 1)
    GameTooltip:AddLine("Right-click for options", 1, 1, 1)
    GameTooltip:Show()
end)
titleBar:SetScript("OnLeave", GameTooltip_Hide)

closeBtn:SetScript("OnClick", function()
    db.hidden = true
    frame:Hide()
    Print("Hidden. Type /turnin to show it again.")
end)

collapseBtn:SetScript("OnClick", function()
    db.collapsed = not db.collapsed
    Refresh()
end)

sortBtn:SetScript("OnClick", function(self) OpenSortMenu(self) end)
sortBtn:SetScript("OnEnter", function(self)
    local s = FindByKey(SORTS, db.sort)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Sort: " .. (s and s.label or "?"))
    GameTooltip:AddLine("Click to change", 1, 1, 1)
    GameTooltip:Show()
end)
sortBtn:SetScript("OnLeave", GameTooltip_Hide)

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function Row_OnClick(self, button)
    local q = self.quest
    if not q then return end
    if button == "RightButton" then
        ToggleFocus(q.id)
    else
        ShowOnMap(q.id)
    end
end

local function Row_OnEnter(self)
    local q = self.quest
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(q.title, 0.3, 1, 0.4)
    if q.sub and q.sub ~= "" then
        GameTooltip:AddLine("Turn in: " .. q.sub, 1, 1, 1, true)
    end
    if q.xp > 0 then
        GameTooltip:AddLine("Reward: " .. BreakUpLargeNumbers(q.xp) .. " XP", 0.6, 0.8, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: show turn-in on map", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click: " .. (IsFocused(q.id) and "unfocus" or "focus quest"), 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function GetQuestRow(i)
    local row = questRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)

    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(14, 14)
    row.check:SetPoint("LEFT", 4, 0)
    row.check:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")

    row.xp = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.xp:SetPoint("TOPRIGHT", -4, -4)
    row.xp:SetTextColor(0.6, 0.8, 1)

    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", 22, -3)
    row.title:SetPoint("RIGHT", row.xp, "LEFT", -6, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)

    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
    row.sub:SetPoint("RIGHT", -4, 0)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)
    row.sub:SetTextColor(0.7, 0.7, 0.7)

    row:SetScript("OnClick", Row_OnClick)
    row:SetScript("OnEnter", Row_OnEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)

    questRows[i] = row
    return row
end

local function GetZoneRow(i)
    local z = zoneRows[i]
    if z then return z end
    z = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    z:SetJustifyH("LEFT")
    z:SetTextColor(1, 0.82, 0)
    zoneRows[i] = z
    return z
end

-- Continent heading: white text with a thin rule running to the right edge.
local function GetContinentRow(i)
    local c = contRows[i]
    if c then return c end
    c = CreateFrame("Frame", nil, frame)
    c:SetHeight(CONT_H)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.text:SetPoint("LEFT", 2, 0)
    c.text:SetJustifyH("LEFT")
    c.line = c:CreateTexture(nil, "ARTWORK")
    c.line:SetColorTexture(0.3, 0.8, 0.4, 0.45)
    c.line:SetHeight(1)
    c.line:SetPoint("LEFT", c.text, "RIGHT", 6, 0)
    c.line:SetPoint("RIGHT", c, "RIGHT", -2, 0)
    contRows[i] = c
    return c
end

function Refresh()
    if not db then return end
    local inLog = CollectReadyQuests()
    DetectNewlyReady(inLog)
    local n = #quests

    titleText:SetText(("Ready to Turn In |cffffffff(%d)|r"):format(n))
    collapseText:SetText(db.collapsed and "+" or "-")
    local s = FindByKey(SORTS, db.sort)
    sortText:SetText(s and s.short or "Sort")
    sortBtn:SetWidth(sortText:GetStringWidth() + 12)

    local visible = not db.hidden and (n > 0 or not db.hideWhenEmpty)
    if not visible then
        frame:Hide()
        return
    end

    local y = HEADER_H + PAD
    local usedQuest, usedZone, usedCont = 0, 0, 0
    local focusedID = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    local groupByZone = db.sort == "zone"
    local lastZone, lastCont

    if not db.collapsed then
        for i = 1, n do
            local q = quests[i]

            if groupByZone and q.continent ~= lastCont then
                lastCont = q.continent
                lastZone = nil -- a new continent always starts a new zone heading
                usedCont = usedCont + 1
                local c = GetContinentRow(usedCont)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", PAD + 2, -(y + (usedCont > 1 and 4 or 0)))
                c:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
                c.text:SetText(q.continent)
                c:Show()
                y = y + CONT_H + (usedCont > 1 and 4 or 0)
            end

            if groupByZone and q.zone ~= lastZone then
                lastZone = q.zone
                usedZone = usedZone + 1
                local z = GetZoneRow(usedZone)
                z:ClearAllPoints()
                z:SetPoint("TOPLEFT", PAD + 10, -(y + 3))
                z:SetText(q.zone)
                z:Show()
                y = y + ZONE_H
            end

            usedQuest = usedQuest + 1
            local row = GetQuestRow(usedQuest)
            row.quest = q
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, -y)
            row:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
            local lvl = q.level and q.level > 0 and ("[" .. q.level .. "] ") or ""
            row.title:SetText(lvl .. q.title)
            if q.id == focusedID then
                row.title:SetTextColor(1, 0.82, 0)
            else
                row.title:SetTextColor(0.3, 1, 0.4)
            end
            row.xp:SetText(q.xp > 0 and (BreakUpLargeNumbers(q.xp) .. " xp") or "")
            row.sub:SetText(q.sub or "")
            row:Show()
            y = y + ROW_HEIGHT
        end
    end

    for i = usedQuest + 1, #questRows do
        questRows[i]:Hide()
        questRows[i].quest = nil
    end
    for i = usedZone + 1, #zoneRows do
        zoneRows[i]:Hide()
    end
    for i = usedCont + 1, #contRows do
        contRows[i]:Hide()
    end

    emptyText:SetShown(not db.collapsed and n == 0)

    local height
    if db.collapsed then
        height = HEADER_H
    elseif n == 0 then
        height = HEADER_H + PAD * 2 + 14
    else
        height = y + PAD
    end
    frame:SetHeight(height)
    frame:Show()
end

---------------------------------------------------------------------------
-- Events (throttled: quest log events fire in bursts)
---------------------------------------------------------------------------
local pending = false
local function QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        Refresh()
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_ACCEPTED")
events:RegisterEvent("QUEST_REMOVED")
events:RegisterEvent("QUEST_TURNED_IN")
events:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_LEVEL_UP")
if C_SuperTrack then
    pcall(events.RegisterEvent, events, "SUPER_TRACKING_CHANGED")
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        TurnInTrackerDB = TurnInTrackerDB or {}
        db = TurnInTrackerDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
        end
        if not COMPARE[db.sort] then db.sort = DEFAULTS.sort end
        if not FindByKey(SOUNDS, db.sound) then db.sound = DEFAULTS.sound end
        ApplyPosition()
        return
    end
    if event == "UNIT_QUEST_LOG_CHANGED" and arg1 ~= "player" then return end
    QueueRefresh()
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
local SORT_ALIASES = {
    level = "level_asc", levelasc = "level_asc", lvl = "level_asc",
    leveldesc = "level_desc", lvldesc = "level_desc",
    zone = "zone",
    xp = "xp_desc", xpdesc = "xp_desc",
    xpasc = "xp_asc",
}

SLASH_TURNINTRACKER1 = "/turnin"
SLASH_TURNINTRACKER2 = "/tit"
SlashCmdList.TURNINTRACKER = function(msg)
    msg = strtrim((msg or ""):lower())
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd == "" then
        db.hidden = not db.hidden
        if not db.hidden and #quests == 0 and db.hideWhenEmpty then
            Print("Shown - it will appear as soon as a quest is ready (use '/turnin empty' to always show it).")
        end
    elseif cmd == "show" then
        db.hidden = false
    elseif cmd == "hide" then
        db.hidden = true
    elseif cmd == "lock" then
        db.locked = true; Print("Window locked.")
    elseif cmd == "unlock" then
        db.locked = false; Print("Window unlocked.")
    elseif cmd == "empty" then
        db.hideWhenEmpty = not db.hideWhenEmpty
        Print(db.hideWhenEmpty and "Window hides when nothing is ready." or "Window always shows, even when empty.")
    elseif cmd == "sort" then
        local key = SORT_ALIASES[arg:gsub("[%s_%-]", "")]
        if key then
            db.sort = key
            Print("Sorting by " .. FindByKey(SORTS, key).label .. ".")
        else
            Print("Sort options: level, leveldesc, zone, xp (high first), xpasc (low first)")
        end
    elseif cmd == "sound" then
        local s = FindByKey(SOUNDS, arg)
        if s then
            SetSound(s.key)
            Print("Completion sound: " .. s.label .. ".")
        else
            local keys = {}
            for _, v in ipairs(SOUNDS) do keys[#keys + 1] = v.key end
            Print("Sounds: " .. table.concat(keys, ", "))
        end
    elseif cmd == "test" then
        PlayReadySound()
    elseif cmd == "reset" then
        db.point = CopyTable(DEFAULTS.point)
        db.hidden = false
        db.collapsed = false
        ApplyPosition()
        Print("Position reset.")
    else
        Print("/turnin - toggle window   (right-click the title bar for options)")
        Print("/turnin show | hide | lock | unlock | empty | reset | test")
        Print("/turnin sort level | leveldesc | zone | xp | xpasc")
        Print("/turnin sound quest | ready | warning | levelup | ping | none")
    end
    Refresh()
end
