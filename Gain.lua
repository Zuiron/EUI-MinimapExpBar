-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Gain
--  What happens when you earn experience: a bubble by your character shows
--  the amount, orbs burst out of it, fly to the bar and fill it as they land.
--  Gains wait their turn in a queue, so no animation is ever cut short.
-------------------------------------------------------------------------------
local _, M = ...
local G = {}
M.Gain = G

local floor, min, max = math.floor, math.min, math.max
local sin, cos, pi, random, exp = math.sin, math.cos, math.pi, math.random, math.exp
local MEDIA = M.MEDIA

local canvas, host, bub, driver, particles
local target, shown, hold = nil, nil, 0      -- level + progress, see XP.Total
local list, cur = {}, nil
local orbs, freeOrbs = {}, {}

local function Clamp(v) return max(0, min(1, v)) end
local function BackOut(t) t = t - 1; return 1 + 2.4 * t * t * t + 1.4 * t * t end
local function Mix(a, b, t) return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t end

-------------------------------------------------------------------------------
--  Bubble
-------------------------------------------------------------------------------
-- A rounded box in nine pieces, so the corners keep their shape.
local function NineSlice(parent, layer, sub, file, frac, corner, out)
    local x, t = { 0, frac, 1 - frac, 1 }, {}
    for row = 1, 3 do
        for col = 1, 3 do
            local tex = parent:CreateTexture(nil, layer, nil, sub)
            tex:SetTexture(MEDIA .. file)
            tex:SetTexCoord(x[col], x[col + 1], x[row], x[row + 1])
            t[#t + 1] = tex
        end
    end
    local function At(i, w, h, p, px, py) t[i]:SetSize(w, h); t[i]:SetPoint(p, parent, p, px, py) end
    At(1, corner, corner, "TOPLEFT", -out, out); At(3, corner, corner, "TOPRIGHT", out, out)
    At(7, corner, corner, "BOTTOMLEFT", -out, -out); At(9, corner, corner, "BOTTOMRIGHT", out, -out)
    local function Span(i, a, ap, b, bp) t[i]:SetPoint("TOPLEFT", t[a], ap); t[i]:SetPoint("BOTTOMRIGHT", t[b], bp) end
    Span(2, 1, "TOPRIGHT", 3, "BOTTOMLEFT"); Span(8, 7, "TOPRIGHT", 9, "BOTTOMLEFT")
    Span(4, 1, "BOTTOMLEFT", 7, "TOPRIGHT"); Span(6, 3, "BOTTOMLEFT", 9, "TOPRIGHT")
    Span(5, 1, "BOTTOMRIGHT", 9, "TOPLEFT")
    return function(r, g, b, a)
        for i = 1, 9 do t[i]:SetVertexColor(r, g, b, a) end
    end, t
end

local function BuildBubble()
    host = CreateFrame("Frame", "EUIMinimapExpBarBubble", UIParent)
    host:SetFrameStrata("HIGH")
    host:SetSize(150, 44)
    host:EnableMouse(false)
    bub = CreateFrame("Frame", nil, host)
    bub:SetPoint("CENTER")
    bub:SetSize(150, 40)
    bub:Hide()
    bub.shadow, bub.shadowT = NineSlice(bub, "BACKGROUND", -8, "panel_shadow", .375, 30, 20)
    bub.tail = bub:CreateTexture(nil, "BACKGROUND", nil, 2)
    bub.tail:SetTexture(MEDIA .. "tail"); bub.tail:SetSize(15, 12)
    bub.tail:SetPoint("TOP", bub, "BOTTOM", 0, 1.5)
    bub.tailB = bub:CreateTexture(nil, "BACKGROUND", nil, 1)
    bub.tailB:SetTexture(MEDIA .. "tail"); bub.tailB:SetSize(19, 15)
    bub.tailB:SetPoint("TOP", bub, "BOTTOM", 0, 1.5)
    bub.bg, bub.bgT = NineSlice(bub, "BACKGROUND", 3, "panel", .25, 15, 0)
    bub.border, bub.borderT = NineSlice(bub, "BORDER", 1, "panel_border", .25, 15, 0)

    local ic = CreateFrame("Frame", nil, bub)
    ic:SetSize(26, 26); ic:SetPoint("LEFT", 9, 0)
    bub.icon = ic
    ic.glow = ic:CreateTexture(nil, "BACKGROUND"); ic.glow:SetTexture(MEDIA .. "glow"); ic.glow:SetBlendMode("ADD")
    ic.glow:SetPoint("CENTER")
    ic.body = ic:CreateTexture(nil, "ARTWORK"); ic.body:SetPoint("CENTER")
    ic.hi = ic:CreateTexture(nil, "OVERLAY"); ic.hi:SetPoint("CENTER"); ic.hi:SetBlendMode("ADD")

    bub.main = bub:CreateFontString(nil, "OVERLAY")
    bub.sub = bub:CreateFontString(nil, "OVERLAY")
    bub.chip = bub:CreateFontString(nil, "OVERLAY")
    bub.chip:SetPoint("LEFT", bub, "RIGHT", 6, 0)
end

local function PlaceHost()
    if not host then return end
    local p = M.db.bubble.pos
    host:ClearAllPoints()
    if type(p) == "table" and p.point then
        host:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        host:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
    end
end
G.PlaceHost = PlaceHost
function G.Host() return host end

local Bubble = { on = false }

-- o: main (text) or gain (number), sub, colors c1 c2, time on screen, big
function Bubble.Pop(o)
    local db = M.db.bubble
    Bubble.on, Bubble.o, Bubble.age, Bubble.leave = true, o, 0, nil
    local text = db.style == "text"
    M.SetFont(bub.main, o.big and 20 or 17, "OUTLINE")
    M.SetFont(bub.sub, 10, "OUTLINE")
    M.SetFont(bub.chip, 17, "OUTLINE")
    bub.main:SetTextColor(o.tint and o.tint[1] or db.text[1], o.tint and o.tint[2] or db.text[2], o.tint and o.tint[3] or db.text[3])
    bub.sub:SetTextColor(db.sub[1], db.sub[2], db.sub[3])
    bub.chip:SetTextColor(Mix(o.c2, { 1, 1, 1 }, .35))
    bub.main:SetText(o.main or ("+" .. M.Comma(o.gain) .. " XP"))
    bub.sub:SetText(o.sub or "")
    local hasSub, icon = (o.sub or "") ~= "", db.icon and not o.noIcon
    local left = icon and 41 or 15
    local w = left + max(bub.main:GetStringWidth(), bub.sub:GetStringWidth()) + 16
    bub:SetSize(w, hasSub and 42 or 36)
    bub.main:ClearAllPoints(); bub.sub:ClearAllPoints()
    bub.main:SetPoint("LEFT", bub, "LEFT", left, hasSub and 6 or 0)
    bub.sub:SetPoint("TOPLEFT", bub.main, "BOTTOMLEFT", 1, -1)
    bub.icon:SetShown(icon)
    if icon then
        local st = M.db.orbs.style
        bub.icon.body:SetTexture(MEDIA .. "orb_" .. st); bub.icon.hi:SetTexture(MEDIA .. "hi_" .. st)
        bub.icon.body:SetVertexColor(Mix(o.c1, o.c2, .35))
        bub.icon.glow:SetVertexColor(o.c1[1], o.c1[2], o.c1[3], .8)
    end
    local bd = o.tint or db.border
    bub.bg(db.bg[1], db.bg[2], db.bg[3], text and 0 or db.bg[4])
    bub.border(bd[1], bd[2], bd[3], text and 0 or db.border[4])
    bub.shadow(0, 0, 0, text and 0 or .5)
    local tail = db.style == "speech"
    bub.tail:SetShown(tail); bub.tailB:SetShown(tail)
    bub.tail:SetVertexColor(db.bg[1], db.bg[2], db.bg[3], 1)
    bub.tailB:SetVertexColor(bd[1], bd[2], bd[3], db.border[4])
    bub:SetAlpha(0); bub:Show()
end

function Bubble.Leave() if Bubble.on and not Bubble.leave then Bubble.leave = Bubble.age end end

function Bubble.Update(dt)
    if not Bubble.on then return end
    local o, db = Bubble.o, M.db.bubble
    Bubble.age = Bubble.age + dt
    local a = Bubble.age
    local s, alpha, rise = BackOut(Clamp(a / .30)), Clamp(a / .12), 0
    if o.stay and a > o.stay then Bubble.Leave() end
    if Bubble.leave then
        local k = Clamp((a - Bubble.leave) / .28)
        s, alpha, rise = s * (1 - .18 * k), 1 - k, 16 * k
        if k >= 1 then Bubble.on = false; bub:Hide(); return end
    end
    if o.gain and db.countUp then
        local k = Clamp((a - (o.t0 or .06)) / .42)
        local base = o.base or 0
        o.now = base + (o.gain - base) * (1 - (1 - k) ^ 3)
        bub.main:SetText("+" .. M.Comma(o.now) .. " XP")
    end
    -- the bubble squashes a little as each orb leaves it
    Bubble.kick = max(0, (Bubble.kick or 0) - dt * 6)
    s = max(.05, (.35 + .65 * s) * db.scale / 100 * (1 + .06 * Bubble.kick))
    bub:SetScale(s)
    bub:SetPoint("CENTER", host, "CENTER", 0, (rise + 2.5 * sin(a * 3)) / s)
    bub:SetAlpha(alpha)
    local pulse = 1 + .06 * sin(a * 7)
    local ic = bub.icon
    ic.body:SetSize(27 * pulse, 27 * pulse); ic.hi:SetSize(27 * pulse, 27 * pulse); ic.glow:SetSize(56 * pulse, 56 * pulse)
    -- how many gains this bubble holds; without combining, how many are left
    local n = 0
    if o.item then n = M.db.queue.combine and o.item.count or #list + 1 end
    bub.chip:SetText(db.chip and n > 1 and ("x" .. n) or "")
end

-- Middle of the bubble (or where it would be) in UIParent units
local function BubblePoint()
    local x, y = host:GetCenter()
    if not x then return UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 + 130 end
    return x, y
end

-------------------------------------------------------------------------------
--  Orbs
-------------------------------------------------------------------------------
local TRAIL_MAX, TRAIL_STEP = 32, 4.5       -- pieces, and the distance between two

local function NewOrb()
    local o = table.remove(freeOrbs)
    if o then return o end
    o = { trail = {}, hx = {}, hy = {} }
    o.glow = canvas:CreateTexture(nil, "ARTWORK", nil, 0); o.glow:SetTexture(MEDIA .. "glow"); o.glow:SetBlendMode("ADD")
    o.body = canvas:CreateTexture(nil, "ARTWORK", nil, 2)
    o.hi = canvas:CreateTexture(nil, "ARTWORK", nil, 3); o.hi:SetBlendMode("ADD")
    return o
end

local function HideOrb(o)
    o.glow:Hide(); o.body:Hide(); o.hi:Hide()
    for i = 1, #o.trail do o.trail[i]:Hide() end
    freeOrbs[#freeOrbs + 1] = o
end

local function SpawnOrbs(item)
    local db = M.db.orbs
    local x, y = BubblePoint()
    local turn = random() * 2 * pi
    for i = 1, item.n do
        local o = NewOrb()
        o.item, o.i, o.age, o.count, o.acc, o.lx, o.ly = item, i, 0, 0, 0, nil, nil
        local a = turn + (i - 1) / item.n * 2 * pi + (random() - .5) * .5
        local d = 44 + random() * 34
        o.x0, o.y0 = x, y
        o.x1, o.y1 = x + cos(a) * d * 1.25, y + sin(a) * d * .8
        o.bend = (random() - .5) * 2
        o.wait = .42 + (i - 1) * .065 + random() * .03
        o.fly = .72 + random() * .10
        o.phase = random() * 6
        o.size = db.size * (.75 + random() * .5)
        -- in a mixed bubble, quests keep their share of gold orbs
        local c1, c2 = item.c1, item.c2
        if item.gold and i <= item.gold then c1, c2 = item.q1, item.q2 end
        o.r, o.g, o.b = Mix(c1, c2, random())
        o.body:SetTexture(MEDIA .. "orb_" .. db.style); o.hi:SetTexture(MEDIA .. "hi_" .. db.style)
        o.body:SetVertexColor(o.r, o.g, o.b); o.hi:SetVertexColor(1, 1, 1, 1)
        o.glow:SetVertexColor(o.r, o.g, o.b, db.glow / 100)
        o.glow:SetShown(db.glow > 0); o.body:Show(); o.hi:Show()
        for k = 1, max(db.trail, #o.trail) do
            local t = o.trail[k]
            if k <= db.trail then
                if not t then
                    t = canvas:CreateTexture(nil, "ARTWORK", nil, -1)
                    t:SetTexture(MEDIA .. "glow"); t:SetBlendMode("ADD")
                    o.trail[k] = t
                end
                t:SetVertexColor(o.r, o.g, o.b, 1)
            end
            if t then t:Hide() end
        end
        orbs[#orbs + 1] = o
    end
    Bubble.kick = 1
end

local function Burst(x, y, n, power, r, g, b, size)
    for _ = 1, n do
        local a, v = random() * 2 * pi, (40 + random() * 130) * power
        particles:Emit({
            file = random() < .45 and "spark" or "dot", x = x, y = y, vx = cos(a) * v, vy = sin(a) * v,
            life = .35 + random() * .45, s0 = size * (.4 + random() * .7), s1 = 0, drag = 3.2, gravity = 60,
            r = (r * 2 + 1) / 3, g = (g * 2 + 1) / 3, b = (b * 2 + 1) / 3, a = 1, spin = (random() - .5) * 6,
        })
    end
end

local function Shock(x, y, from, to, life, r, g, b, a)
    particles:Emit({ file = "ring", x = x, y = y, vx = 0, vy = 0, life = life, s0 = from, s1 = to, r = r, g = g, b = b, a = a })
end

local function Land(o)
    local item = o.item
    item.landed = item.landed + 1
    target = item.from + (item.to - item.from) * item.landed / item.n
    local k = M.db.orbs.impact / 100
    if k > 0 and o.tx then
        Burst(o.tx, o.ty, floor(6 * k + .5), .6 + .3 * k, o.r, o.g, o.b, o.size * .55)
        Shock(o.tx, o.ty, 4, 34 * (.6 + .4 * k), .32, o.r, o.g, o.b, .8)
        M.Bar.Impact(k * .8)
    end
    M.Sound("ding" .. min(8, 1 + floor((item.landed - 1) / max(1, item.n - 1) * 7 + .5)))
end

local function UpdateOrbs(dt)
    local db = M.db.orbs
    local tx, ty
    if #orbs > 0 then
        if M.Bar.Visible() then tx, ty = M.Bar.World(M.Bar.disp or 0) end
        if not tx then tx, ty = UIParent:GetWidth() - 90, UIParent:GetHeight() - 90 end
    end
    local speed = db.speed / 100
    for i = #orbs, 1, -1 do
        local o = orbs[i]
        o.age = o.age + dt * speed
        local a, x, y, s = o.age, nil, nil, 1
        if a < o.wait then
            -- out of the bubble, then hovering
            local k = Clamp(a / .34)
            local e = BackOut(k)
            x, y = o.x0 + (o.x1 - o.x0) * e, o.y0 + (o.y1 - o.y0) * e + sin(a * 6 + o.phase) * 2.5 * k
            s = .2 + .8 * Clamp(k * 1.4)
            -- a small wind up before it takes off
            local w = Clamp((a - o.wait + .1) / .1)
            s = s * (1 + .22 * w)
        else
            local k = Clamp((a - o.wait) / o.fly)
            local e = k * k * (1.35 - .35 * k)
            local x1, y1 = o.x1, o.y1
            if db.path == "direct" then
                x, y = x1 + (tx - x1) * e, y1 + (ty - y1) * e
            else
                local dx, dy = tx - x1, ty - y1
                -- first keep going outward, then curve in toward the bar
                local ax, ay = x1 + (x1 - o.x0) * 1.3 + dx * .10, y1 + (y1 - o.y0) * 1.3 + dy * .10
                local bx, by = x1 + dx * .72 - dy * .24 * o.bend, y1 + dy * .72 + dx * .24 * o.bend
                local q = 1 - e
                local c0, c1, c2, c3 = q * q * q, 3 * q * q * e, 3 * q * e * e, e * e * e
                x, y = c0 * x1 + c1 * ax + c2 * bx + c3 * tx, c0 * y1 + c1 * ay + c2 * by + c3 * ty
                if db.path == "swirl" then
                    local r = 30 * sin(k * pi)
                    x, y = x + cos(k * 15 + o.phase) * r, y + sin(k * 15 + o.phase) * r
                end
            end
            s = 1.12 - .42 * e
            if k >= 1 then
                o.tx, o.ty = tx, ty
                Land(o)
                HideOrb(o)
                orbs[i] = orbs[#orbs]; orbs[#orbs] = nil
                x = nil
            end
        end
        if x then
            local size = o.size * s
            o.body:SetPoint("CENTER", canvas, "BOTTOMLEFT", x, y); o.body:SetSize(size, size)
            o.hi:SetPoint("CENTER", canvas, "BOTTOMLEFT", x, y); o.hi:SetSize(size, size)
            local gs = size * (2.7 + .25 * sin(a * 11 + o.phase))
            o.glow:SetPoint("CENTER", canvas, "BOTTOMLEFT", x, y); o.glow:SetSize(gs, gs)
            if db.style == "star" or db.style == "crystal" then
                local rot = sin(a * 5 + o.phase) * .5
                o.body:SetRotation(rot); o.hi:SetRotation(rot)
            else
                o.body:SetRotation(0); o.hi:SetRotation(0)
            end
            -- trail: a piece every few pixels flown, so it stays unbroken at
            -- any speed; it shortens again while the orb hovers
            local lx, ly = o.lx or x, o.ly or y
            local dx, dy = x - lx, y - ly
            local d = math.sqrt(dx * dx + dy * dy)
            if d >= TRAIL_STEP then
                local n = min(TRAIL_MAX, floor(d / TRAIL_STEP))
                for j = 1, n do
                    table.insert(o.hx, 1, lx + dx * j / n); table.insert(o.hy, 1, ly + dy * j / n)
                end
                for j = #o.hx, TRAIL_MAX + 1, -1 do o.hx[j], o.hy[j] = nil, nil end
                o.count = min(TRAIL_MAX, o.count + n)
                o.lx, o.ly = x, y
            else
                o.lx, o.ly = lx, ly
                o.acc = o.acc + dt * speed
                if o.acc > .03 then o.acc = 0; o.count = max(0, o.count - 1) end
            end
            for n = 1, #o.trail do
                local t = o.trail[n]
                if n <= db.trail and n <= o.count then
                    local f = 1 - n / (db.trail + 1)
                    t:SetPoint("CENTER", canvas, "BOTTOMLEFT", o.hx[n], o.hy[n])
                    t:SetSize(size * 1.5 * f + 1, size * 1.5 * f + 1)
                    t:SetAlpha(.42 * f)
                    t:Show()
                else t:Hide() end
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Level up
-------------------------------------------------------------------------------
local function LevelUp(level)
    local db = M.db.level
    M.Sound("level")
    if not db.show then return end
    local c = db.color
    M.Bar.Flood(1.2)
    local k = db.burst / 100
    if M.Bar.Visible() and k > 0 then
        for i = 1, floor(46 * k) do
            local x, y = M.Bar.World(i / floor(46 * k))
            if x then
                local r, g, b = Mix(c, { 1, 1, 1 }, random() * .6)
                Burst(x, y, 1, .8 + .4 * k, r, g, b, 13)
            end
        end
        local x, y, s = Minimap:GetCenter()
        if x then
            s = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
            local w = Minimap:GetWidth() * s
            Shock(x * s, y * s, w * .9, w * 1.9, .75, c[1], c[2], c[3], .9)
            Shock(x * s, y * s, w * .7, w * 1.5, 1.0, 1, 1, 1, .5)
        end
    end
    if db.banner then
        Bubble.Pop({ main = "LEVEL " .. level .. "!", sub = "", c1 = c, c2 = { 1, 1, 1 }, tint = c, stay = 1.7, big = true })
        local x, y = BubblePoint()
        Burst(x, y, floor(26 * k), 1.3, c[1], c[2], c[3], 13)
        Shock(x, y, 30, 230, .6, c[1], c[2], c[3], .7)
    end
end

-------------------------------------------------------------------------------
--  Queue
-------------------------------------------------------------------------------
-- Fighting, or only just out of it: gains are kept for later.
local lastFight = 0
local function Fighting()
    if not M.db.queue.afterCombat then return false end
    local now = GetTime()
    if InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then lastFight = now + .4 end
    return now < lastFight
end

local function Join(a, b)
    a.gain, a.to, a.part = a.gain + b.gain, b.to, a.part + b.part
    a.count, a.quests, a.questGain = a.count + b.count, a.quests + b.quests, a.questGain + b.questGain
end

local Present          -- below

function G.Push(gain, from, to, quest, part, demo)
    if not (M.ready and M.db.enabled) or (M.db.hideAtMax and M.XP.IsMax() and to % 1 == 0) then G.Snap(); return end
    if not (M.db.bubble.show or M.db.orbs.show) and #list == 0 and not cur and not Fighting() then
        target = to
        return
    end
    M.Bar.SetPreview(false)
    local item = { gain = gain, from = from, to = to, part = part, demo = demo, count = 1,
        quests = quest and 1 or 0, questGain = quest and gain or 0 }
    local last, q = list[#list], M.db.queue
    if q.combine then
        -- the bubble is up and its orbs have not left: count on in it
        if not last and cur and not cur.spawned and cur.demo == demo and cur.count < 50 and cur.waited < 1.2
            and (demo or not Fighting()) then
            Join(cur, item)
            cur.waited = cur.waited + .3
            cur.age = min(cur.age, .16)
            Present(cur, true)
            return
        end
        -- everything that waits shares one bubble
        if last and last.demo == demo then Join(last, item); return end
    elseif last and #list >= q.max then
        -- a very long queue joins its last gains, so the bar never lags far behind
        Join(last, item)
        return
    end
    list[#list + 1] = item
end

-- Jump straight to the real value: login, or experience that went down.
function G.Snap()
    wipe(list)
    if cur then cur = nil; Bubble.Leave() end
    for i = #orbs, 1, -1 do HideOrb(orbs[i]); orbs[i] = nil end
    target = M.XP.Total(); shown, hold = target, 0
    M.Bar.Dirty()
end

local function Start(item)
    cur = item
    item.age, item.landed, item.spawned, item.waited = 0, 0, false, 0
    if math.abs(shown - item.from) > .003 then shown = item.from end
    target = item.from
    if M.db.bubble.show then M.Sound("pop") end
    Present(item, false)
end

-- Colors, number of orbs and the bubble of an item; again when it has grown.
Present = function(item, grown)
    local o = M.db.orbs
    local c = M.db.text.colorQuest
    item.gold, item.q1, item.q2 = nil, c, { 1, .95, .70 }
    if item.quests == item.count and o.questColor then
        item.c1, item.c2 = c, { 1, .95, .70 }
    else
        item.c1, item.c2 = o.color1, o.color2
    end
    local lo, hi = min(o.min, o.max), max(o.min, o.max)
    item.n = o.show and max(1, min(hi, floor(lo + item.part * 90 + .5))) or 1
    if item.quests > 0 and item.quests < item.count and o.questColor then
        item.gold = max(1, floor(item.n * item.questGain / item.gain + .5))
    end
    if M.db.bubble.show then
        local sub = {}
        if item.quests > 0 then
            sub[1] = item.quests < item.count and "Incl. quest" or item.quests > 1 and item.quests .. " quests" or "Quest"
        end
        if M.db.bubble.percent then sub[#sub + 1] = ("%.1f%% of level"):format(item.part * 100) end
        local bo = { gain = item.gain, sub = table.concat(sub, "  -  "), c1 = item.c1, c2 = item.c2, item = item }
        local age, old = Bubble.age, Bubble.o
        Bubble.Pop(bo)
        if grown and age then
            -- same bubble: keep it standing and count on from the shown number
            Bubble.age, bo.base, bo.t0 = age, old and old.now or 0, age
            Bubble.kick = 1
        end
    end
end

local function UpdateQueue(dt)
    if not cur then
        if list[1] and not Bubble.on and hold <= 0 and (list[1].demo or not Fighting()) then Start(table.remove(list, 1)) end
    else
        local item, db = cur, M.db
        item.age = item.age + dt
        local lead = db.bubble.show and .46 * db.bubble.time / 100 or 0
        if not item.spawned and item.age >= lead then
            item.spawned = true
            M.Sound("cast")
            if db.orbs.show then
                SpawnOrbs(item)
            else
                item.landed, target = item.n, item.to
                M.Bar.Impact(.8)
                M.Sound("ding5")
            end
        end
        if item.spawned and item.age > lead + (.25 + item.n * .065) * db.bubble.time / 100
            and Bubble.on and Bubble.o.item == item then Bubble.Leave() end
        if item.landed >= item.n and shown >= item.to - .0004 and hold <= 0 then
            shown, target, cur = item.to, item.to, nil
        end
    end
    if not cur and #list == 0 and hold <= 0 and not Bubble.on then
        -- nothing left: rest on the real value
        local real = M.XP.Total()
        if floor(real) ~= floor(target) then shown = real end
        target = real
    end
end

local function UpdateFill(dt)
    if hold > 0 then
        hold = hold - dt
        if hold <= 0 then M.Bar.Dirty() end
        return
    end
    local d = target - shown
    if d == 0 then return end
    local rate = M.db.queue.fill / 100
    if d < 0 then
        shown = max(target, shown + d * (1 - exp(-6 * dt)) - .0005)
        return
    end
    local step = max(d * (1 - exp(-7 * rate * dt)), .02 * rate * dt)
    local new = min(target, shown + step)
    if d < .0002 then new = target end
    if floor(new) > floor(shown) then
        -- the bar is full: hold it there for the celebration
        new = floor(shown) + 1
        hold = M.db.level.show and .75 or .15
        LevelUp(new)
    end
    shown = new
end

local function Tick(_, dt)
    if not shown then return end
    dt = min(dt, .05)
    local fast = 1
    if M.db.queue.catchUp then fast = min(2.6, 1 + .22 * max(0, #list - 1)) end
    local q = dt * fast
    UpdateQueue(q)
    Bubble.Update(q)
    UpdateOrbs(q)
    UpdateFill(q)
    particles:Update(dt)
    M.Bar.Update(dt, hold > 0 and 1 or shown % 1)
end

-------------------------------------------------------------------------------
--  Demo
-------------------------------------------------------------------------------
function G.Demo(kind)
    if not (M.ready and shown) then return end
    if not M.db.enabled then M.Print("turn the bar on first."); return end
    local max_ = M.XP.max > 1 and M.XP.max or 10000
    -- continue where the last waiting gain ends
    local from = (list[#list] or cur or {}).to or target
    local function Add(part, quest)
        local to = from + part
        G.Push(floor(max_ * part), from, to, quest, part, true)
        from = to
    end
    if kind == "quest" then Add(.09, true)
    elseif kind == "level" then Add(max(.02, floor(from) + 1.06 - from), true)
    elseif kind == "double" then Add(.028, false); Add(.034, false)
    elseif kind == "queue" then
        for i = 1, 6 do Add(.012 + .006 * i, i == 3) end
    else Add(.028, false) end
end

function G.Restyle()
    if not host then return end
    PlaceHost()
end

function G.Init()
    canvas = CreateFrame("Frame", nil, UIParent)
    canvas:SetAllPoints(UIParent)
    canvas:SetFrameStrata("HIGH")
    canvas:SetFrameLevel(50)
    canvas:EnableMouse(false)
    particles = M.NewParticles(canvas, "BOTTOMLEFT", 320)
    BuildBubble()
    PlaceHost()
    driver = CreateFrame("Frame", nil, UIParent)
    driver:SetScript("OnUpdate", Tick)
end
