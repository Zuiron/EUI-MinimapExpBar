-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Bar
--  The bar is a chain of small quads laid along a path around the map, so the
--  same code draws a circle, a square or a map with two rounded corners.
--  Every layer (outline, track, rested, quests, fill, patterns, glow, flash)
--  is one such chain.
-------------------------------------------------------------------------------
local _, M = ...
local B = {}
M.Bar = B

local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local sin, cos, pi, random = math.sin, math.cos, math.pi, math.random
local exp, acos, asin = math.exp, math.acos, math.asin
local MEDIA = M.MEDIA

local bar, textFrame, text
local strips = {}
local dirty = true

-------------------------------------------------------------------------------
--  Path
-------------------------------------------------------------------------------
-- The path starts at the bottom center and runs clockwise. prims holds lines
-- and arcs; Point(s) gives the position and outward direction at length s.
local prims, total = {}, 1
local function Line(x, y, dx, dy, len, nx, ny)
    if len > .001 then
        prims[#prims + 1] = { s = total, len = len, x = x, y = y, dx = dx, dy = dy, nx = nx, ny = ny }
        total = total + len
    end
end
local function Arc(cx, cy, r, a0, sweep)      -- angles in radians, clockwise = falling angle
    local len = r * sweep
    if len > .001 then
        prims[#prims + 1] = { s = total, len = len, cx = cx, cy = cy, r = r, a0 = a0 }
        total = total + len
    end
end

local function Point(s)
    s = s % total
    local p = prims[1]
    for i = 2, #prims do
        if prims[i].s > s then break end
        p = prims[i]
    end
    local d = s - p.s
    if p.r then
        local a = p.a0 - d / p.r
        local c, n = cos(a), sin(a)
        return p.cx + c * p.r, p.cy + n * p.r, c, n
    end
    return p.x + p.dx * d, p.y + p.dy * d, p.nx, p.ny
end

local function BuildPath(hw, hh, tl, tr, br, bl, circle)
    prims, total = {}, 0
    if circle then
        Arc(0, 0, hw, -pi / 2, 2 * pi)
        return
    end
    Line(0, -hh, -1, 0, hw - bl, 0, -1)
    Arc(-hw + bl, -hh + bl, bl, -pi / 2, pi / 2)
    Line(-hw, -hh + bl, 0, 1, 2 * hh - bl - tl, -1, 0)
    Arc(-hw + tl, hh - tl, tl, pi, pi / 2)
    Line(-hw + tl, hh, 1, 0, 2 * hw - tl - tr, 0, 1)
    Arc(hw - tr, hh - tr, tr, pi / 2, pi / 2)
    Line(hw, hh - tr, 0, -1, 2 * hh - tr - br, 1, 0)
    Arc(hw - br, -hh + br, br, 0, pi / 2)
    Line(hw - br, -hh, -1, 0, hw - br, 0, -1)
end

-------------------------------------------------------------------------------
--  Quads and strips
-------------------------------------------------------------------------------
-- Every quad is a 2 x 2 texture on the map center whose corners are pulled to
-- where they belong, so neighbours share their corners exactly.
local function Quad(t, ax, ay, anx, any, bx, by, bnx, bny, w, rev)
    if rev then w = -w end
    t:SetVertexOffset(1, ax + anx * w + 1, ay + any * w - 1)
    t:SetVertexOffset(2, ax - anx * w + 1, ay - any * w + 1)
    t:SetVertexOffset(3, bx + bnx * w - 1, by + bny * w - 1)
    t:SetVertexOffset(4, bx - bnx * w - 1, by - bny * w + 1)
end

-- The same with one direction and a different half width on each side.
local function Quad2(t, ax, ay, bx, by, nx, ny, wa, wb, rev)
    if rev then wa, wb = -wa, -wb end
    t:SetVertexOffset(1, ax + nx * wa + 1, ay + ny * wa - 1)
    t:SetVertexOffset(2, ax - nx * wa + 1, ay - ny * wa + 1)
    t:SetVertexOffset(3, bx + nx * wb - 1, by + ny * wb - 1)
    t:SetVertexOffset(4, bx - nx * wb - 1, by - ny * wb + 1)
end

local N = 0                               -- segments in use
local PX, PY, NX, NY = {}, {}, {}, {}     -- 0..N
local L, S0, S1 = 1, 0, 1                 -- bar length, path length at 0 and 1
local reverse = false

local function At(t) return Point(S0 + (S1 - S0) * t) end
B.At = function(t)
    if N == 0 then return 0, 0 end
    return At(max(0, min(1, t)))
end

local Strip = {}
Strip.__index = Strip

local function NewTex(frame, file, blend)
    local t = frame:CreateTexture(nil, "ARTWORK")
    t:SetTexture(file, "REPEAT", "CLAMP")
    t:SetBlendMode(blend or "BLEND")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    t:SetSize(2, 2)
    t:SetPoint("CENTER", frame, "CENTER", 0, 0)
    t:Hide()
    return t
end

local SLICES = 6
local function NewStrip(level, blend, caps, fxCaps)
    local f = CreateFrame("Frame", nil, bar)
    f:SetAllPoints(bar)
    f:EnableMouse(false)
    local s = setmetatable({ f = f, level = level, blend = blend, t = {}, st = {}, a = 0, b = 0, w = 1 }, Strip)
    if caps then s.capA, s.capB = NewTex(f, nil, blend), NewTex(f, nil, blend) end
    -- A pattern cannot use the ready-made round cap picture: its ends are cut
    -- into thin slices that follow the round shape, so the pattern runs on.
    if fxCaps then
        s.ends = {}
        for i = 1, SLICES * 2 do s.ends[i] = NewTex(f, nil, blend) end
    end
    strips[#strips + 1] = s
    return s
end

function Strip:File(file, cap)
    if self.file ~= file then
        self.file = file
        for i = 1, #self.t do self.t[i]:SetTexture(file, "REPEAT", "CLAMP") end
        if self.ends then for i = 1, #self.ends do self.ends[i]:SetTexture(file, "REPEAT", "CLAMP") end end
    end
    if self.capA and self.cap ~= cap then
        self.cap = cap
        self.capA:SetTexture(cap); self.capB:SetTexture(cap)
    end
end

-- Lays the strip out again for the current path; w = half its width.
function Strip:Lay(w)
    self.w, self.a, self.b = w, 0, 0
    for i = 1, max(N, #self.t) do
        local t = self.t[i]
        if not t then
            t = NewTex(self.f, self.file, self.blend)
            self.t[i] = t
        end
        t:Hide()
        if i <= N then
            local v0, v1 = reverse and 1 or 0, reverse and 0 or 1
            t:SetTexCoord(0, 1, v0, v1)
        end
        self.st[i] = 0
    end
    if self.capA then
        self.capA:Hide(); self.capB:Hide()
        local function Cap(t, i, dir)
            local x, y, nx, ny = PX[i], PY[i], NX[i], NY[i]
            -- along the bar: the outward direction turned a quarter clockwise
            local k = (reverse and -1 or 1) * dir
            local tx, ty = ny * k * w, -nx * k * w
            if dir > 0 then
                Quad(t, x, y, nx, ny, x + tx, y + ty, nx, ny, w, reverse)
                t:SetTexCoord(0, 1, reverse and 1 or 0, reverse and 0 or 1)
            else
                Quad(t, x + tx, y + ty, nx, ny, x, y, nx, ny, w, reverse)
                t:SetTexCoord(1, 0, reverse and 1 or 0, reverse and 0 or 1)
            end
        end
        Cap(self.capA, 0, -1); Cap(self.capB, N, 1)
    end
    if self.ends then
        for i = 1, SLICES * 2 do
            local t, atEnd = self.ends[i], i > SLICES
            local j = atEnd and i - SLICES or i
            local p = atEnd and N or 0
            local x, y, nx, ny = PX[p], PY[p], NX[p], NY[p]
            local k = (reverse and -1 or 1) * (atEnd and 1 or -1) * (self.reach or w)
            local tx, ty = ny * k, -nx * k
            local u1, u2 = (j - 1) / SLICES, j / SLICES
            local h1, h2 = math.sqrt(1 - u1 * u1), math.sqrt(1 - u2 * u2)
            t:Hide()
            t.u1, t.u2, t.h1, t.h2, t.atEnd = u1, u2, h1, h2, atEnd
            -- a is the side nearer the start of the bar
            local ua, ub, ha, hb = u1, u2, h1, h2
            if not atEnd then ua, ub, ha, hb = u2, u1, h2, h1 end
            Quad2(t, x + tx * ua, y + ty * ua, x + tx * ub, y + ty * ub, nx, ny, w * ha, w * hb, reverse)
        end
        self:ScrollEnds(0, 100)
    end
end

-- Shows only the part from a to b (0..1).
function Strip:Range(a, b)
    if b <= a + .0002 then a, b = 0, 0 end
    if a == self.a and b == self.b then return end
    self.a, self.b = a, b
    local st, ts, w = self.st, self.t, self.w
    for i = 1, N do
        local lo, hi = (i - 1) / N, i / N
        if hi <= a or lo >= b then
            if st[i] ~= 0 then ts[i]:Hide(); st[i] = 0 end
        elseif lo >= a and hi <= b then
            if st[i] ~= 1 then
                Quad(ts[i], PX[i - 1], PY[i - 1], NX[i - 1], NY[i - 1], PX[i], PY[i], NX[i], NY[i], w, reverse)
                ts[i]:Show(); st[i] = 1
            end
        else
            local x1, y1, nx1, ny1 = At(max(a, lo))
            local x2, y2, nx2, ny2 = At(min(b, hi))
            Quad(ts[i], x1, y1, nx1, ny1, x2, y2, nx2, ny2, w, reverse)
            ts[i]:Show(); st[i] = 2
        end
    end
    if self.capA then
        local on = M.db.bar.roundEnds and b > a
        self.capA:SetShown(on and a <= .0001)
        self.capB:SetShown(on and b >= .9999)
    end
    if self.ends then
        local on = M.db.bar.roundEnds and b > a
        for i = 1, SLICES * 2 do
            local s = on
            if i <= SLICES then s = on and a <= .0001 else s = on and b >= .9999 end
            self.ends[i]:SetShown(s)
        end
    end
end

function Strip:ScrollEnds(offset, size)
    for i = 1, SLICES * 2 do
        local t = self.ends[i]
        local u1, u2, h1, h2 = t.u1 * self.w / size, t.u2 * self.w / size, t.h1 / 2, t.h2 / 2
        local ua, ub, ha, hb
        if t.atEnd then
            local e = L / size + offset
            ua, ub, ha, hb = e + u1, e + u2, h1, h2
        else
            ua, ub, ha, hb = offset - u2, offset - u1, h2, h1
        end
        if reverse then ha, hb = -ha, -hb end
        t:SetTexCoord(ua, .5 - ha, ua, .5 + ha, ub, .5 - hb, ub, .5 + hb)
    end
end

-- Moves the pattern along the bar; size = its length on screen.
function Strip:Scroll(offset, size)
    if self.b <= self.a then return end
    local v0, v1 = reverse and 1 or 0, reverse and 0 or 1
    local k, st, ts, a, b = L / size, self.st, self.t, self.a, self.b
    for i = 1, N do
        local state = st[i]
        if state ~= 0 then
            local lo, hi = (i - 1) / N, i / N
            if state == 2 then lo, hi = max(lo, a), min(hi, b) end
            ts[i]:SetTexCoord(lo * k + offset, hi * k + offset, v0, v1)
        end
    end
    if self.ends and (a <= .0001 or b >= .9999) then self:ScrollEnds(offset, size) end
end

function Strip:Color(c, alpha)
    local r, g, b, a = c[1], c[2], c[3], (c[4] or 1) * (alpha or 1)
    for i = 1, N do self.t[i]:SetVertexColor(r, g, b, a) end
    if self.capA then self.capA:SetVertexColor(r, g, b, a); self.capB:SetVertexColor(r, g, b, a) end
    if self.ends then for i = 1, SLICES * 2 do self.ends[i]:SetVertexColor(r, g, b, a) end end
end

-------------------------------------------------------------------------------
--  Twinkling stars
-------------------------------------------------------------------------------
-- Real little stars instead of a moving picture. Each one drifts along the
-- bar at its own pace and breathes on its own beat; the near ones are large,
-- soft and slow, the far ones small and quick, and now and then one flares up.
-- Every few seconds a shooting star runs through.
local Field = {}
Field.__index = Field
local TAIL = 9

local function Sprite(frame, file, sub)
    local t = frame:CreateTexture(nil, "OVERLAY", nil, sub)
    t:SetTexture(MEDIA .. file); t:SetBlendMode("ADD"); t:Hide()
    return t
end

local function NewField(frame)
    local f = setmetatable({ frame = frame, stars = {}, n = 0, tail = {}, clock = random() * 20, wait = 2 }, Field)
    for i = 1, TAIL do f.tail[i] = Sprite(frame, "glow", 2) end
    f.comet = Sprite(frame, "spark", 4)
    return f
end

function Field:Hide()
    for _, s in ipairs(self.stars) do s.t:Hide(); s.g:Hide(); s.on = false end
    for i = 1, TAIL do self.tail[i]:Hide() end
    self.comet:Hide()
    self.run = nil
end

-- One star every few pixels over the whole bar; only those inside the part
-- that is drawn are shown, so a growing bar uncovers stars, never moves them.
function Field:Fill()
    local n = min(130, floor(L / 8))
    if n == self.n and self.len == L then return end
    self:Hide()
    self.n, self.len = n, L
    for i = 1, n do
        local s = self.stars[i]
        if not s then
            s = { g = Sprite(self.frame, "glow", 1), t = Sprite(self.frame, "spark", 3) }
            self.stars[i] = s
        end
        s.near = i % 3 == 0
        s.at = (i - 1 + random()) / n * L
        s.v = s.near and 5 + random() * 5 or 11 + random() * 9
        s.lane = (random() - .5) * (s.near and .35 or .75)
        s.size = s.near and 1.25 + random() * .45 or .55 + random() * .45
        s.beat = s.near and .9 + random() * .8 or 1.8 + random() * 2.4
        s.phase = random() * 6.28
        s.flare = random() < .22
    end
end

function Field:Update(dt, a, b, c)
    self:Fill()
    self.clock = self.clock + dt
    local clock, lo, hi = self.clock, a * L, b * L
    local thick = M.db.bar.thickness
    local wr, wg, wb = (c[1] + 1) / 2, (c[2] + 1) / 2, (c[3] + 1) / 2     -- the hot center
    for i = 1, self.n do
        local s = self.stars[i]
        local p = (s.at + clock * s.v) % L
        -- fade in and out at both ends of the part
        local edge = min(1, (p - lo) / 9, (hi - p) / 9)
        if edge <= 0 then
            if s.on then s.t:Hide(); s.g:Hide(); s.on = false end
        else
            local x, y, nx, ny = At(p / L)
            local off = s.lane * thick * .5
            x, y = x + nx * off, y + ny * off
            local k = .5 + .5 * sin(clock * s.beat + s.phase)
            local size, alpha = s.size * thick, nil
            if s.near then
                alpha = .35 + .40 * k
                size = size * (.92 + .16 * k)
            else
                alpha = .12 + .88 * k * k
                size = size * (.65 + .55 * k)
            end
            local glow = s.near and .26 + .16 * k or 0
            if s.flare then
                local z = sin(clock * .55 + s.phase * 3)
                if z > .9 then
                    z = (z - .9) * 10
                    alpha, size, glow = min(1, alpha + z), size * (1 + .55 * z), glow + .55 * z
                end
            end
            s.t:SetPoint("CENTER", self.frame, "CENTER", x, y)
            s.t:SetSize(size * 1.7, size * 1.7)
            s.t:SetVertexColor(wr, wg, wb, alpha * edge)
            if glow > 0 then
                s.g:SetPoint("CENTER", self.frame, "CENTER", x, y)
                s.g:SetSize(size * 1.5, size * 1.5)
                s.g:SetVertexColor(c[1], c[2], c[3], min(1, glow * edge))
            end
            s.g:SetShown(glow > 0)
            if not s.on then s.t:Show(); s.on = true end
        end
    end
    -- the shooting star
    if not self.run then
        self.wait = self.wait - dt
        if self.wait <= 0 and hi - lo > 50 then self.run, self.wait = lo, 4 + random() * 5 end
    end
    if self.run then
        self.run = self.run + dt * 105
        local head = self.run
        if head - TAIL * 4 > hi or head < lo then
            self.run = nil
            self.comet:Hide()
            for i = 1, TAIL do self.tail[i]:Hide() end
        else
            local function Put(t, p, size, alpha, r, g, bl)
                local e = min(1, (p - lo) / 14, (hi - p) / 14)
                if e <= 0 then t:Hide(); return end
                local x, y = At(p / L)
                t:SetPoint("CENTER", self.frame, "CENTER", x, y)
                t:SetSize(size, size); t:SetVertexColor(r, g, bl, alpha * e); t:Show()
            end
            for i = 1, TAIL do
                local k = 1 - i / (TAIL + 1)
                Put(self.tail[i], head - i * 4, thick * (.45 + .75 * k), .55 * k, c[1], c[2], c[3])
            end
            Put(self.comet, head, thick * 2.4, 1, wr, wg, wb)
        end
    end
end

-- Shows an effect on a to b: the stars, or the strip's moving pattern.
local function Effect(strip, key, a, b)
    if M.db.fx[key] == "twinkle" then
        strip:Range(0, 0)
        strip.fa, strip.fb = a, b
    else
        strip:Range(a, b)
    end
end

local function Animate(strip, key, dt, speed, color, offset, size)
    if M.db.fx[key] == "twinkle" then
        if not strip.field then strip.field = NewField(strip.f) end
        strip.field:Update(dt * speed, strip.fa or 0, strip.fb or 0, color)
    else
        strip:Scroll(offset, size)
    end
end

-------------------------------------------------------------------------------
--  Fill color along the bar
-------------------------------------------------------------------------------
local hue = 0
local function FillRGB(t)
    local c = M.db.colors
    if c.mode == "rainbow" then return M.HSV((hue + t * .8) % 1, .62, 1) end
    if c.mode == "class" then
        local r, g, b = M.ClassRGB()
        local k = .55 + .45 * t
        return r * k, g * k, b * k
    end
    local a = c.fill1
    if c.mode == "solid" then return a[1], a[2], a[3] end
    local z = c.fill2
    return a[1] + (z[1] - a[1]) * t, a[2] + (z[2] - a[2]) * t, a[3] + (z[3] - a[3]) * t
end
B.FillRGB = FillRGB

-------------------------------------------------------------------------------
--  Build
-------------------------------------------------------------------------------
local border, track, trackFx, rested, restedFx, quest, questFx, glow, fill, fx1, fx2, flash
local head, headGlow, ticks, headFrame, tickFrame, outline, outlineFrame
local shownFill

local function Build()
    bar = CreateFrame("Frame", "EUIMinimapExpBarFrame", Minimap)
    bar:EnableMouse(false)
    bar:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
    bar:SetSize(10, 10)
    B.frame = bar
    glow    = NewStrip(1, "ADD")
    border  = NewStrip(2, "BLEND", true)
    track   = NewStrip(3, "BLEND", true)
    trackFx = NewStrip(4, "ADD", false, true)
    rested  = NewStrip(5, "BLEND", true)
    restedFx = NewStrip(6, "ADD", false, true)
    quest   = NewStrip(6, "BLEND", true)
    questFx = NewStrip(7, "ADD", false, true)
    fill    = NewStrip(7, "BLEND", true)
    fx1     = NewStrip(8, "ADD", false, true)
    fx2     = NewStrip(8, "ADD", false, true)
    flash   = NewStrip(9, "ADD", false, true)

    outline = {}
    outlineFrame = CreateFrame("Frame", nil, bar)
    outlineFrame:SetAllPoints(bar)
    tickFrame = CreateFrame("Frame", nil, bar)
    tickFrame:SetAllPoints(bar)
    ticks = {}
    headFrame = CreateFrame("Frame", nil, bar)
    headFrame:SetAllPoints(bar)
    headGlow = headFrame:CreateTexture(nil, "ARTWORK")
    headGlow:SetTexture(MEDIA .. "glow"); headGlow:SetBlendMode("ADD")
    head = headFrame:CreateTexture(nil, "OVERLAY")
    head:SetTexture(MEDIA .. "spark"); head:SetBlendMode("ADD")

    textFrame = CreateFrame("Frame", nil, bar)
    text = textFrame:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER")
    textFrame:SetScript("OnEnter", function(self) B.hover = true; B.Tooltip(self) end)
    textFrame:SetScript("OnLeave", function() B.hover = false; GameTooltip:Hide(); B.Dirty() end)
    B.sparks = M.NewParticles(headFrame, "CENTER", 90)
end

-------------------------------------------------------------------------------
--  Text
-------------------------------------------------------------------------------
local function Hex(c)
    return ("|cff%02x%02x%02x"):format(floor(c[1] * 255 + .5), floor(c[2] * 255 + .5), floor(c[3] * 255 + .5))
end

-- 2% (? 19%) (Zz 150%)
local function BuildText(disp)
    local t, XP = M.db.text, M.XP
    local fmt = "%." .. t.decimals .. "f%%"
    local k = 10 ^ t.decimals
    local function Pct(v) return fmt:format(floor(v * 100 * k + .0001) / k) end
    local out = Hex(t.color) .. Pct(min(disp, 1)) .. "|r"
    if t.quest and (XP.quest > 0 or t.zero) then
        out = out .. " " .. Hex(t.colorQuest) .. "(? " .. Pct(XP.quest / XP.max) .. ")|r"
    end
    if t.rested and (XP.rested > 0 or t.zero) then
        out = out .. " " .. Hex(t.colorRest) .. "(Zz " .. Pct(XP.rested / XP.max) .. ")|r"
    end
    return out
end

function B.Tooltip(owner)
    if not M.db.text.tooltip then return end
    local XP, tt = M.XP, GameTooltip
    local c = M.db.colors.glow
    local function Row(l, v, col)
        col = col or M.db.text.color
        tt:AddDoubleLine(l, v, .72, .76, .86, col[1], col[2], col[3])
    end
    local function P(v) return ("%s  (%.1f%%)"):format(M.Comma(v), v / XP.max * 100) end
    tt:SetOwner(owner, "ANCHOR_BOTTOM", 0, -4)
    tt:AddLine("Experience - Level " .. XP.level, c[1], c[2], c[3])
    Row("Current", M.Comma(XP.x) .. " / " .. M.Comma(XP.max))
    Row("Remaining", P(XP.max - XP.x))
    if XP.questN > 0 then
        Row("Finished quests: " .. XP.questN, P(XP.quest), M.db.text.colorQuest)
        if XP.x + XP.quest >= XP.max then tt:AddLine("Enough to level up when you hand them in!", 1, .82, .3) end
    end
    if XP.rested > 0 then Row("Rested", P(XP.rested), M.db.text.colorRest) end
    if XP.gained > 0 then
        local hours = max(60, GetTime() - XP.t0) / 3600
        local rate = XP.gained / hours
        tt:AddLine(" ")
        Row("Gained this session", M.Comma(XP.gained))
        Row("Per hour", M.Comma(rate))
        local mins = (XP.max - XP.x) / rate * 60
        Row("Next level in", mins < 90 and ("~%d min"):format(math.ceil(mins)) or ("~%.1f h"):format(mins / 60))
    end
    tt:Show()
end

-------------------------------------------------------------------------------
--  Map outline
-------------------------------------------------------------------------------
-- EllesmereUI can only outline a plain square map. On the two shapes with
-- rounded corners we draw the same border (its size and color) ourselves.
local function LayOutline(hw, hh, tl, tr, br, bl, on)
    local size, r, g, b, a = M.Shape.BorderStyle()
    local n = on and size > 0 and 72 or 0
    if n > 0 then 
        local function R(v) return v > 0 and v + size / 2 or 0 end
        BuildPath(hw + size / 2, hh + size / 2, R(tl), R(tr), R(br), R(bl), false)
    end
    -- short pieces only help on the corners, so every line is one piece
    local cuts = {}
    if n > 0 then
        for _, p in ipairs(prims) do
            local parts = p.r and 16 or 1
            for i = 0, parts - 1 do cuts[#cuts + 1] = p.s + p.len * i / parts end
        end
        cuts[#cuts + 1] = total
    end
    for i = 1, max(#outline, #cuts - 1) do
        local t = outline[i]
        if i < #cuts then
            if not t then t = NewTex(outlineFrame, MEDIA .. "body_flat"); outline[i] = t end
            local x1, y1, nx1, ny1 = Point(cuts[i] + .001)
            local x2, y2, nx2, ny2 = Point(cuts[i + 1] - .001)
            Quad(t, x1, y1, nx1, ny1, x2, y2, nx2, ny2, size / 2 + .35, false)
            t:SetVertexColor(r, g, b, a); t:Show()
        elseif t then t:Hide() end
    end
end

-------------------------------------------------------------------------------
--  Layout
-------------------------------------------------------------------------------
local SEG = { 8, 5, 3.5 }

local function Layout()
    local db = M.db.bar
    local thick = db.thickness
    local off = db.pad + thick / 2
    local mhw, mhh, tl, tr, br, bl, circle = M.Shape.Outline()
    local hw, hh = mhw + off, mhh + off
    LayOutline(mhw, mhh, tl, tr, br, bl, M.Shape.OwnBorder())

    -- text size first: the gap is cut to fit it
    local showText = M.db.text.show
    local tw, th = 0, 0
    M.SetFont(text, M.db.text.size, M.db.text.outline)
    text:SetText(BuildText(B.real or B.disp or 0))
    tw, th = text:GetStringWidth(), M.db.text.size
    tw = floor(tw / 6 + .999) * 6          -- small steps, so counting digits do not move the bar
    local fit = min(1, (hw * 2) / (tw + 8))
    if fit < 1 then M.SetFont(text, floor(th * fit * 2) / 2, M.db.text.outline) end
    tw, th = tw * fit, th * fit
    local down = M.db.text.offset

    local g                                 -- half the gap, along the path
    if circle then
        local R = hw
        BuildPath(R, R, 0, 0, 0, 0, true)
        local a
        if db.gapAuto and showText then
            -- wide enough for the text, or just wide enough that the text
            -- hangs clear below the ring's rising ends
            local wide = asin(min(.97, (tw / 2 + 7) / R))
            local clear = acos(max(-1, min(1, (R + down - th / 2 - 4) / (R + thick / 2 + db.border))))
            a = max(.16, min(wide, clear)) + db.gapExtra / 2 / R
        else
            a = asin(min(1, db.gap / 2 / R))
        end
        g = min(a, pi * .8) * R
    else
        local function Bend(r)
            r = r > 0 and (r + off) or (db.cornerRound + thick / 2)
            return min(max(r, thick / 2 + .5), hw, hh)
        end
        BuildPath(hw, hh, Bend(tl), Bend(tr), Bend(br), Bend(bl), false)
        if db.gapAuto and showText then g = tw / 2 + 7 + db.gapExtra / 2 else g = db.gap / 2 end
        g = max(0, min(g, hw - 2))
    end

    reverse = db.reverse and true or false
    S0, S1 = g, total - g
    if reverse then S0, S1 = S1, S0 end
    L = abs(S1 - S0)
    N = max(40, min(260, floor(L / SEG[db.detail] + .5)))
    for i = 0, N do PX[i], PY[i], NX[i], NY[i] = At(i / N) end

    local body, cap = MEDIA .. "body_" .. db.style, MEDIA .. "cap_" .. db.style
    local flat, flatCap = MEDIA .. "body_flat", MEDIA .. "cap_flat"
    local c, w = M.db.colors, thick / 2
    glow:File(MEDIA .. "strip_glow");            glow:Lay(w * 3.2)
    border:File(flat, flatCap);                  border:Lay(w + db.border)
    track:File(flat, flatCap);                   track:Lay(w)
    trackFx:Lay(w)
    rested:File(body, cap);                           rested:Lay(w)
    quest:File(body, cap);                            quest:Lay(w)
    fill:File(body, cap);                        fill:Lay(w)
    fx1:Lay(w); fx2:Lay(w); questFx:Lay(w); restedFx:Lay(w)
    flash:File(MEDIA .. "strip_glow");           flash.reach = w; flash:Lay(w * 1.7)

    border:Color(c.border); track:Color(c.track)
    rested:Color(c.rested); quest:Color(c.quest)
    trackFx:Color(c.trackFx); fx1:Color(c.fx); fx2:Color(c.fx)
    questFx:Color(c.questFx); restedFx:Color(c.restedFx)
    flash:Color({ 1, 1, 1, 0 })
    B.PaintFill()
    border.f:SetShown(db.border > 0)
    border:Range(0, 1); track:Range(0, 1); flash:Range(0, 1)

    for i = 1, max(#ticks, db.ticks - 1) do
        local t = ticks[i]
        if i < db.ticks then
            if not t then t = NewTex(tickFrame, MEDIA .. "body_flat"); ticks[i] = t end
            local half = .7 / L
            local x1, y1, nx, ny = At(i / db.ticks - half)
            local x2, y2, nx2, ny2 = At(i / db.ticks + half)
            Quad(t, x1, y1, nx, ny, x2, y2, nx2, ny2, w * .9, reverse)
            t:SetVertexColor(0, 0, 0, .55); t:Show()
        elseif t then t:Hide() end
    end

    textFrame:ClearAllPoints()
    textFrame:SetPoint("CENTER", bar, "CENTER", 0, -(circle and hw or hh) - down)
    textFrame:SetSize(max(20, tw), th + 6)
    textFrame:EnableMouse(M.db.text.tooltip or M.db.text.hover)
    textFrame:SetShown(showText)
    B.gapWidth = text:GetStringWidth()
    shownFill = nil
end

function B.PaintFill()
    if N == 0 then return end
    local g, mode = M.db.colors.glow, M.db.colors.mode
    local follow = mode == "rainbow" or mode == "class"
    for i = 1, N do
        local r, gg, b = FillRGB((i - .5) / N)
        fill.t[i]:SetVertexColor(r, gg, b)
        -- the glow fades out toward both ends of the bar
        local a = min(1, (i - .5) / N * L / 14, (1 - (i - .5) / N) * L / 14)
        if follow then glow.t[i]:SetVertexColor(r, gg, b, a) else glow.t[i]:SetVertexColor(g[1], g[2], g[3], a) end
    end
    fill.capA:SetVertexColor(FillRGB(0)); fill.capB:SetVertexColor(FillRGB(1))
end

-- Reads every setting again.
function B.Restyle()
    if not bar then return end
    local db, XP = M.db, M.XP
    local on = db.enabled and Minimap and not (db.hideAtMax and XP.IsMax())
    bar:SetShown(on)
    if not on then return end
    local lvl = Minimap:GetFrameLevel()
    bar:SetFrameLevel(lvl + 1)
    for _, s in ipairs(strips) do s.f:SetFrameLevel(lvl + s.level) end
    outlineFrame:SetFrameLevel(lvl + 1)
    tickFrame:SetFrameLevel(lvl + 9)
    headFrame:SetFrameLevel(lvl + 10)
    textFrame:SetFrameLevel(lvl + 12)
    bar:SetAlpha(db.bar.opacity / 100)
    local e = db.fx
    trackFx.f:SetShown(e.track ~= "none"); trackFx.f:SetAlpha(e.trackAlpha / 100)
    local function Pattern(s, key)
        local v = e[key]
        if v ~= "none" and v ~= "twinkle" then s:File(MEDIA .. "fx_" .. v) end
        if v ~= "twinkle" and s.field then s.field:Hide() end
    end
    Pattern(trackFx, "track")
    fx1.f:SetShown(e.fill ~= "none"); fx2.f:SetShown(e.fill ~= "none" and e.fill ~= "twinkle" and e.fillDouble)
    Pattern(fx1, "fill"); Pattern(fx2, "fill")
    fx1.f:SetAlpha(e.fillAlpha / 100); fx2.f:SetAlpha(e.fillAlpha / 100 * .6)
    local function Part(s, key)
        s.f:SetShown(e[key] ~= "none"); s.f:SetAlpha(e[key .. "Alpha"] / 100)
        Pattern(s, key)
    end
    Part(questFx, "quest"); Part(restedFx, "rested")
    glow.f:SetShown(e.glow > 0)
    head:SetShown(e.head); headGlow:SetShown(e.head)
    Layout()
    dirty = true
end

function B.Dirty() dirty = true end

-------------------------------------------------------------------------------
--  Reactions
-------------------------------------------------------------------------------
local waves, pulse, flood = {}, 0, 0

-- An orb arrived: a ripple of light runs back through the bar.
function B.Impact(strength)
    if #waves < 8 then waves[#waves + 1] = { p = B.disp or 0, v = -1.1, a = .9 * strength, w = 14 } end
    pulse = min(1.4, pulse + .45 * strength)
end

function B.Flood(a) flood = max(flood, a); pulse = 1.4 end

-- The bar's fill end (or any point t of it) on the screen, in UIParent units.
function B.World(t)
    if not (bar and Minimap) then return nil end
    local x, y = Minimap:GetCenter()
    if not x then return nil end
    local k = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local px, py = B.At(t)
    return (x + px) * k, (y + py) * k, k
end

function B.Visible() return bar and bar:IsVisible() end

-------------------------------------------------------------------------------
--  Every frame
-------------------------------------------------------------------------------
local clock, acc, sheenAt, sparkAcc = 0, 0, 2, 0
local flashOn = false

-- While the settings are open: a made-up fill that leaves every part of the
-- bar visible (fill, quests, rested, empty). Any real gain ends it.
function B.SetPreview(on)
    B.preview = on or nil
    shownFill = nil
    dirty = true
end

function B.Update(dt, disp)
    B.real = disp
    if B.preview then disp = .28 end
    if not bar or not bar:IsVisible() or N == 0 then B.disp = disp; return end
    local db = M.db
    local e = db.fx
    acc = acc + dt
    if acc < 1 / e.fps - .002 and shownFill == disp and not dirty then return end
    dt, acc = acc, 0
    clock = clock + dt
    B.disp = disp

    if dirty or shownFill ~= disp then
        dirty = false
        local XP = M.XP
        text:SetText(BuildText(B.real))
        if db.text.show and abs(text:GetStringWidth() - (B.gapWidth or 0)) > 6 then Layout() end
        fill:Range(0, disp); glow:Range(0, disp)
        if e.fill ~= "none" then
            Effect(fx1, "fill", 0, disp)
            if e.fill ~= "twinkle" and e.fillDouble then fx2:Range(0, disp) end
        end
        local q, r = XP.quest / XP.max, XP.rested / XP.max
        if B.preview then q, r = .22, .47 end
        q, r = min(1, disp + q), min(1, disp + r)
        rested:Range(disp, r)
        if e.track ~= "none" then Effect(trackFx, "track", max(q, r), 1) end
        quest:Range(disp, q)
        if e.quest ~= "none" then Effect(questFx, "quest", disp, q) end
        -- only the part of the rested bar that finished quests do not cover
        if e.rested ~= "none" then Effect(restedFx, "rested", q, max(q, r)) end
        shownFill = disp
    end

    -- patterns
    if e.fill ~= "none" then
        local size, v = db.bar.thickness * 11 * e.fillScale / 100, e.fillSpeed / 100
        Animate(fx1, "fill", dt, v, db.colors.fx, (-clock * v * .22) % 1, size)
        if e.fill ~= "twinkle" and e.fillDouble then fx2:Scroll((.37 + clock * v * .09) % 1, size * 1.6) end
    end
    if e.track ~= "none" then
        Animate(trackFx, "track", dt, e.trackSpeed / 100, db.colors.trackFx, (-clock * e.trackSpeed / 100 * .22) % 1, db.bar.thickness * 11)
    end
    if e.quest ~= "none" then Animate(questFx, "quest", dt, e.questSpeed / 100, db.colors.questFx, (-clock * e.questSpeed / 100 * .22) % 1, db.bar.thickness * 11) end
    if e.rested ~= "none" then Animate(restedFx, "rested", dt, e.restedSpeed / 100, db.colors.restedFx, (-clock * e.restedSpeed / 100 * .22) % 1, db.bar.thickness * 11) end
    if db.colors.mode == "rainbow" then hue = (hue - dt * .06) % 1; B.PaintFill() end

    -- glow
    pulse = max(0, pulse - dt * 2.2)
    if e.glow > 0 then
        local br = e.breathe and (.80 + .20 * sin(clock * 1.9)) or 1
        glow.f:SetAlpha(min(1, e.glow / 100 * br + pulse * .6))
    end
    quest.f:SetAlpha(.86 + .14 * sin(clock * 2.6))

    -- light running along the fill
    if e.sheen and disp > .04 then
        sheenAt = sheenAt - dt
        if sheenAt <= 0 then sheenAt = e.sheenEvery; waves[#waves + 1] = { p = 0, v = .75, a = .55, w = 20 } end
    end
    flood = max(0, flood - dt * 1.3)
    local n = 0
    for i = #waves, 1, -1 do
        local w = waves[i]
        w.p = w.p + w.v * dt
        if w.v < 0 then w.a = w.a - dt * 1.1 end
        if w.p > disp + .1 or w.p < -.1 or w.a <= 0 then table.remove(waves, i) else n = n + 1 end
    end
    if n > 0 or flood > 0 then
        flashOn = true
        for i = 1, N do
            local t, a = (i - .5) / N, 0
            if t <= disp + .5 / N then
                a = flood
                for j = 1, #waves do
                    local w = waves[j]
                    local d = (t - w.p) * L / w.w
                    if d > -3 and d < 3 then a = a + w.a * exp(-d * d) end
                end
            end
            a = min(1, a)
            flash.t[i]:SetVertexColor(1, 1, 1, a)
            if i == 1 then for j = 1, SLICES do flash.ends[j]:SetVertexColor(1, 1, 1, a) end end
            if i == N then for j = SLICES + 1, SLICES * 2 do flash.ends[j]:SetVertexColor(1, 1, 1, a) end end
        end
    elseif flashOn then
        flashOn = false
        for i = 1, N do flash.t[i]:SetVertexColor(1, 1, 1, 0) end
        for i = 1, SLICES * 2 do flash.ends[i]:SetVertexColor(1, 1, 1, 0) end
    end

    -- the bright tip
    local x, y = At(max(0, min(1, disp)))
    if e.head then
        local c = db.colors.head
        local s = db.bar.thickness * e.headSize / 100 * (1 + pulse * .55)
        headGlow:SetPoint("CENTER", bar, "CENTER", x, y)
        headGlow:SetSize(s * 3.4, s * 3.4)
        headGlow:SetVertexColor(c[1], c[2], c[3], min(1, .55 + .12 * sin(clock * 4) + pulse * .4))
        head:SetPoint("CENTER", bar, "CENTER", x, y)
        head:SetSize(s * 3.6, s * 3.6)
        head:SetRotation(clock * .7)
        head:SetVertexColor(c[1], c[2], c[3], .95)
    end

    -- sparkles rising from the fill
    if e.sparkles > 0 and disp > .003 then
        sparkAcc = sparkAcc + dt * e.sparkles / 100 * (6 + pulse * 25)
        while sparkAcc > 1 do
            sparkAcc = sparkAcc - 1
            local t = random() < .45 and disp or random() * disp
            local px, py, nx, ny = At(t)
            local r, g, b = FillRGB(t)
            local side = random() * 1.4 - .4
            B.sparks:Emit({
                file = random() < .4 and "spark" or "dot", x = px, y = py,
                vx = nx * side * 13 + (random() - .5) * 8, vy = ny * side * 13 + (random() - .5) * 8 + 4,
                life = .6 + random() * .7, s0 = db.bar.thickness * (.25 + random() * .35), s1 = 0,
                r = (r + 1) / 2, g = (g + 1) / 2, b = (b + 1) / 2, a = .9,
            })
        end
    end
    B.sparks:Update(dt)

    if db.text.hover then
        local over = B.hover or (Minimap.IsMouseOver and Minimap:IsMouseOver())
        text:SetAlpha(max(0, min(1, text:GetAlpha() + (over and dt or -dt) * 6)))
    elseif text:GetAlpha() < 1 then text:SetAlpha(1) end
end

function B.Init()
    if not Minimap or bar then return end
    Build()
end
