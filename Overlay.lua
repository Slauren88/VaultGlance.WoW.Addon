-------------------------------------------------------------------------------
-- VaultGlance – Overlay.lua
-- Three overlay panels on the Great Vault window, one per row
-- (Dungeons, Raids, World+Delves).
--
-- Each panel shows a vertical list of completed activities growing downward.
-- Horizontal separator lines mark where each vault slot unlocks.
--
-- Layout per panel (example: Dungeons with thresholds 1/4/8):
--
--   Cinderbrew Meadery +12
--   ──────────────── Slot 1 ────────────────
--   Darkflame Cleft +10
--   Operation: Floodgate +9
--   Priory of the Sacred Flame +8
--   ──────────────── Slot 2 ────────────────
--   -
--   -
--   -
--   -
--   ──────────────── Slot 3 ────────────────
--
-- WeeklyRewardsFrame is load-on-demand (Blizzard_WeeklyRewards).
-- NOTE: SetFont requires 3 args in WoW 12.0.  _G singleton guard.
-------------------------------------------------------------------------------
local _, VP = ...

local FONT_FILE          = "Fonts\\FRIZQT__.TTF"
local BASE_FONT_SIZE     = 10
local BASE_LINE_HEIGHT   = 13
local BASE_SEP_HEIGHT    = 6
local BASE_PANEL_WIDTH   = 210
local PANEL_PAD          = 6
local RIGHT_VALUE_WIDTH  = 38
local PANEL_ALPHA        = 0.88

local overlayReady = false

local TYPE_MYTHICPLUS = 1
local TYPE_WORLD      = 6
local TYPE_RAID       = 3
local CLR

local function ShowPotentialIlvls()
    return not (VP.db and VP.db.showPotentialIlvls == false)
end

local function TintPotentialIlvls()
    return VP.db and VP.db.tintPotentialIlvls == true
end

local function OnlyHigherPotentialIlvls()
    return VP.db and VP.db.onlyHigherPotentialIlvls == true
end

local function LightHintColor(color)
    if color == CLR.EXPLORER or color == CLR.WHITE then return CLR.HINT_EXPLORER end
    if color == CLR.VETERAN then return CLR.HINT_VETERAN end
    if color == CLR.CHAMPION then return CLR.HINT_CHAMPION end
    if color == CLR.HERO then return CLR.HINT_HERO end
    if color == CLR.MYTH then return CLR.HINT_MYTH end
    return color
end

local function FormatPotentialIlvl(ilvl, color)
    local clr = TintPotentialIlvls() and LightHintColor(color) or CLR.UNCOMPLETE
    return (clr or CLR.UNCOMPLETE) .. ilvl .. "|r"
end

local function GetFontSize()
    return BASE_FONT_SIZE
end

local function GetLineHeight()
    return BASE_LINE_HEIGHT
end

local function GetSepHeight()
    return BASE_SEP_HEIGHT
end

local function GetPanelWidth()
    return BASE_PANEL_WIDTH
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
local function MakeFont(parent, size, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT_FILE, size, "")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("MIDDLE")
    fs:SetWordWrap(false)
    return fs
end

-------------------------------------------------------------------------------
-- Color constants — mapped to gear track colors
-------------------------------------------------------------------------------
CLR = {
    COMPLETE   = "|cFF00FF00",
    UNCOMPLETE = "|cFF666666",
    WHITE      = "|cFFFFFFFF",
    SLOT_LABEL = "|cFFFFD100",
    WORLD_DONE = "|cFF00FF00",
    -- Gear track colors
    EXPLORER   = "|cFFFFFFFF",   -- white (Adventurer/Explorer)
    VETERAN    = "|cFF1EFF00",   -- green (Veteran)
    CHAMPION   = "|cFF3399FF",   -- blue (Champion) — brightened
    HERO       = "|cFFCC66FF",   -- purple (Hero) — brightened
    MYTH       = "|cFFFF8000",   -- orange (Myth)
    HINT_EXPLORER = "|cFF666666",
    HINT_VETERAN  = "|cFF669F66",
    HINT_CHAMPION = "|cFF3D588E",
    HINT_HERO     = "|cFF6A4F77",
    HINT_MYTH     = "|cFF8E663E",
}

-- Short diff labels + color for raids
local DIFF_SHORT = {
    LFR    = { label = "RF",  color = CLR.VETERAN   },
    Normal = { label = "N",   color = CLR.CHAMPION   },
    Heroic = { label = "H",   color = CLR.HERO      },
    Mythic = { label = "M",   color = CLR.MYTH      },
}
local RAID_DIFF_POTENTIAL_ILVL = { LFR=243, Normal=256, Heroic=259, Mythic=272 }

local function DiffColor(diff)
    local d = DIFF_SHORT[diff]
    return d and d.color or CLR.WHITE
end

local function GetRaidPotentialHint(diff)
    return RAID_DIFF_POTENTIAL_ILVL[diff], DiffColor(diff)
end

local function DiffShort(diff)
    local d = DIFF_SHORT[diff]
    return d and d.label or "?"
end

-- Key level color for M+ dungeons
local function KeyColor(level)
    if not level or level <= 0 then return CLR.VETERAN end     -- Heroic
    if level <= 1  then return CLR.CHAMPION end                -- M0 / +1
    if level <= 9  then return CLR.HERO end                    -- +2 to +9
    return CLR.MYTH                                            -- +10+
end

local function KeyHintColor(level, state)
    if state == "hc" then return CLR.HINT_VETERAN end
    if state == "m0" then return CLR.HINT_CHAMPION end
    if not level or level <= 0 then return CLR.HINT_VETERAN end
    if level <= 1  then return CLR.HINT_CHAMPION end
    if level <= 9  then return CLR.HINT_HERO end
    return CLR.HINT_MYTH
end

-- Format dungeon key level: H or +X
local function FormatKeyLevel(level)
    if not level or level <= 0 then return "H" end
    return "+" .. level
end

local DUNGEON_LEVEL_POTENTIAL_ILVL = {
    [0] = 243,
    [1] = 256,
    [2] = 259,
    [3] = 259,
    [4] = 263,
    [5] = 263,
    [6] = 266,
    [7] = 269,
    [8] = 269,
    [9] = 269,
}

local function GetDungeonPotentialIlvl(level, state)
    if state == "hc" then return 243 end
    if state == "m0" then return 256 end
    level = tonumber(level) or 0
    if level >= 10 then return 272 end
    return DUNGEON_LEVEL_POTENTIAL_ILVL[level]
