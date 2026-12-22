-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Core
--  Settings, colors, fonts, experience data and the event wiring.
-------------------------------------------------------------------------------
local ADDON, M = ...
_G.EUIMinimapExpBar = M

M.MEDIA = "Interface\\AddOns\\EUI-MinimapExpBar\\Media\\"

-------------------------------------------------------------------------------
--  Defaults
-------------------------------------------------------------------------------
M.defaults = {
    version = 6,
    enabled = true,
    hideAtMax = true,
    shape = {
        ready = false,         -- the default shape has been put on the map once
        leaf = "square",       -- false | "square" | "rectangular": our two extra shapes
        corner = 2,            -- 1..4, how round the two corners are
        zoneInside = true,     -- keep EllesmereUI's zone text off our own text
        round = "auto",        -- plain square / rectangular: auto (as EllesmereUI
                               -- or ZulUI draws it), 0 = sharp, 1..4 = our size
    },
    bar = {
        thickness = 9,
        pad = 4,               -- space between the map and the bar
        cornerRound = 6,       -- bend of the bar at square corners
        border = 1.5,
        style = "gloss",       -- gloss | flat | tube | metal | neon
        roundEnds = true,
        reverse = false,
        ticks = 0,             -- 0 | 10 | 20 parts
        gapAuto = true,
        gap = 110,
        gapExtra = 0,
        detail = 2,            -- 1..3
        opacity = 100,
    },
    colors = {
        theme = "arcane",
        mode = "gradient",     -- gradient | solid | class | rainbow
        fill1  = { 0.42, 0.24, 1.00 },
        fill2  = { 0.98, 0.45, 0.95 },
        track  = { 0.075, 0.082, 0.110, 0.88 },
        border = { 0.02, 0.02, 0.035, 0.95 },
        rested = { 0.36, 0.62, 1.00, 0.45 },
        quest  = { 1.00, 0.72, 0.18, 0.80 },
        glow   = { 0.66, 0.36, 1.00 },
        head   = { 1.00, 0.90, 1.00 },
        fx     = { 1.00, 0.86, 1.00 },
        trackFx = { 0.62, 0.58, 1.00 },
        questFx = { 1.00, 0.93, 0.62 },
        restedFx = { 0.62, 0.84, 1.00 },
    },
    fx = {
        fill = "stars",         -- none | twinkle | flow | energy | plasma | stripes | stars | waves
        fillAlpha = 35, fillSpeed = 100, fillScale = 100, fillDouble = true,
        track = "none",
        trackAlpha = 70, trackSpeed = 40,
        quest = "stripes", questAlpha = 35, questSpeed = 60,
        rested = "twinkle", restedAlpha = 90, restedSpeed = 100,
        glow = 55, breathe = true,
        head = true, headSize = 100,
        sheen = true, sheenEvery = 5,
        sparkles = 40,
        fps = 60,
    },
    text = {
        show = true, hover = false,
        size = 12, font = "auto", outline = "OUTLINE",
        decimals = 0, offset = 0,
        quest = true, rested = true, zero = false,
        color      = { 0.95, 0.96, 0.98 },
        colorQuest = { 1.00, 0.80, 0.25 },
        colorRest  = { 0.45, 0.72, 1.00 },
        tooltip = true,
    },
    bubble = {
        show = true, style = "speech",       -- speech | pill | text
        scale = 100, time = 100, countUp = true,
        percent = true, icon = true, chip = true,
        gameTextTime = 4.2, gameText = "show",                  -- the game's own XP text: show | brief | always
        pos = false,                         -- set by Unlock Mode
        bg     = { 0.075, 0.082, 0.110, 0.92 },
        border = { 0.66, 0.42, 1.00, 0.85 },
        text   = { 1.00, 1.00, 1.00 },
        sub    = { 0.72, 0.76, 0.86 },
    },
    orbs = {
        show = true, style = "orb",          -- orb | bubble | star | crystal | flame
        min = 4, max = 14, size = 16,
        speed = 100, path = "arc",           -- arc | swirl | direct
        trail = 18, glow = 70, impact = 100,
        questColor = true,
        color1 = { 0.62, 0.36, 1.00 },
        color2 = { 1.00, 0.52, 0.94 },
    },
    level = { show = true, banner = true, burst = 100, color = { 1.00, 0.84, 0.36 } },
    queue = { combine = true, afterCombat = true, catchUp = true, max = 12, fill = 100 },
    sound = { on = true, style = "chime", pop = true, cast = true, channel = "SFX" },
}

