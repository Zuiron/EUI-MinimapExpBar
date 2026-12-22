-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - GameText
--  The purple "XP: 176" is drawn by the game itself and has no switch of its
--  own. The only thing that hides it is the size of all floating world text,
--  damage numbers included. It is left alone by default; Hide Briefly changes
--  that size only while the XP text is up, then puts it back.
-------------------------------------------------------------------------------
local _, M = ...
local T = {}
M.GameText = T

local CVARS = { "WorldTextScale_v2", "WorldTextScale" }
local HIDDEN = 1000        -- far too large to be drawn; a tiny size stays readable

local token, locked = 0, false

local function Get(cv)
    local ok, v = pcall((C_CVar and C_CVar.GetCVar) or GetCVar, cv)
    return ok and tonumber(v) or nil
end
local function Set(cv, v)
    pcall((C_CVar and C_CVar.SetCVar) or SetCVar, cv, tostring(v))
    return Get(cv) == v
end

local function Mode()
    local db = M.db
    if not (db.enabled and db.bubble.show) then return "show" end
    return db.bubble.gameText
end

-- The player's own size is kept in the saved settings, so it comes back even
-- after a crash in the middle.
local function HideNow()
    local db = M.db
    for _, cv in ipairs(CVARS) do
        local v = Get(cv)
        if v and v < HIDDEN then
            db.textSize = type(db.textSize) == "table" and db.textSize or {}
            db.textSize[cv] = v
            -- some game versions refuse this in combat: then stop asking there
            if not Set(cv, HIDDEN) and InCombatLockdown() then locked = true end
        end
    end
end

function T.Restore()
    token = token + 1
    for _, cv in ipairs(CVARS) do
        local v = Get(cv)
        -- a size changed by hand in the meantime is left alone
        if v and v >= HIDDEN then
            local saved = type(M.db.textSize) == "table" and M.db.textSize[cv] or 1
            Set(cv, saved)
        end
    end
end

function T.Hide()
    if Mode() ~= "brief" or (locked and InCombatLockdown()) then return end
    HideNow()
    token = token + 1
    local mine = token
    C_Timer.After(M.db.bubble.gameTextTime, function() if mine == token then T.Restore() end end)
end

function T.Apply()
    if InCombatLockdown() then return end
    if Mode() == "always" then
        token = token + 1
        HideNow()
    elseif T.was == "always" or Mode() == "show" then
        T.Restore()
    end
    T.was = Mode()
end