end

local function GetDungeonPotentialHint(level, state)
    return GetDungeonPotentialIlvl(level, state), KeyHintColor(level, state)
end

-- Delve tier color (display)
local function DelveTierColor(tier)
    if not tier or tier <= 0 then return CLR.EXPLORER end
    if tier <= 4  then return CLR.VETERAN end
    if tier <= 7  then return CLR.CHAMPION end
    return CLR.HERO
end

-- World row reward track colors: T1-T4 Veteran, T5-T7 Champion, T8-T13 Hero.
local function DelveIlvlColor(tier)
    if not tier or tier <= 0 then return CLR.EXPLORER end
    if tier <= 4  then return CLR.VETERAN end
    if tier <= 7  then return CLR.CHAMPION end
    return CLR.HERO
end

local function WorldActivityFallbackName(tier)
    tier = tonumber(tier) or 0
    if tier > 0 then
        return "T" .. tier .. " Activity"
    end
    return "World Activity"
end

local RITUAL_SITE_TIER_BY_ACTIVITY = {
    [5] = 1,
    [6] = 2,
    [7] = 3,
    [12] = 4,
    [13] = 5,
}

local TruncName

local WORLD_TIER_POTENTIAL_ILVL = {
    [1] = 233,
    [2] = 237,
    [3] = 240,
    [4] = 243,
    [5] = 246,
    [6] = 253,
    [7] = 256,
    [8] = 259,
    [9] = 259,
    [10] = 259,
    [11] = 259,
    [12] = 263,
    [13] = 269,
}

local function GetWorldTierPotentialIlvl(tier)
    return WORLD_TIER_POTENTIAL_ILVL[tonumber(tier) or 0]
end

local function WorldTierHintColor(tier)
    tier = tonumber(tier) or 0
    if tier <= 0 then return CLR.HINT_EXPLORER end
    if tier <= 4 then return CLR.HINT_VETERAN end
    if tier <= 7 then return CLR.HINT_CHAMPION end
    return CLR.HINT_HERO
end

local function FormatWorldActivityName(tier, name)
    tier = tonumber(tier) or 0
    name = name or ""
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or name == WorldActivityFallbackName(tier) or name == ("Tier " .. tier .. " Activity") then
        return WorldActivityFallbackName(tier)
    end
    local existingRitual, existingName = name:match("^R(%d+) (.+) T%d+$")
    if existingRitual and existingName then
        return "R" .. existingRitual .. " " .. existingName .. " T" .. tier
    end
    existingRitual, existingName = name:match("^Ritual T(%d+) (.+) %(T%d+%)$")
    if existingRitual and existingName then
        return "R" .. existingRitual .. " " .. existingName .. " T" .. tier
    end

    local ritualTier = RITUAL_SITE_TIER_BY_ACTIVITY[tier]
    if ritualTier then
        return "R" .. ritualTier .. " " .. name .. " T" .. tier
    end

    return name
end