local function Fill(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            Fill(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = Copy(v) end
    return o
end
M.Copy = Copy

-- Before the saved settings arrive (and in the options search pass) the
-- defaults answer, so nothing ever reads a nil table.
M.db = Copy(M.defaults)

function M.ResetSection(...)
    for i = 1, select("#", ...) do
        local k = select(i, ...)
        M.db[k] = Copy(M.defaults[k])
    end
end

-- Everything back to how the addon comes, the shape included.
function M.ResetAll()
    M.GameText.Restore()                       -- needs the saved text size
    local db = M.db
    wipe(db)                                   -- same table: it is the saved one
    Fill(M.defaults, db)
    db.shape.ready = true
    M.Bar.SetPreview(false)
    M.Gain.PlaceHost()
    M.Shape.Default()
    M.Refresh()
end

-------------------------------------------------------------------------------
--  Color themes
-------------------------------------------------------------------------------
-- fill start, fill end, glow, orb 1, orb 2, bubble border
M.THEMES = {
    arcane = { "Arcane", { .42, .24, 1 }, { .98, .45, .95 }, { .66, .36, 1 } },
    mint   = { "Mint", { .05, .62, .58 }, { .45, 1, .80 }, { .20, .90, .72 } },
    frost  = { "Frost", { .10, .36, .95 }, { .55, .95, 1 }, { .30, .70, 1 } },
    ember  = { "Ember", { .88, .14, .08 }, { 1, .78, .22 }, { 1, .42, .12 } },
    nature = { "Nature", { .12, .55, .20 }, { .75, 1, .35 }, { .40, .92, .30 } },
    gold   = { "Gold", { .82, .46, .06 }, { 1, .92, .50 }, { 1, .74, .22 } },
    fel    = { "Fel", { .15, .50, .05 }, { .78, 1, .10 }, { .50, 1, .10 } },
    candy  = { "Candy", { 1, .32, .58 }, { .55, .80, 1 }, { 1, .52, .80 } },
    class  = { "Class Color" },
}
M.THEME_ORDER = { "arcane", "mint", "frost", "ember", "nature", "gold", "fel", "candy", "class" }

local function ClassRGB()
    local _, class = UnitClass("player")
    local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end
M.ClassRGB = ClassRGB

local function Light(c, k) return { c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k } end

function M.ApplyTheme(key)
    local t = M.THEMES[key]
    if not t then return end
    local a, b, g = t[2], t[3], t[4]
    if key == "class" then
        local r, gg, bb = ClassRGB()
        a, b, g = { r * .55, gg * .55, bb * .55 }, { r, gg, bb }, { r, gg, bb }
    end
    local db = M.db
    db.colors.theme = key
    if db.colors.mode == "class" or db.colors.mode == "rainbow" then db.colors.mode = "gradient" end
    db.colors.fill1, db.colors.fill2, db.colors.glow = Copy(a), Copy(b), Copy(g)
    db.colors.head = Light(b, .75)
    db.colors.fx = Light(b, .65)
    db.colors.trackFx = Light(g, .15)
    db.orbs.color1, db.orbs.color2 = Copy(g), Copy(b)
    db.bubble.border = { g[1], g[2], g[3], db.bubble.border[4] or .85 }
end

function M.HSV(h, s, v)
    local i = math.floor(h * 6) % 6
    local f = h * 6 - math.floor(h * 6)
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
    return v, p, q
end

-------------------------------------------------------------------------------
--  Fonts
-------------------------------------------------------------------------------
local function LSM() return LibStub and LibStub("LibSharedMedia-3.0", true) end
M.LSM = LSM

-- "auto": the ZulUI font when ZulUI is installed, else the EllesmereUI font.
function M.FontPath()
    local want, lsm = M.db.text.font, LSM()
    if want ~= "auto" and lsm and lsm:IsValid("font", want) then
        return lsm:Fetch("font", want, true) or STANDARD_TEXT_FONT
    end
    if lsm and lsm:IsValid("font", "ZulUI Adventor Heavy") then
        return lsm:Fetch("font", "ZulUI Adventor Heavy", true) or STANDARD_TEXT_FONT
    end
    if EllesmereUI and EllesmereUI.GetFontPath then
        local ok, p = pcall(EllesmereUI.GetFontPath)
        if ok and p then return p end
    end
    return STANDARD_TEXT_FONT
end

function M.SetFont(fs, size, outline)
    if not fs:SetFont(M.FontPath(), size, outline or "") then
        fs:SetFont(STANDARD_TEXT_FONT, size, outline or "")
    end
    fs:SetShadowColor(0, 0, 0, .8)
    fs:SetShadowOffset(1, -1)
end

function M.Comma(n)
    n = math.floor((n or 0) + .5)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

function M.Print(msg) print("|cffb06cffMinimap Exp Bar|r: " .. msg) end

-- name: pop (the bubble appears), cast (the orbs burst out), ding1..ding8
-- (an orb lands), level
function M.Sound(name)
    local s = M.db.sound
    if not s.on then return end
    if s[name] == false then return end            -- pop or cast turned off
    if s.style ~= "chime" or name == "pop" or name == "cast" then
        name = s.style .. "_" .. name
    elseif name == "level" then
        name = "levelup"                           -- the first set has plain names
    end
    pcall(PlaySoundFile, M.MEDIA .. name .. ".ogg", s.channel)
end

-- A short taste of the chosen sounds, for the settings.
local tasting = 0
function M.TasteSound()
    tasting = tasting + 1
    local mine = tasting
    local function At(t, name) C_Timer.After(t, function() if mine == tasting then M.Sound(name) end end) end
    M.Sound("pop")
    At(.46, "cast")
    for i = 1, 8 do At(1.0 + i * .09, "ding" .. i) end
    At(2.4, "level")
end

-------------------------------------------------------------------------------
--  Experience data
-------------------------------------------------------------------------------
local XP = { x = 0, max = 1, level = 1, rested = 0, quest = 0, questN = 0, gained = 0, t0 = 0 }
M.XP = XP

-- A number the game lets addons read, else nil.
local function Num(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return tonumber(v)
end

local eventLevel        -- PLAYER_LEVEL_UP names the new level before UnitLevel does
local function Read()
    local x, max, level = Num(UnitXP("player")), Num(UnitXPMax("player")), Num(UnitLevel("player"))
    if not (x and max and level) then return nil end
    if eventLevel and eventLevel > level then level = eventLevel end
    return x, max, level
end

function XP.IsMax()
    if IsXPUserDisabled and IsXPUserDisabled() then return true end
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel())
        or (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion())
    if cap and cap > 0 and (Num(UnitLevel("player")) or 1) >= cap then return true end
    local max = Num(UnitXPMax("player"))
    return max == 0
end

-- One number for level and progress: 23.40 is level 23 at 40%.
function XP.Total() return XP.level + math.min(1, XP.x / XP.max) * .999999 end

function XP.ReadRested()
    XP.rested = Num(GetXPExhaustion and GetXPExhaustion()) or 0
end

-- The experience of every finished quest that is still in the log.
local asked = {}
function XP.ReadQuests()
    local n, total = 0, 0
    local Q = C_QuestLog
    if Q and Q.GetNumQuestLogEntries and Q.GetInfo then
        for i = 1, Q.GetNumQuestLogEntries() or 0 do
            local info = Q.GetInfo(i)
            local id = info and not info.isHeader and info.questID
            if id and id > 0 and ((Q.ReadyForTurnIn and Q.ReadyForTurnIn(id)) or (Q.IsComplete and Q.IsComplete(id))) then
                n = n + 1
                local xp = Num(GetQuestLogRewardXP and GetQuestLogRewardXP(id)) or 0
                total = total + xp
                -- the reward can be unknown until the game has loaded the quest
                if xp == 0 and not asked[id] and Q.RequestLoadQuestByID then
                    asked[id] = true
                    pcall(Q.RequestLoadQuestByID, id)
                end
            end
        end
    end
    XP.questN, XP.quest = n, total
end

-------------------------------------------------------------------------------
--  Events
-------------------------------------------------------------------------------
local questTurnIn = 0
local gainPending, questPending, synced = false, false, false

-- Experience, level and the quest reward arrive as separate events a moment
-- apart: read them together once they have settled.
local function CommitGain()
    gainPending = false
    local x, max, level = Read()
    if not x or max <= 0 then return end
    if not synced then
        XP.x, XP.max, XP.level, synced = x, max, level, true
        M.Gain.Snap()
        return
    end
    local ox, omax, olevel = XP.x, XP.max, XP.level
    if level == olevel and x < ox then level = olevel + 1 end    -- UnitLevel still behind
    local gain
    if level > olevel then gain = (omax - ox) + x else gain = x - ox end
    local from = XP.Total()
    XP.x, XP.max, XP.level = x, max, level
    if gain <= 0 or level < olevel then
        M.Gain.Snap()
        return
    end
    XP.gained = XP.gained + gain
    local quest = GetTime() - questTurnIn < 1.5
    if quest then questTurnIn = 0 end
    M.Gain.Push(gain, from, XP.Total(), quest, (level > olevel and gain / omax) or gain / max)
end

local function QuestsSoon()
    if questPending then return end
    questPending = true
    C_Timer.After(.4, function()
        questPending = false
        XP.ReadQuests()
        M.Bar.Dirty()
    end)
end

function M.Refresh()
    if not M.ready then return end
    M.Shape.FirstTime()
    M.Shape.ZoneText()
    M.Shape.Sync()
    M.Bar.Restyle()
    M.Gain.Restyle()
    M.GameText.Apply()
end

local f = CreateFrame("Frame")
M.events = f
local on = {}
function on.ADDON_LOADED(name)
    if name ~= ADDON then return end
    if type(EUIMinimapExpBarDB) ~= "table" then EUIMinimapExpBarDB = {} end
    -- 1.1: weaker fill effect, clearer background effect. Every default is
    -- stored, so values that were never touched are moved along here.
    local old = EUIMinimapExpBarDB
    local used = next(old) ~= nil
    if old.fx and (old.version or 1) < 2 then
        if old.fx.fillAlpha == 60 then old.fx.fillAlpha = 35 end
        if old.fx.trackAlpha == 30 then old.fx.trackAlpha = 70 end
    end
    -- 1.2: sounds are on by default
    if old.sound and (old.version or 1) < 3 then old.sound.on = true end
    -- 1.4.1: the game's own XP text is left alone unless you hide it
    if old.bubble and (old.version or 1) < 4 and old.bubble.gameText == "brief" then old.bubble.gameText = "show" end
    -- 1.8: the twinkling stars are the rested effect, unless you chose another
    if old.fx and (old.version or 1) < 5 and old.fx.rested == "flow" then
        old.fx.rested, old.fx.restedAlpha, old.fx.restedSpeed = "twinkle", 90, 100
    end
    -- 1.8.1: starfield in the fill, nothing in the empty part, unless changed
    if old.fx and (old.version or 1) < 6 then
        if old.fx.fill == "flow" then old.fx.fill = "stars" end
        if old.fx.track == "stars" then old.fx.track = "none" end
    end
    old.version = 6
    -- someone who already used the addon keeps the shape they have
    if used then old.shape = old.shape or { leaf = false }; old.shape.ready = true end
    M.db = Fill(M.defaults, EUIMinimapExpBarDB)
    f:UnregisterEvent("ADDON_LOADED")
end
function on.PLAYER_LOGIN()
    XP.t0 = GetTime()
    M.Shape.Init()
    M.Bar.Init()
    M.Gain.Init()
    M.GameText.Restore()
    M.ready = true
end
function on.PLAYER_ENTERING_WORLD()
    XP.ReadRested()
    if not gainPending then
        gainPending = true
        C_Timer.After(.15, CommitGain)
    end
    QuestsSoon()
    M.Refresh()
    -- EllesmereUI and ZulUI finish placing the map a little later
    C_Timer.After(1, M.Refresh)
    C_Timer.After(3, M.Refresh)
end
function on.PLAYER_XP_UPDATE(unit)
    if unit and unit ~= "player" then return end
    XP.ReadRested()
    if synced then M.GameText.Hide() end
    if gainPending then return end
    gainPending = true
    C_Timer.After(.15, CommitGain)
end
-- whichever of these comes first; only the moment matters, never the message
function on.CHAT_MSG_COMBAT_XP_GAIN() M.GameText.Hide() end
function on.PLAYER_LOGOUT() M.GameText.Restore() end
function on.PLAYER_LEVEL_UP(level)
    eventLevel = Num(level)
    on.PLAYER_XP_UPDATE("player")
    M.Bar.Dirty()
end
function on.UPDATE_EXHAUSTION() XP.ReadRested(); M.Bar.Dirty() end
function on.QUEST_TURNED_IN() M.GameText.Hide(); questTurnIn = GetTime(); QuestsSoon() end
on.QUEST_LOG_UPDATE = QuestsSoon
on.QUEST_DATA_LOAD_RESULT = QuestsSoon
function on.PLAYER_REGEN_ENABLED() M.Shape.AfterCombat() end
on.UI_SCALE_CHANGED = function() M.Refresh() end
on.DISPLAY_SIZE_CHANGED = on.UI_SCALE_CHANGED
for ev in pairs(on) do pcall(f.RegisterEvent, f, ev) end
f:SetScript("OnEvent", function(_, ev, ...) on[ev](...) end)

SLASH_EUIMINIMAPEXPBAR1 = "/expbar"
SLASH_EUIMINIMAPEXPBAR2 = "/euixp"
SlashCmdList.EUIMINIMAPEXPBAR = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "test" or msg == "kill" then M.Gain.Demo("kill")
    elseif msg == "quest" then M.Gain.Demo("quest")
    elseif msg == "level" then M.Gain.Demo("level")
    elseif msg == "2" or msg == "double" then M.Gain.Demo("double")
    elseif msg == "6" or msg == "queue" then M.Gain.Demo("queue")
    elseif EllesmereUI and EllesmereUI.OpenPlugin then EllesmereUI.OpenPlugin(ADDON)
    end
end
