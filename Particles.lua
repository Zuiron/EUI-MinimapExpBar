-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Particles
--  A small pool of drifting textures, shared by the bar, the orbs and the
--  level up burst.
-------------------------------------------------------------------------------
local _, M = ...

local P = {}
P.__index = P

function M.NewParticles(frame, origin, cap)
    return setmetatable({ frame = frame, origin = origin, cap = cap, live = {}, free = {} }, P)
end

-- p: file x y vx vy life s0 s1 r g b a, optional drag, gravity, spin, rot
function P:Emit(p)
    if #self.live >= self.cap then return end
    local t = table.remove(self.free)
    if not t then
        t = self.frame:CreateTexture(nil, "OVERLAY")
        t:SetBlendMode("ADD")
    end
    if t.file ~= p.file then t:SetTexture(M.MEDIA .. p.file); t.file = p.file end
    t:SetRotation(p.rot or 0)
    p.t, p.age = t, 0
    t:SetPoint("CENTER", self.frame, self.origin, p.x, p.y)
    t:SetSize(math.max(.1, p.s0), math.max(.1, p.s0))
    t:SetVertexColor(p.r, p.g, p.b, p.a or 1)
    t:Show()
    self.live[#self.live + 1] = p
end

function P:Update(dt)
    local live = self.live
    for i = #live, 1, -1 do
        local p = live[i]
        p.age = p.age + dt
        local k = p.age / p.life
        if k >= 1 then
            p.t:Hide()
            self.free[#self.free + 1] = p.t
            live[i] = live[#live]
            live[#live] = nil
        else
            if p.drag then
                local d = math.exp(-p.drag * dt)
                p.vx, p.vy = p.vx * d, p.vy * d
            end
            if p.gravity then p.vy = p.vy - p.gravity * dt end
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            local s = math.max(.1, p.s0 + (p.s1 - p.s0) * k)
            p.t:SetPoint("CENTER", self.frame, self.origin, p.x, p.y)
            p.t:SetSize(s, s)
            p.t:SetAlpha((p.a or 1) * (1 - k * k))
            if p.spin then p.t:SetRotation((p.rot or 0) + p.spin * p.age) end
        end
    end
end