local function FormatWorldActivityLine(tier, name, tierColor)
    local formatted = FormatWorldActivityName(tier, name)
    local prefix, place = formatted:match("^(R%d+) (.+) T%d+$")
    if prefix and place then
        local tag = "T" .. tostring(tier)
        local maxNameLen = 25
        local available = math.max(4, maxNameLen - #prefix - #tag - 2)
        local shortPlace = place
        if #shortPlace > available then
            shortPlace = shortPlace:sub(1, math.max(1, available - 1)) .. "."
        end
        return CLR.WHITE .. prefix .. " |r" .. tierColor .. tag .. "|r " .. CLR.WHITE .. shortPlace .. "|r"
    end
    local maxNameLen = 25
    if #formatted > maxNameLen then
        formatted = formatted:sub(1, math.max(1, maxNameLen - 1)) .. "."
    end
    return CLR.WHITE .. formatted .. "|r"
end

function TruncName(name)
    local maxNameLen = 25
    if not name then return "" end
    if #name <= maxNameLen then return name end
    -- Find the last space that fits within the limit
    local cut = name:sub(1, maxNameLen)
    local lastSpace = cut:match("^.*() ")
    if lastSpace and lastSpace > 1 then
        return cut:sub(1, lastSpace - 1) .. "..."
    end
    -- Single long word with no spaces — hard cut
    return cut:gsub(" +$", "") .. "..."
end

local function TruncNameWithReserve(name, reserve)
    local maxNameLen = 25 - (reserve or 0)
    maxNameLen = math.max(8, maxNameLen)
    if not name then return "" end
    if #name <= maxNameLen then return name end

    local cut = name:sub(1, maxNameLen)
    local lastSpace = cut:match("^.*() ")
    if lastSpace and lastSpace > 1 then
        return cut:sub(1, lastSpace - 1) .. ".."
    end
    return cut:gsub(" +$", "") .. ".."
end

-------------------------------------------------------------------------------
-- PANEL OBJECT
-------------------------------------------------------------------------------
local MAX_ROWS = 20
local MAX_SEPS = 5

local function ApplyPanelMetrics(panel)
    local panelWidth = GetPanelWidth()
    local fontSize = GetFontSize()
    local lineHeight = GetLineHeight()

    panel:SetWidth(panelWidth)
    for i = 1, MAX_ROWS do
        local row = panel.rows and panel.rows[i]
        if row then
            row:SetFont(FONT_FILE, fontSize, "")
            row:SetWidth(panelWidth - PANEL_PAD * 2 - 52)
            row:SetHeight(lineHeight)
        end
    end
    for i = 1, MAX_SEPS do
        local sep = panel.seps and panel.seps[i]
        if sep then
            sep:SetWidth(panelWidth - PANEL_PAD * 2)
        end
        local label = panel.rewardLabels and panel.rewardLabels[i]
        if label then
            label:SetFont(FONT_FILE, fontSize, "")
            label:SetHeight(lineHeight)
        end
    end
    for i = 1, MAX_ROWS do
        local label = panel.rowIlvlLabels and panel.rowIlvlLabels[i]
        if label then
            label:SetFont(FONT_FILE, fontSize, "")
            label:SetHeight(lineHeight)
        end
    end
    if panel.overflowBtn and panel.overflowBtn.label then
        panel.overflowBtn.label:SetFont(FONT_FILE, 9, "")
    end
end

local function CreatePanel(name, parent)
    local panel = CreateFrame("Frame", name, parent, "BackdropTemplate")
    panel:SetWidth(GetPanelWidth())
    panel:SetHeight(50)
    panel:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    panel:SetBackdropColor(0.03, 0.03, 0.08, PANEL_ALPHA)
    panel:SetBackdropBorderColor(0.4, 0.35, 0.2, 0.6)
    panel:SetFrameLevel(parent:GetFrameLevel() + 15)

    panel.rows = {}
    panel.rowIlvlLabels = {}
    for i = 1, MAX_ROWS do
        local fs = MakeFont(panel, GetFontSize(), "LEFT")
        fs:SetWidth(GetPanelWidth() - PANEL_PAD * 2 - RIGHT_VALUE_WIDTH)
        fs:SetHeight(GetLineHeight())
        fs:Hide()
        panel.rows[i] = fs

        local hint = MakeFont(panel, GetFontSize(), "RIGHT")
        hint:SetWidth(50)
        hint:SetHeight(GetLineHeight())
        hint:Hide()
        panel.rowIlvlLabels[i] = hint
    end

    panel.seps = {}
    for i = 1, MAX_SEPS do
        local line = panel:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.6, 0.5, 0.2, 0.7)
        line:SetHeight(1)
        line:SetWidth(GetPanelWidth() - PANEL_PAD * 2)
        line:Hide()
        panel.seps[i] = line
    end

    -- Right-aligned reward ilvl labels (one per separator/slot)
    panel.rewardLabels = {}
    for i = 1, MAX_SEPS do
        local fs = MakeFont(panel, GetFontSize(), "RIGHT")
        fs:SetWidth(50)
        fs:SetHeight(GetLineHeight())
        fs:Hide()
        panel.rewardLabels[i] = fs
    end

    -- Overflow indicator (+X) — anchored bottom-right, hidden by default
    local overflowBtn = CreateFrame("Button", nil, panel)
    overflowBtn:SetSize(30, 14)
    overflowBtn:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 3)

    local overflowText = MakeFont(overflowBtn, 9, "RIGHT")
    overflowText:SetAllPoints()
    overflowBtn.label = overflowText
    overflowBtn.tooltipLines = {}

    overflowBtn:SetScript("OnEnter", function(self)
        if #self.tooltipLines == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Remaining bosses:", 1, 0.82, 0, true)
        for _, line in ipairs(self.tooltipLines) do
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    overflowBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    overflowBtn:Hide()
    panel.overflowBtn = overflowBtn

    ApplyPanelMetrics(panel)

    return panel
end

-------------------------------------------------------------------------------
-- Populate a panel.
-- entries: { { text = "..." }, ... }
-- thresholds: { { at = N }, ... }  (separator after N entries)
-------------------------------------------------------------------------------
local function PopulatePanel(panel, entries, thresholds)
    ApplyPanelMetrics(panel)
    for i = 1, MAX_ROWS do panel.rows[i]:Hide() end
    for i = 1, MAX_ROWS do panel.rowIlvlLabels[i]:Hide() end
    for i = 1, MAX_SEPS do panel.seps[i]:Hide() end
    for i = 1, MAX_SEPS do panel.rewardLabels[i]:Hide() end

    -- Map threshold positions to their data for quick lookup
    local threshMap = {}
    for i, t in ipairs(thresholds) do
        threshMap[t.at] = {
            idx = i,
            ilvl = t.ilvl,
            color = t.color,
            complete = t.complete,
            progressText = t.progressText,
            hintIlvl = t.hintIlvl,
            hintColor = t.hintColor,
        }
    end

    local function GetCutoffIlvl(idx)
        local cutoff
        for i = 1, (idx or 1) - 1 do
            if threshMap[i] and threshMap[i].ilvl then
                cutoff = threshMap[i].ilvl
            end
        end
        return cutoff
    end

    local function ShouldShowPotentialIlvl(ilvl, cutoff)
        if not ilvl then return false end
        return (not OnlyHigherPotentialIlvls()) or not cutoff or ilvl > cutoff
    end

    local function FindPreviousThreshold(idx)
        local prev = 0
        for _, t in ipairs(thresholds) do
            local at = t.at or 0
            if at < idx and at > prev then
                prev = at
            end
        end
        return prev
    end

    local function FindNextThreshold(idx)
        local nextAt
        for _, t in ipairs(thresholds) do
            local at = t.at or 0
            if at >= idx and (not nextAt or at < nextAt) then
                nextAt = at
            end
        end
        return nextAt
    end

    local function IsLastDistinctHintInSegment(idx, hintIlvl)
        local nextAt = FindNextThreshold(idx) or #entries
        for i = idx + 1, nextAt - 1 do
            if entries[i] and entries[i].hintIlvl == hintIlvl then
                return false
            end
        end
        return true
    end

    local function ShouldShowEntryHint(idx, hintIlvl)
        if not ShowPotentialIlvls() or not hintIlvl then return false end
        local nextAt = FindNextThreshold(idx)
        if not nextAt then return false end

        local nextThreshold = threshMap[nextAt]
        if nextThreshold and nextThreshold.ilvl then
            return ShouldShowPotentialIlvl(hintIlvl, nextThreshold.ilvl)
        end

        if entries[idx] and entries[idx].upgradeOnly then
            if nextThreshold and nextThreshold.hintIlvl then
                return ShouldShowPotentialIlvl(hintIlvl, nextThreshold.hintIlvl)
            end
            return ShouldShowPotentialIlvl(hintIlvl, GetCutoffIlvl(idx))
        end

        return IsLastDistinctHintInSegment(idx, hintIlvl)
    end

    local function GetPotentialIlvl(idx)
        if not ShowPotentialIlvls() then return nil end
        if threshMap[idx] and threshMap[idx].ilvl then return nil end
        local cutoff = GetCutoffIlvl(idx)
        if entries[idx] and entries[idx].hintIlvl then
            if ShouldShowEntryHint(idx, entries[idx].hintIlvl) then
                return entries[idx].hintIlvl, entries[idx].hintColor
            end
            return nil
        end
        for _, t in ipairs(thresholds) do
            if (t.at or 0) > idx and t.ilvl then
                if ShouldShowPotentialIlvl(t.ilvl, cutoff) then
                    return t.ilvl, t.color
                end
                return nil
            end
        end
        return nil
    end

    local threshIdx = 1
    local sepUsed   = 0
    local rowUsed   = 0
    local yOff      = -PANEL_PAD
    local sepHeight = GetSepHeight()
    local lineHeight = GetLineHeight()

    for idx = 1, #entries do
        while threshIdx <= #thresholds and thresholds[threshIdx].at < idx do
            sepUsed = sepUsed + 1
            if sepUsed <= MAX_SEPS then
                local sep = panel.seps[sepUsed]
                sep:ClearAllPoints()
                sep:SetPoint("TOPLEFT", panel, "TOPLEFT", PANEL_PAD, yOff - sepHeight / 2)
                sep:Show()
                yOff = yOff - sepHeight
            end
            threshIdx = threshIdx + 1
        end

        rowUsed = rowUsed + 1
        if rowUsed <= MAX_ROWS then
            local row = panel.rows[rowUsed]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", PANEL_PAD, yOff)
            row:SetText(entries[idx].text)
            row:Show()

            -- If this entry is the last before a threshold, show reward ilvl
            local tm = threshMap[idx]
            if tm and tm.idx <= MAX_SEPS then
                local rl = panel.rewardLabels[tm.idx]
                rl:ClearAllPoints()
                rl:SetPoint("RIGHT", panel, "TOPRIGHT", -PANEL_PAD, yOff - lineHeight / 2)
                if tm.ilvl then
                    local clr = tm.color or CLR.WHITE
                    rl:SetText(clr .. tm.ilvl .. "|r")
                    rl:Show()
                elseif not tm.complete and tm.progressText then
                    rl:SetText(CLR.UNCOMPLETE .. tm.progressText .. "|r")
                    rl:Show()
                elseif tm.hintIlvl then
                    rl:SetText(FormatPotentialIlvl(tm.hintIlvl, tm.hintColor))
                    rl:Show()
                end
            else
                local hintIlvl, hintColor = GetPotentialIlvl(idx)
                if hintIlvl then
                    local hint = panel.rowIlvlLabels[rowUsed]
                    hint:ClearAllPoints()
                    hint:SetPoint("RIGHT", panel, "TOPRIGHT", -PANEL_PAD, yOff - lineHeight / 2)
                    hint:SetText(FormatPotentialIlvl(hintIlvl, hintColor))
                    hint:Show()
                end
            end

            yOff = yOff - lineHeight
        end
    end

    while threshIdx <= #thresholds do
        sepUsed = sepUsed + 1
        if sepUsed <= MAX_SEPS then
            local sep = panel.seps[sepUsed]
            sep:ClearAllPoints()
            sep:SetPoint("TOPLEFT", panel, "TOPLEFT", PANEL_PAD, yOff - sepHeight / 2)
            sep:Show()
            yOff = yOff - sepHeight
        end
        threshIdx = threshIdx + 1
    end

    panel:SetHeight(math.max(math.abs(yOff) + PANEL_PAD, 30))

    -- Hide overflow by default
    if panel.overflowBtn then panel.overflowBtn:Hide() end
end

-------------------------------------------------------------------------------
-- Set overflow indicator on a panel
-- overflow: list of { text = "..." } entries to show in tooltip
-------------------------------------------------------------------------------
local function SetPanelOverflow(panel, overflow)
    if not panel or not panel.overflowBtn then return end
    if not overflow or #overflow == 0 then
        panel.overflowBtn:Hide()
        return
    end

    panel.overflowBtn.label:SetText(CLR.SLOT_LABEL .. "+" .. #overflow .. "|r")

    -- Strip color codes for tooltip readability
    local lines = {}
    for _, e in ipairs(overflow) do
        -- Keep the raw colored text — GameTooltip:AddLine handles it
        lines[#lines + 1] = e.text
    end
    panel.overflowBtn.tooltipLines = lines
    panel.overflowBtn:Show()
end

-------------------------------------------------------------------------------
-- Sort activities by threshold ascending
-------------------------------------------------------------------------------
local function SortByThreshold(activities)
    if VP.GetSortedActivities then
        return VP:GetSortedActivities(activities or {})
    end

    local sorted = {}
    for i, a in ipairs(activities or {}) do sorted[i] = a end
    table.sort(sorted, function(a, b)
        if a.threshold ~= b.threshold then return a.threshold < b.threshold end
        return (a.index or 0) < (b.index or 0)
    end)
    return sorted
end

-------------------------------------------------------------------------------
-- Get reward ilvl for an activity slot
-- If the item isn't cached yet, request it and schedule a delayed refresh.
-------------------------------------------------------------------------------
local pendingItemRetry = false

local function GetRewardIlvl(activityID)
    if not C_WeeklyRewards or not C_WeeklyRewards.GetExampleRewardItemHyperlinks then
        return nil
    end
    local cached = VP.GetRewardIlvl and VP:GetRewardIlvl(activityID) or nil
    if cached then return cached end
    local link = C_WeeklyRewards.GetExampleRewardItemHyperlinks(activityID)
    if not link then return nil end

    local ilvl
    if C_Item and C_Item.GetItemInfo then
        local _, _, _, il = C_Item.GetItemInfo(link)
        ilvl = il
    elseif GetItemInfo then
        local _, _, _, il = GetItemInfo(link)
        ilvl = il
    end

    if not ilvl then
        -- Item not cached — request load and schedule one retry
        local itemID = tonumber(link:match("item:(%d+)"))
        if itemID and C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        if not pendingItemRetry then
            pendingItemRetry = true
            C_Timer.After(0.5, function()
                pendingItemRetry = false
                if VP.RefreshOverlay then VP:RefreshOverlay() end
            end)
        end
    end

    return ilvl
end

-------------------------------------------------------------------------------
-- DUNGEON layout
-- Uses GetSortedProgressForActivity(1, activityID) for level breakdown,
-- merges with local tracking + GetRunHistory for names.
-- Unmatched entries show "Dungeon +X" or "Dungeon H".
-------------------------------------------------------------------------------
local function BuildDungeonLayout()
    if not C_WeeklyRewards or not C_WeeklyRewards.GetActivities then
        return {{ text = CLR.UNCOMPLETE .. "No data|r" }}, {}
    end

    local activities = C_WeeklyRewards.GetActivities(TYPE_MYTHICPLUS)
    if not activities or #activities == 0 then
        return {{ text = CLR.UNCOMPLETE .. "No dungeon data|r" }}, {}
    end
    activities = SortByThreshold(activities)

    local merged = VP.GetMergedDungeonRuns and VP:GetMergedDungeonRuns(activities) or {}
    local dDiffs = VP.chardb and VP.chardb.dungeonDiffs or {}

    -- Build entries
    local maxThreshold = activities[#activities].threshold

    -- Determine M0 and HC cutoffs from slot ilvls
    -- Runs sorted descending. Thresholds mark vault slot boundaries.
    -- If a slot ilvl >= 256: all runs up to that threshold are M0
    -- If a slot ilvl < 256 (and > 0): that threshold and below are HC
    local ILVL_M0 = 256
    local m0Cutoff = 0          -- positions 1..m0Cutoff = confirmed M0
    local hcCutoff = maxThreshold + 1  -- positions hcCutoff..max = confirmed HC
    for _, a in ipairs(activities) do
        local ilvl = GetRewardIlvl(a.id)
        if ilvl then
            if ilvl >= ILVL_M0 then
                if a.threshold > m0Cutoff then m0Cutoff = a.threshold end
            else
                if a.threshold < hcCutoff then hcCutoff = a.threshold end
            end
        end
    end

    local entries = {}
    local mergedIdx = 1
    for i = 1, maxThreshold do
        if mergedIdx <= #merged then
            local m = merged[mergedIdx]
            local kc = KeyColor(m.level)
            local kf = FormatKeyLevel(m.level)

            -- For level-0 entries, determine H vs M0
            local state = nil  -- "m0", "hc", "ambiguous", or nil (keystones use kc/kf)
            if m.level <= 0 then
                if m.name and dDiffs[m.name] then
                    -- ENCOUNTER_END told us the exact difficulty
                    if dDiffs[m.name] == 23 then
                        state = "m0"
                    else
                        state = "hc"
                    end
                elseif mergedIdx <= m0Cutoff then
                    state = "m0"
                elseif mergedIdx >= hcCutoff then
                    state = "hc"
                else
                    state = "ambiguous"
                end
            end

            -- Apply state to colors
            if state == "m0" then
                kc = CLR.CHAMPION; kf = "M0"
            elseif state == "hc" then
                kc = CLR.VETERAN; kf = "HC"
            end

            local text
            if state == "ambiguous" then
                local tag = CLR.VETERAN .. "HC|r" .. CLR.WHITE .. " / " .. "|r" .. CLR.CHAMPION .. "M0|r"
                if m.name then
                    if VP.db and VP.db.colorFullLine then
                        text = CLR.CHAMPION .. "HC/M0 " .. TruncName(m.name) .. "|r"
                    else
                        text = tag .. " " .. CLR.WHITE .. TruncName(m.name) .. "|r"
                    end
                else
                    if VP.db and VP.db.colorFullLine then
                        text = CLR.CHAMPION .. "HC/M0 Dungeon|r"
                    else
                        text = tag .. " " .. CLR.WHITE .. "Dungeon|r"
                    end
                end
            elseif m.name then
                if VP.db and VP.db.colorFullLine then
                    text = kc .. kf .. " " .. TruncName(m.name) .. "|r"
                else
                    text = kc .. kf .. "|r " .. CLR.WHITE .. TruncName(m.name) .. "|r"
                end
            else
                if VP.db and VP.db.colorFullLine then
                    text = kc .. kf .. " Dungeon|r"
                else
                    text = kc .. kf .. "|r " .. CLR.WHITE .. "Dungeon|r"
                end
            end
            entries[#entries + 1] = {
                text = text,
                hintIlvl = GetDungeonPotentialIlvl(m.level, state),
                hintColor = KeyHintColor(m.level, state),
            }
            mergedIdx = mergedIdx + 1
        else
            entries[#entries + 1] = { text = CLR.UNCOMPLETE .. "-|r" }
        end
    end

    -- Thresholds with ilvl — color based on per-slot activityTierID
    -- 102 = M0 (blue), 101 = Heroic (green), 103+ = keystone
    local thresholds = {}
    for slot, a in ipairs(activities) do
        local complete = (a.progress or 0) >= (a.threshold or 0)
        local ilvl = complete and GetRewardIlvl(a.id) or nil
        local color
        local hintIlvl
        local hintColor
        if a.level > 0 then
            color = KeyColor(a.level)
            hintIlvl, hintColor = GetDungeonPotentialHint(a.level)
        elseif a.activityTierID == 102 then
            color = CLR.CHAMPION  -- M0 = blue
            hintIlvl, hintColor = GetDungeonPotentialHint(0, "m0")
        elseif a.activityTierID == 101 then
            color = CLR.VETERAN   -- Heroic = green
            hintIlvl, hintColor = GetDungeonPotentialHint(0, "hc")
        else
            color = CLR.VETERAN
            hintIlvl, hintColor = GetDungeonPotentialHint(0, "hc")
        end
        if #merged > 0 then
            local entryHint = entries[math.min(a.threshold or 0, #merged)]
            if entryHint and entryHint.hintIlvl then
                hintIlvl, hintColor = entryHint.hintIlvl, entryHint.hintColor
            end
        end
        thresholds[#thresholds + 1] = {
            at = a.threshold,
            ilvl = ilvl,
            color = color,
            hintIlvl = hintIlvl,
            hintColor = hintColor,
            complete = complete,
            progressText = string.format("%d/%d", a.progress or 0, a.threshold or 0),
        }
    end

    return entries, thresholds
end

-------------------------------------------------------------------------------
-- RAID layout
-------------------------------------------------------------------------------
local DIFF_NAMES = {
    [17] = "LFR", [14] = "Normal", [15] = "Heroic", [16] = "Mythic",
    [1] = "LFR", [2] = "Normal", [3] = "Heroic", [4] = "Mythic",
}

local function GetDiffName(level)
    if DIFF_NAMES[level] then return DIFF_NAMES[level] end
    if GetDifficultyInfo then
        local name = GetDifficultyInfo(level)
        if name and name ~= "" then return name end
    end
    return "Diff" .. tostring(level)
end

local function BuildRaidLayout()
    if not C_WeeklyRewards or not C_WeeklyRewards.GetActivities then
        return {{ text = CLR.UNCOMPLETE .. "No data|r" }}, {}, nil
    end

    local activities = C_WeeklyRewards.GetActivities(TYPE_RAID)
    if not activities or #activities == 0 then
        return {{ text = CLR.UNCOMPLETE .. "No raid data|r" }}, {}, nil
    end
    activities = SortByThreshold(activities)

    local kills = VP.GetCurrentRaidKills and VP:GetCurrentRaidKills() or {}

    local maxThreshold = math.max(activities[#activities].threshold, 8)
    local entries = {}
    for i = 1, maxThreshold do
        if i <= #kills then
            local k = kills[i]
            local dc = DiffColor(k.difficulty)
            local ds = DiffShort(k.difficulty)
            local hintIlvl, hintColor = GetRaidPotentialHint(k.difficulty)
            local bossName = TruncNameWithReserve(k.boss, 0)
            if VP.db and VP.db.colorFullLine then
                entries[#entries + 1] = {
                    text = dc .. ds .. " " .. bossName .. "|r",
                    hintIlvl = hintIlvl,
                    hintColor = hintColor,
                    upgradeOnly = true,
                }
            else
                entries[#entries + 1] = {
                    text = dc .. ds .. "|r " .. CLR.WHITE .. bossName .. "|r",
                    hintIlvl = hintIlvl,
                    hintColor = hintColor,
                    upgradeOnly = true,
                }
            end
        else
            entries[#entries + 1] = { text = CLR.UNCOMPLETE .. "-|r" }
        end
    end

    local thresholds = {}
    for slot, a in ipairs(activities) do
        local complete = (a.progress or 0) >= (a.threshold or 0)
        local ilvl = complete and GetRewardIlvl(a.id) or nil
        local killForSlot = kills[math.min(a.threshold or 0, #kills)]
        local diffName = (killForSlot and (killForSlot.difficulty or killForSlot.diff)) or GetDiffName(a.level)
        local color = DiffColor(diffName)
        local hintIlvl, hintColor = GetRaidPotentialHint(diffName)
        if complete and hintIlvl and (not ilvl or hintIlvl > ilvl) then
            ilvl = hintIlvl
            color = hintColor
        end
        thresholds[#thresholds + 1] = {
            at = a.threshold,
            ilvl = ilvl,
            color = color,
            hintIlvl = hintIlvl,
            hintColor = hintColor,
            complete = complete,
            progressText = string.format("%d/%d", a.progress or 0, a.threshold or 0),
        }
    end

    return entries, thresholds, nil
end

-------------------------------------------------------------------------------
-- WORLD + DELVES layout
-- Type 6 = World/Delves in Midnight.
-- C_WeeklyRewards.GetSortedProgressForActivity(6, activityID) returns exact
-- per-tier breakdown: { difficulty=8, numPoints=4 }, { difficulty=7, numPoints=1 }
-- We expand that into individual entries and merge with local tracking for names.
-------------------------------------------------------------------------------
local function BuildWorldLayout()
    local localDelves = VP.chardb and VP.chardb.delves or {}

    -- Read vault API (Type 6)
    local activities = nil
    if C_WeeklyRewards and C_WeeklyRewards.GetActivities then
        local raw = C_WeeklyRewards.GetActivities(TYPE_WORLD)
        if raw and #raw > 0 then
            activities = SortByThreshold(raw)
        end
    end

    local totalProgress = 0
    local maxThreshold  = 8
    local thresholds    = {}
    local merged = VP.GetMergedWorldRuns and VP:GetMergedWorldRuns(activities) or {}

    if activities then
        for _, a in ipairs(activities) do
            if a.progress > totalProgress then totalProgress = a.progress end
        end
        maxThreshold = math.max(activities[#activities].threshold, 8)
        local rewardThresholds = VP.GetWorldThresholdRewards and VP:GetWorldThresholdRewards(activities) or {}
        for _, t in ipairs(rewardThresholds) do
            local hintTier = t.level
            if #merged > 0 then
                local runForSlot = merged[math.min(t.at or 0, #merged)]
                if runForSlot and runForSlot.tier then
                    hintTier = runForSlot.tier
                end
            end
            thresholds[#thresholds + 1] = {
                at = t.at,
                ilvl = ((totalProgress or 0) >= (t.at or 0)) and t.ilvl or nil,
                color = DelveIlvlColor(t.level),
                hintIlvl = GetWorldTierPotentialIlvl(hintTier),
                hintColor = WorldTierHintColor(hintTier),
                complete = (totalProgress or 0) >= (t.at or 0),
                progressText = string.format("%d/%d", totalProgress or 0, t.at or 0),
            }
        end
    else
        totalProgress = #localDelves
        thresholds = { { at = 2 }, { at = 4 }, { at = 8 } }
    end

    -- Build entries
    local entries = {}
    local mergedIdx = 1
    for i = 1, maxThreshold do
        if mergedIdx <= #merged then
            local m = merged[mergedIdx]
            if m.tier > 0 then
                local tc = DelveTierColor(m.tier)
                local text
                if m.name then
                    if m.worldActivity then
                        text = FormatWorldActivityLine(m.tier, m.name, tc)
                    elseif VP.db and VP.db.colorFullLine then
                        text = tc .. "T" .. m.tier .. " " .. TruncName(m.name) .. "|r"
                    else
                        text = tc .. "T" .. m.tier .. "|r " .. CLR.WHITE .. TruncName(m.name) .. "|r"
                    end
                else
                    -- No local name
                    if VP.db and VP.db.colorFullLine then
                        text = tc .. WorldActivityFallbackName(m.tier) .. "|r"
                    else
                        text = tc .. "T" .. m.tier .. "|r " .. CLR.WHITE .. "Activity|r"
                    end
                    if false then
                    local PREY_SUFFIX = { [1] = "N", [5] = "H", [8] = "NM" }
                    local prey = PREY_SUFFIX[m.tier]
                    if m.tier >= 12 then
                        if VP.db and VP.db.colorFullLine then
                            text = tc .. WorldActivityFallbackName(m.tier) .. "|r"
                        else
                            text = CLR.WHITE .. "Tier " .. "|r" .. tc .. m.tier .. "|r" .. CLR.WHITE .. " Activity|r"
                        end
                    elseif prey then
                        -- Delve Tx / Prey D — tier and prey rank colored
                        if VP.db and VP.db.colorFullLine then
            text = tc .. "Delve T" .. m.tier .. " / Prey " .. prey .. ((m.tier == 1) and " / World" or "") .. "|r"
                        else
            text = CLR.WHITE .. "Delve " .. "|r" .. tc .. "T" .. m.tier .. "|r" .. CLR.WHITE .. " / Prey " .. "|r" .. tc .. prey .. "|r" .. ((m.tier == 1) and (CLR.WHITE .. " / World|r") or "")
                        end
                    else
                        -- Plain Delve Tx
                        if VP.db and VP.db.colorFullLine then
                            text = tc .. "Delve T" .. m.tier .. "|r"
                        else
                            text = CLR.WHITE .. "Delve" .. "|r " .. tc .. "T" .. m.tier .. "|r"
                        end
                    end
                    end
                end
                entries[#entries + 1] = {
                    text = text,
                    hintIlvl = GetWorldTierPotentialIlvl(m.tier),
                    hintColor = WorldTierHintColor(m.tier),
                }
            else
                entries[#entries + 1] = {
                    text = CLR.WORLD_DONE .. TruncName(m.name) .. "|r"
                }
            end
            mergedIdx = mergedIdx + 1
        else
            entries[#entries + 1] = { text = CLR.UNCOMPLETE .. "-|r" }
        end
    end

    return entries, thresholds
end

-------------------------------------------------------------------------------
-- Find anchor frame for a vault row
-------------------------------------------------------------------------------
local function FindRowAnchor(thresholdType)
    local vf = WeeklyRewardsFrame
    if not vf then return nil end

    if vf.Activities then
        for _, actFrame in ipairs(vf.Activities) do
            if actFrame.type == thresholdType then
                return actFrame
            end
        end
    end

    return nil
end

-------------------------------------------------------------------------------
-- Panel management
-------------------------------------------------------------------------------
local panels = {}

local function EnsurePanels()
    local vf = WeeklyRewardsFrame
    if not vf then return false end

    for _, pType in ipairs({ TYPE_MYTHICPLUS, TYPE_RAID, TYPE_WORLD }) do
        local name = "VPOverlayPanel_" .. pType
        if not panels[pType] then
            if _G[name] then
                panels[pType] = _G[name]
            else
                panels[pType] = CreatePanel(name, vf)
                _G[name] = panels[pType]
            end
        end
    end
    return true
end

-- Order to display: Dungeons, Raids, World (top to bottom)
local PANEL_ORDER = { TYPE_RAID, TYPE_MYTHICPLUS, TYPE_WORLD }

local function PositionPanels()
    local vf = WeeklyRewardsFrame
    if not vf then return end

    -- Find ANY activity frame to use as a vertical/horizontal reference
    local refFrame = nil
    if vf.Activities then
        for _, actFrame in ipairs(vf.Activities) do
            if actFrame:IsShown() then
                if not refFrame then
                    refFrame = actFrame
                else
                    -- Pick the topmost one
                    local aTop = actFrame:GetTop() or 0
                    local rTop = refFrame:GetTop() or 0
                    if aTop > rTop then refFrame = actFrame end
                end
            end
        end
    end

    -- Stack all panels vertically, anchored to the left of the reference
    -- or to the left of the vault frame itself
    local anchor = refFrame or vf
    local anchorPoint = refFrame and "TOPLEFT" or "TOPLEFT"
    local yOff = refFrame and 4 or -42

    for i, pType in ipairs(PANEL_ORDER) do
        local panel = panels[pType]
        if panel then
            panel:ClearAllPoints()
            if i == 1 then
                panel:SetPoint("TOPRIGHT", anchor, anchorPoint, -4, yOff)
            else
                local prevPanel = panels[PANEL_ORDER[i - 1]]
                if prevPanel then
                    panel:SetPoint("TOPRIGHT", prevPanel, "BOTTOMRIGHT", 0, -25)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Delve info + controls panel (to the left of the World panel)
-------------------------------------------------------------------------------
local infoPanel = nil
local dungeonInfoPanel = nil
-------------------------------------------------------------------------------
-- Helper: create a small info button (! with tooltip)
-------------------------------------------------------------------------------
local function CreateInfoBtn(parent, tooltipFunc)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 20)

    local txt = btn:CreateFontString(nil, "OVERLAY")
    txt:SetFont(FONT_FILE, 14, "")
    txt:SetPoint("CENTER")
    txt:SetText("|cFFFFCC00!|r")

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        tooltipFunc(GameTooltip)
        GameTooltip:Show()
        txt:SetText("|cFFFFFFFF!|r")
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
        txt:SetText("|cFFFFCC00!|r")
    end)

    return btn
end

local function DelveInfoTooltip(tooltip)
    tooltip:AddLine("World / Delves", 1, 0.82, 0)
    tooltip:AddLine(" ")
    tooltip:AddLine("This list follows the World row in the Great Vault.", 1, 1, 1, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Tiers come from the Great Vault.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("Names are saved when VaultGlance can identify the activity.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Examples:", 1, 0.82, 0, true)
    tooltip:AddLine("  T11 Delve Name", 0.7, 0.7, 0.7)
    tooltip:AddLine("  T7 Activity", 0.7, 0.7, 0.7)
    tooltip:AddLine("  R3 T7 Daggerspine Point", 0.7, 0.7, 0.7)
    tooltip:AddLine(" ")
    tooltip:AddLine("Unknown world activities are shown as Tx Activity.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Ritual Sites:", 1, 0.82, 0, true)
    tooltip:AddLine("  R1 / R2 / R3 count as T5 / T6 / T7.", 0.7, 0.7, 0.7)
    tooltip:AddLine("  R4 / R5 count as T12 / T13.", 0.7, 0.7, 0.7)
    tooltip:AddLine(" ")
    tooltip:AddLine("Grey/shaded ilvls are previews.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("They show which activity may affect the next unlock.", 0.7, 0.7, 0.7, true)
end

local function DungeonInfoTooltip(tooltip)
    tooltip:AddLine("Dungeons", 1, 0.82, 0)
    tooltip:AddLine(" ")
    tooltip:AddLine("This list follows the Dungeon row in the Great Vault.", 1, 1, 1, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Mythic+ levels come from the Great Vault.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("Dungeon names are saved when VaultGlance can identify them.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Examples:", 1, 0.82, 0, true)
    tooltip:AddLine("  +10 Nexus-Point Xenas", 0.7, 0.7, 0.7)
    tooltip:AddLine("  +4 Dungeon Name", 0.7, 0.7, 0.7)
    tooltip:AddLine("  M0 Dungeon Name", 0.7, 0.7, 0.7)
    tooltip:AddLine("  HC Dungeon Name", 0.7, 0.7, 0.7)
    tooltip:AddLine(" ")
    tooltip:AddLine("Heroic and Mythic 0 can be hard to tell apart.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("VaultGlance uses saved dungeon data and reward level to guess.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("If a dungeon shows as Unknown Dungeon, hover the Great Vault dungeon reward.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("VaultGlance can often read the name from that tooltip.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine(" ")
    tooltip:AddLine("Grey/shaded ilvls are previews.", 0.7, 0.7, 0.7, true)
    tooltip:AddLine("They show which run may affect the next unlock.", 0.7, 0.7, 0.7, true)
end

-------------------------------------------------------------------------------
-- Delve info panel (just ! with tooltip)
-------------------------------------------------------------------------------
local function EnsureInfoPanel()
    if infoPanel then return infoPanel end
    local vf = WeeklyRewardsFrame
    if not vf then return nil end

    local f = CreateFrame("Frame", "VPDelveInfoPanel", vf, "BackdropTemplate")
    f:SetSize(28, 28)
    f:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.03, 0.03, 0.08, PANEL_ALPHA)
    f:SetBackdropBorderColor(0.4, 0.35, 0.2, 0.6)
    f:SetFrameLevel(vf:GetFrameLevel() + 16)

    local warnBtn = CreateInfoBtn(f, DelveInfoTooltip)
    warnBtn:SetPoint("CENTER", f, "CENTER", 0, 0)

    infoPanel = f
    return f
end

-------------------------------------------------------------------------------
-- Dungeon info panel (just ! with tooltip)
-------------------------------------------------------------------------------
local function EnsureDungeonInfoPanel()
    if dungeonInfoPanel then return dungeonInfoPanel end
    local vf = WeeklyRewardsFrame
    if not vf then return nil end

    local f = CreateFrame("Frame", "VPDungeonInfoPanel", vf, "BackdropTemplate")
    f:SetSize(28, 28)
    f:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.03, 0.03, 0.08, PANEL_ALPHA)
    f:SetBackdropBorderColor(0.4, 0.35, 0.2, 0.6)
    f:SetFrameLevel(vf:GetFrameLevel() + 16)

    local warnBtn = CreateInfoBtn(f, DungeonInfoTooltip)
    warnBtn:SetPoint("CENTER", f, "CENTER", 0, 0)

    dungeonInfoPanel = f
    return f
end

-------------------------------------------------------------------------------
-- Settings panel (top-right of vault frame)
-- Two toggle buttons: minimap button and hover summary
-------------------------------------------------------------------------------
local settingsPanel = nil

local function EnsureSettingsPanel()
    if settingsPanel then return settingsPanel end
    local vf = WeeklyRewardsFrame
    if not vf then return nil end

    local f = CreateFrame("Frame", "VPSettingsPanel", vf, "BackdropTemplate")
    f:SetSize(138, 40)
    f:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets   = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropColor(0.03, 0.03, 0.08, PANEL_ALPHA)
    f:SetBackdropBorderColor(0.4, 0.35, 0.2, 0.6)
    f:SetFrameLevel(vf:GetFrameLevel() + 16)

    local settingsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    settingsBtn:SetSize(120, 20)
    settingsBtn:SetPoint("CENTER", f, "CENTER", 0, 0)
    settingsBtn:SetText("Open Settings")
    settingsBtn:SetScript("OnClick", function()
        if VP.OpenSettings then
            VP:OpenSettings()
        end
    end)

    f.settingsBtn = settingsBtn

    settingsPanel = f
    return f
end

-------------------------------------------------------------------------------
-- Refresh / Hide
-------------------------------------------------------------------------------
local function RefreshOverlay()
    if not WeeklyRewardsFrame or not WeeklyRewardsFrame:IsShown() then return end
    if not EnsurePanels() then return end

    local dE, dT = BuildDungeonLayout()
    PopulatePanel(panels[TYPE_MYTHICPLUS], dE, dT)

    local rE, rT, rOverflow = BuildRaidLayout()
    PopulatePanel(panels[TYPE_RAID], rE, rT)
    SetPanelOverflow(panels[TYPE_RAID], rOverflow)

    local wE, wT = BuildWorldLayout()
    PopulatePanel(panels[TYPE_WORLD], wE, wT)

    PositionPanels()
    for _, p in pairs(panels) do p:Show() end

    -- Position delve info panel to the left of the World/Delves panel
    local ip = EnsureInfoPanel()
    if ip and panels[TYPE_WORLD] then
        ip:ClearAllPoints()
        ip:SetPoint("TOPRIGHT", panels[TYPE_WORLD], "TOPLEFT", -4, 0)
        ip:Show()
    end

    -- Position dungeon info panel bottom-aligned with the Dungeon panel
    local dip = EnsureDungeonInfoPanel()
    if dip and panels[TYPE_MYTHICPLUS] then
        dip:ClearAllPoints()
        dip:SetPoint("BOTTOMRIGHT", panels[TYPE_MYTHICPLUS], "BOTTOMLEFT", -4, 0)
        dip:Show()
    end

    -- Settings panel — bottom-aligned with the World/Delves panel
    local sp = EnsureSettingsPanel()
    if sp and panels[TYPE_WORLD] then
        sp:ClearAllPoints()
        -- Always anchor bottom to the delves panel bottom, offset left past info panel
        local xOff = -4
        if ip then xOff = -(ip:GetWidth() + 8) end
        sp:SetPoint("BOTTOMRIGHT", panels[TYPE_WORLD], "BOTTOMLEFT", xOff, 0)
        sp:Show()
    end
end

local function HideOverlay()
    for _, p in pairs(panels) do if p then p:Hide() end end
    if infoPanel then infoPanel:Hide() end
    if dungeonInfoPanel then dungeonInfoPanel:Hide() end
    if settingsPanel then settingsPanel:Hide() end
end

-------------------------------------------------------------------------------
-- Hook vault frame
-------------------------------------------------------------------------------
local function HookVaultFrame()
    if overlayReady then return end
    if not WeeklyRewardsFrame then return end

    EnsurePanels()

    WeeklyRewardsFrame:HookScript("OnShow", function()
        C_Timer.After(0.1, RefreshOverlay)
    end)

    WeeklyRewardsFrame:HookScript("OnHide", function()
        HideOverlay()
    end)

    overlayReady = true

    if WeeklyRewardsFrame:IsShown() then
        C_Timer.After(0.2, RefreshOverlay)
    end
end

-------------------------------------------------------------------------------
-- Loader
-------------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
loader:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "Blizzard_WeeklyRewards" then
        C_Timer.After(0.1, HookVaultFrame)
    elseif event == "PLAYER_ENTERING_WORLD" then
        if WeeklyRewardsFrame then
            C_Timer.After(0.5, HookVaultFrame)
        end
    end
end)

if WeeklyRewardsFrame then
    C_Timer.After(0.1, HookVaultFrame)
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------
function VP:RefreshOverlay()
    RefreshOverlay()
end
