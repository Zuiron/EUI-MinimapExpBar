-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Shape
--  Reads and changes the EllesmereUI minimap shape, and adds two of our own:
--  the square and the rectangular map with a rounded top left and bottom
--  right corner. EllesmereUI keeps drawing its square / rectangular map; we
--  only put our mask and outline on it.
-------------------------------------------------------------------------------
local _, M = ...
local S = {}
M.Shape = S

S.LABELS = {
    square = "Square", rectangular = "Rectangular", circle = "Circle", textured_circle = "Textured Circle",
    leaf_square = "Square, Two Rounded Corners", leaf_rectangular = "Rectangular, Two Rounded Corners",
}
S.ORDER = { "square", "rectangular", "circle", "textured_circle", "leaf_square", "leaf_rectangular" }

local CORNER = { .12, .20, .30, .42 }      -- the masks' corner radius, part of the shorter side
local ZUL_ROUND = 36 / 256                 -- the corner ZulUI gives a square map

local busy, ownOn, waiting = false, false, false
local lastMask, prevShapeFn

local function NS()
    local all = EllesmereUI and EllesmereUI._ModuleNS
    return all and all.EllesmereUIMinimap
end

-- EllesmereUI's saved minimap settings (nil while its minimap is off)
local function Settings()
    local db = _G._EMM_DB
    return db and db.profile and db.profile.minimap
end

local function Ask(name)
    local ns = NS()
    if ns and type(ns[name]) == "function" then
        local ok, v = pcall(ns[name])
        if ok then return v end
    end
end

-- The shape the map really has now.
local function Base()
    if Settings() then
        return Ask("MinimapShape") or Settings().shape or "square"
    end
    if GetMinimapShape and GetMinimapShape() ~= "ROUND" then return "square" end
    return "circle"
end

-- Blizzard, Classic and Forever looks draw their own fixed map.
local function FixedLook() return Ask("MinimapBlizz") or Ask("MinimapFvSquare") or false end

function S.Available() return Settings() ~= nil end

local function LeafActive()
    local leaf = M.db.shape.leaf
    return leaf and M.db.enabled and Settings() and not FixedLook() and Base() == leaf and leaf or false
end

-- The corners we draw ourselves: kind ("leaf" two corners, "round" all four),
-- the base shape and the size. Nil while the map is left as it comes.
local function Own()
    local leaf = LeafActive()
    if leaf then return "leaf", leaf, M.db.shape.corner end
    local n = M.db.shape.round
    if n == "auto" or not (M.db.enabled and Settings()) or FixedLook() then return nil end
    local base = Base()
    if base == "square" or base == "rectangular" then return "round", base, n end
end

-- True when EllesmereUI's square outline cannot follow the corners.
function S.OwnBorder()
    local _, _, n = Own()
    return n ~= nil and n > 0
end

function S.Get()
    local leaf = LeafActive()
    return leaf and ("leaf_" .. leaf) or Base()
end

local function Border()      -- EllesmereUI's own outline frame of the square map
    local ns = NS()
    local I = ns and rawget(ns, "_internals")
    local get = I and rawget(I, "GetFFD")
    if not get then return nil end
    local ok, d = pcall(get, Minimap)
    return ok and d and d.borderHost or nil
end

function S.BorderStyle()
    local m = Settings()
    if not m then return 1, 0, 0, 0, 1 end
    local ns = NS()
    local I = ns and rawget(ns, "_internals")
    local get = I and rawget(I, "GetBorderStyleColor")
    local r, g, b, a = 0, 0, 0, 1
    if get then
        local ok, r2, g2, b2, a2 = pcall(get, m)
        if ok and r2 then r, g, b, a = r2, g2, b2, a2 or 1 end
    end
    return m.borderSize or 1, r, g, b, a
end

-- Button libraries ask this global which corners are round. They only know a
-- fixed list of names, and this one is on it.
local function LeafShape() return "CORNER-TOPLEFT" end


-- Several addons write the map's mask: gathering addons put back the one they
-- remembered from before a scan, others force a square one. When that happens
-- after a shape change, the map shows the old shape inside the new border. So
-- the mask of the chosen shape is kept, against any other shape's mask. A mask
-- that belongs to no shape (a farming HUD) is never touched.
local SQUARE, ROUND = "130937", "186178"
local RECT = "Interface\\AddOns\\EllesmereUIMinimap\\Media\\minimap_rectangular-crop-mask.tga"

local function Name(tex)
    if tex == nil or (issecretvalue and issecretvalue(tex)) then return "" end
    tex = tostring(tex):lower():gsub("/", "\\")
    if tex:find("chatframebackground", 1, true) then return SQUARE end
    if tex:find("minimapmask", 1, true) then return ROUND end
    return tex
end

local SHAPE_MASKS = { "minimap_round", "minimap_rectangular", "minimap-crop-", "eui-minimapexpbar" }
local function IsShapeMask(name)
    if name == SQUARE or name == ROUND then return true end
    for _, part in ipairs(SHAPE_MASKS) do
        if name:find(part, 1, true) then return true end
    end
    return false
end

-- The mask the chosen shape needs; nil when it is not ours to decide.
local function WantedMask()
    local m = Settings()
    if not (m and M.db.enabled) or FixedLook() then return nil end
    local kind, base, n = Own()
    if kind and n > 0 then
        return M.MEDIA .. (kind == "leaf" and "mask_" or "round_") .. (base == "square" and "sq" or "rc") .. n
    end
    local shape = Base()
    if shape == "circle" or shape == "textured_circle" then return 186178 end
    if shape == "rectangular" then return RECT end
    if shape == "square" then
        -- ZulUI's soft corners belong to the square map
        if not kind and Name(lastMask):find("minimap_round", 1, true) then return lastMask end
        return 130937
    end
end

local function KeepMask(force)
    local want = WantedMask()
    if not want then return end
    if not force and Name(lastMask) == Name(want) then return end
    if lastMask ~= nil and not IsShapeMask(Name(lastMask)) then return end
    -- a map another addon has resized is in use by it
    local size = Settings().mapSize or 140
    if math.abs((Minimap:GetWidth() or size) - size) > 1 then return end
    busy = true
    Minimap:SetMaskTexture(want)
    -- once more past the hooks: one of them may have answered with its own mask
    local mt = getmetatable(Minimap)
    local api = mt and type(mt.__index) == "table" and mt.__index.SetMaskTexture
    if api then api(Minimap, want) end
    busy = false
    lastMask = want
end

local function RefreshZul()
    if ZulUI and ZulUI.MiniRound and ZulUI.MiniRound.Refresh then
        pcall(ZulUI.MiniRound.Refresh, ZulUI.MiniRound)
    end
end

-- With round corners, the small dark boxes on the map (zone, clock, buttons)
-- are rounded too, as ZulUI does on its own rounded map.
local boxes = setmetatable({}, { __mode = "k" })
local function RoundBoxes(on)
    local round = EllesmereUI and EllesmereUI.RoundCorners
    if not round then return end
    if not on then
        for f in pairs(boxes) do pcall(round, f, 0, { roots = { f } }) end
        wipe(boxes)
        return
    end
    local function Walk(f, depth)
        for _, c in ipairs({ f:GetChildren() }) do
            if c ~= M.Bar.frame and not (c.IsForbidden and c:IsForbidden()) then
                local ok, bd = pcall(function() return c.GetBackdrop and c:GetBackdrop() end)
                if ok and type(bd) == "table" and Name(bd.bgFile) == SQUARE then
                    local w, h = c:GetSize()
                    if w and h and w >= 4 and h >= 4 then
                        local r = math.min(16, math.floor((math.min(w, h) - 1) / 2))
                        if boxes[c] ~= r and pcall(round, c, r, { roots = { c } }) then boxes[c] = r end
                    end
                end
                if depth < 3 then Walk(c, depth + 1) end
            end
        end
    end
    pcall(Walk, Minimap, 1)
end

local function HostAlpha()
    local host = Border()
    if not host then return end
    local want = S.OwnBorder() and 0 or 1
    if host:GetAlpha() ~= want then host:SetAlpha(want) end
end

function S.Sync()
    if not Minimap then return end
    local m = Settings()
    -- the shape was changed on EllesmereUI's own page: that choice wins
    if m and M.db.shape.leaf and m.shape ~= M.db.shape.leaf then M.db.shape.leaf = false end
    if Own() then
        local first = not ownOn
        ownOn = true
        if GetMinimapShape ~= LeafShape then
            prevShapeFn = GetMinimapShape
            GetMinimapShape = LeafShape
        end
        if first then RefreshZul() end       -- it stands down for this shape name
        KeepMask()
        HostAlpha()
        RoundBoxes(S.OwnBorder())
    elseif ownOn then
        if InCombatLockdown() then waiting = true; return end
        ownOn = false
        RoundBoxes(false)
        if GetMinimapShape == LeafShape then GetMinimapShape = prevShapeFn end
        if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end
        local host = Border()
        if host then host:SetAlpha(1) end
        RefreshZul()
        KeepMask()
    else
        KeepMask()
    end
end

-- Picks a shape, in EllesmereUI's settings too.
function S.Set(key)
    local m = Settings()
    if not m or not S.LABELS[key] then return end
    local leaf = key:match("^leaf_(.+)$")
    local function Write()
        m.shape = leaf or key
        M.db.shape.leaf = leaf or false
    end
    if FixedLook() then
        EllesmereUI:ShowConfirmPopup({
            title = "Reload Required",
            message = "The minimap uses a Blizzard, Classic or Forever look, which has a fixed shape. Switch it to the EllesmereUI look and use this shape?",
            confirmText = "Switch and Reload", cancelText = "Cancel", reload = true,
            onConfirm = function()
                m.useBlizzardStyle, m.useClassicStyle = false, false
                Write()
            end,
        })
        return
    end
    Write()
    if InCombatLockdown() then waiting = true end
    if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end
    RefreshZul()          -- its soft corners are only for the square map
    M.Refresh()
    -- and check again once every other addon has had its turn
    for _, t in ipairs({ .3, 1, 2.5 }) do
        C_Timer.After(t, function()
            if S.Get() == key then KeepMask(true); M.Refresh() end
        end)
    end
end

-- The shape the addon comes with: square with two rounded corners.
function S.Default()
    M.db.shape.corner, M.db.shape.round = M.defaults.shape.corner, M.defaults.shape.round
    if FixedLook() then M.db.shape.leaf = false; return end
    S.Set("leaf_" .. M.defaults.shape.leaf)
end

-- Once, on the first login with the addon.
function S.FirstTime()
    if M.db.shape.ready or not M.db.enabled or not Settings() or InCombatLockdown() then return end
    M.db.shape.ready = true
    S.Default()
end

-- EllesmereUI's zone text can sit on the lower edge of the map, right where our
-- own text is. Keep it inside the map, at the bottom. A hidden one stays hidden.
function S.ZoneText()
    local m = Settings()
    if not m or not (M.db.enabled and M.db.shape.zoneInside) or FixedLook() then return end
    local mode = m.locationMode
    if mode == nil or mode == "none" then return end
    if mode == "inside" and (m.locationPosition or "bottom") == "bottom" then return end
    if InCombatLockdown() then waiting = true; return end
    m.locationMode, m.locationPosition = "inside", "bottom"
    if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end
end

-- One setting for the player; two stored values, because the plain shapes can
-- also be sharp or left alone.
function S.GetCorner()
    if LeafActive() then return M.db.shape.corner end
    return M.db.shape.round
end
function S.SetCorner(v)
    if LeafActive() then
        if type(v) == "number" and v > 0 then M.db.shape.corner = v end
    else
        M.db.shape.round = v
    end
    M.Refresh()
end

function S.AfterCombat()
    if waiting then
        waiting = false
        if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end
        M.Refresh()
    end
end

-- The outline of the visible map: half width, half height, then the corner
-- radii (top left, top right, bottom right, bottom left); circle = true for a
-- round one.
function S.Outline()
    local w, h = Minimap:GetSize()
    if not w or w < 10 then w, h = 140, 140 end
    local shape = S.Get()
    if shape == "circle" or shape == "textured_circle" then return w / 2, w / 2, 0, 0, 0, 0, true end
    local _, _, top, bottom = Minimap:GetHitRectInsets()
    h = h - (top or 0) - (bottom or 0)
    local r = 0
    if shape == "leaf_square" or shape == "leaf_rectangular" then
        r = CORNER[M.db.shape.corner] * math.min(w, h)
        return w / 2, h / 2, r, 0, r, 0, false
    end
    local _, _, n = Own()
    if n then
        r = n > 0 and CORNER[n] * math.min(w, h) or 0
        return w / 2, h / 2, r, r, r, r, false
    end
    if type(lastMask) == "string" and lastMask:lower():find("minimap_round", 1, true) then r = w * ZUL_ROUND end
    return w / 2, h / 2, r, r, r, r, false
end

local soon
local function Soon()
    if soon then return end
    soon = true
    C_Timer.After(0, function()
        soon = false
        M.Refresh()
    end)
end

function S.Init()
    if not Minimap then return end
    -- EllesmereUI puts its own mask back on every pass over the map
    hooksecurefunc(Minimap, "SetMaskTexture", function(_, tex)
        if busy then return end
        local same = lastMask == tex
        lastMask = tex
        if not M.ready then return end
        KeepMask()
        if not same or ownOn then Soon() end
    end)
    Minimap:HookScript("OnSizeChanged", Soon)
    -- other addons can bring the square outline back without touching the mask
    C_Timer.NewTicker(1, function()
        KeepMask()
        S.ZoneText()
        if not ownOn then return end
        HostAlpha()
        RoundBoxes(S.OwnBorder())
    end)
end
