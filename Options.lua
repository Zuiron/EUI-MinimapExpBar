-------------------------------------------------------------------------------
--  EUI-MinimapExpBar - Options
--  A section of our own in the EllesmereUI panel, through its official
--  plugin API (EllesmereUI.RegisterPlugin), the way ZulUI does it.
-------------------------------------------------------------------------------
local ADDON, M = ...
if not (EllesmereUI and EllesmereUI.RegisterPlugin) then return end

local function Apply() M.Refresh() end
local function Rebuild()
    if EllesmereUI.IsSearchPrebuild and EllesmereUI.IsSearchPrebuild() then return end
    if EllesmereUI.RefreshPage then EllesmereUI:RefreshPage(true) end
end

-------------------------------------------------------------------------------
--  Row builders: s = section of the settings, k = key in it
-------------------------------------------------------------------------------
local function Toggle(s, k, text, tip, off)
    return { type = "toggle", text = text, tooltip = tip, disabled = off,
        getValue = function() return M.db[s][k] and true or false end,
        setValue = function(v) M.db[s][k] = v and true or false; Apply() end }
end
local function Slider(s, k, text, lo, hi, step, tip, off)
    return { type = "slider", text = text, tooltip = tip, min = lo, max = hi, step = step, disabled = off,
        getValue = function() return M.db[s][k] end,
        setValue = function(v) M.db[s][k] = v; Apply() end }
end
local function Drop(s, k, text, values, order, tip, off)
    return { type = "dropdown", text = text, tooltip = tip, values = values, order = order, disabled = off,
        getValue = function() return M.db[s][k] end,
        setValue = function(v) M.db[s][k] = v; Apply() end }
end
local function Color(s, k, text, tip, off, theme)
    local alpha = M.defaults[s][k][4] ~= nil
    return { type = "colorpicker", text = text, tooltip = tip, hasAlpha = alpha, disabled = off,
        getValue = function() local c = M.db[s][k]; return c[1], c[2], c[3], alpha and (c[4] or 1) or 1 end,
        setValue = function(r, g, b, a)
            M.db[s][k] = { r, g, b, alpha and (a or 1) or nil }
            if theme then M.db.colors.theme = "custom" end
            Apply()
        end }
end
local function Blank() return EllesmereUI.BlankRowCfg() end

-- Keeps the running height, so a page is only a list of rows.
local function Page(parent, y0)
    local W, y = EllesmereUI.Widgets, y0
    local p = {}
    function p.Head(text) local _, h = W:SectionHeader(parent, text, y); y = y - h end
    function p.Row(a, b) local _, h = W:DualRow(parent, y, a, b or Blank()); y = y - h end
    function p.Tests()
        local _, h = W:WideTripleButton(parent, "Test XP", "Test Quest XP", "Test Level Up", y,
            function() M.Gain.Demo("kill") end, function() M.Gain.Demo("quest") end, function() M.Gain.Demo("level") end, 180)
        y = y - h
        _, h = W:WideDualButton(parent, "Test 2 Kills", "Test 6 XP Gains", y,
            function() M.Gain.Demo("double") end, function() M.Gain.Demo("queue") end, 180)
        y = y - h
    end
    function p.Wide(text, onClick)
        local _, h = W:WideButton(parent, text, y, onClick, 280)
        y = y - h
    end
    -- a line of plain text under a row
    function p.Note(text, r, g, b)
        if EllesmereUI.IsSearchPrebuild and EllesmereUI.IsSearchPrebuild() then return end
        local fs = parent:CreateFontString(nil, "OVERLAY")
        M.SetFont(fs, 12)
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 65, y - 8)
        local w = parent:GetWidth() or 0
        fs:SetWidth(w > 200 and w - 130 or 600)
        fs:SetJustifyH("LEFT"); fs:SetWordWrap(true); fs:SetSpacing(3)
        fs:SetText(text); fs:SetTextColor(r, g, b)
        y = y - math.ceil(fs:GetStringHeight()) - 20
    end
    function p.Height() return math.abs(y) + 20 end
    return p
end

local function PartsButton()
    return { type = "button", text = "Show All Parts of the Bar", width = 200, onClick = function()
        M.Bar.SetPreview(not M.Bar.preview)
    end }
end

local FX = { none = "None", flow = "Flowing Mist", energy = "Lightning", plasma = "Plasma Cells",
    stripes = "Candy Stripes", stars = "Starfield", twinkle = "Twinkling Stars", waves = "Liquid Waves" }
local FX_ORDER = { "none", "twinkle", "flow", "energy", "plasma", "stripes", "stars", "waves" }

-------------------------------------------------------------------------------
--  Pages
-------------------------------------------------------------------------------
local Build = {}

function Build.General(parent, y0)
    local p = Page(parent, y0)
    p.Head("MINIMAP EXP BAR")
    p.Row({ type = "toggle", text = "Enable",
            getValue = function() return M.db.enabled end,
            setValue = function(v) M.db.enabled = v and true or false; Apply() end },
        { type = "toggle", text = "Hide at Max Level",
            getValue = function() return M.db.hideAtMax end,
            setValue = function(v) M.db.hideAtMax = v and true or false; Apply() end })

    p.Head("MINIMAP SHAPE")
    local values, order = {}, {}
    for i, k in ipairs(M.Shape.ORDER) do values[k] = M.Shape.LABELS[k]; order[i] = k end
    p.Row({ type = "dropdown", text = "Shape", values = values, order = order, dropdownWidth = 230,
            tooltip = "Changes the shape in the EllesmereUI minimap settings too. The last two round only the top left and bottom right corner.",
            disabled = function() return not M.Shape.Available() end,
            disabledTooltip = "The EllesmereUI Minimap module is turned off.",
            getValue = function() return M.Shape.Get() end,
            setValue = function(v) M.Shape.Set(v); Rebuild() end },
        { type = "dropdown", text = "Rounded Corner Size", dropdownWidth = 170,
            values = { auto = "Automatic", [0] = "None", "Small", "Medium", "Large", "Extra Large" },
            order = M.Shape.Get():find("^leaf_") and { 1, 2, 3, 4 } or { "auto", 0, 1, 2, 3, 4 },
            tooltip = "Works on every shape except the circles. Automatic leaves a square map the way EllesmereUI or ZulUI draws it.",
            disabled = function() return not M.Shape.Available() or M.Shape.Get():find("circle") ~= nil end,
            disabledTooltip = "Circles have no corners.",
            getValue = function() return M.Shape.GetCorner() end,
            setValue = function(v) M.Shape.SetCorner(v) end })

    local zone = Toggle("shape", "zoneInside", "Keep Zone Text Inside the Map",
        "Sets EllesmereUI's Zone Text Style to Inside Map and Zone Position to Bottom, so the zone name does not cover the XP text. Turn this off to place it yourself. A hidden zone text stays hidden.",
        function() return not M.Shape.Available() end)
    p.Row(zone)

    p.Head("PREVIEW")
    p.Tests()
    p.Row({ type = "button", text = "Move the XP Bubble", width = 180, onClick = function()
            if EllesmereUI.OpenUnlockMode then EllesmereUI:OpenUnlockMode()
            elseif EllesmereUI.ToggleUnlockMode then EllesmereUI:ToggleUnlockMode()
            else M.Print("open Unlock Mode in EllesmereUI and drag \"XP Bubble\".") end
        end })
    p.Head("RESET")
    p.Wide("Reset Everything to Defaults", function()
        EllesmereUI:ShowConfirmPopup({
            title = "Reset Minimap Exp Bar",
            message = "Put every setting of Minimap Exp Bar back to its default, the minimap shape included? Your other addons and EllesmereUI's other settings are not changed.",
            confirmText = "Reset", cancelText = "Cancel",
            onConfirm = function()
                M.ResetAll()
                -- pages that were already opened still show the old values
                if EllesmereUI.InvalidateModulePageCache and EllesmereUI.GetPluginModuleKey then
                    for _, k in ipairs({ "General", "Bar", "Text", "Gains" }) do
                        EllesmereUI:InvalidateModulePageCache(EllesmereUI.GetPluginModuleKey(ADDON, k))
                    end
                end
                Rebuild()
            end,
        })
    end)
    return p.Height()
end

function Build.Layout(parent, y0)
    local p = Page(parent, y0)
    local function Square() local s = M.Shape.Get(); return not (s == "circle" or s == "textured_circle") end
    p.Head("BAR")
    p.Row(Slider("bar", "thickness", "Thickness", 4, 24, 1),
        Slider("bar", "pad", "Distance from Map", 0, 30, 1))
    p.Row(Drop("bar", "style", "Bar Style",
            { gloss = "Glossy", flat = "Flat", tube = "Glass Tube", metal = "Metal", neon = "Neon" },
            { "gloss", "flat", "tube", "metal", "neon" }),
        Slider("bar", "border", "Outline", 0, 5, .5))
    p.Row(Slider("bar", "cornerRound", "Bend at Square Corners", 0, 24, 1, "How softly the bar turns around a square corner.", function() return not Square() end),
        Toggle("bar", "roundEnds", "Rounded Ends"))
    p.Row(Toggle("bar", "reverse", "Fill the Other Way", "Fills counterclockwise, from the bottom right."),
        Drop("bar", "ticks", "Divider Marks", { [0] = "None", [10] = "Every 10%", [20] = "Every 5%" }, { 0, 10, 20 }))
    p.Row(Slider("bar", "opacity", "Opacity (%)", 10, 100, 5),
        Drop("bar", "detail", "Smoothness", { "Low", "Normal", "High" }, { 1, 2, 3 }, "How finely the bar is drawn. Low is lightest on your computer."))

    p.Head("GAP FOR THE TEXT")
    local function Auto() return M.db.bar.gapAuto end
    p.Row(Toggle("bar", "gapAuto", "Fit the Gap to the Text", "The opening at the bottom grows and shrinks with the text."),
        Slider("bar", "gapExtra", "Extra Space", -40, 80, 2, nil, function() return not Auto() end))
    p.Row(Slider("bar", "gap", "Gap Width", 0, 260, 2, "Used when the gap does not follow the text, or the text is off.",
        function() return Auto() and M.db.text.show end))
    return p.Height()
end

function Build.Colors(parent, y0)
    local p = Page(parent, y0)
    local themes, order = { custom = "Custom" }, {}
    for i, k in ipairs(M.THEME_ORDER) do themes[k] = M.THEMES[k][1]; order[i] = k end
    order[#order + 1] = "custom"
    local function mode(...)
        local want = { ... }
        return function()
            for _, m in ipairs(want) do if M.db.colors.mode == m then return false end end
            return true
        end
    end
    p.Head("THEME")
    p.Row({ type = "dropdown", text = "Color Theme", values = themes, order = order,
            tooltip = "Sets the bar, glow, orb and bubble colors together. You can change any of them afterwards.",
            getValue = function() return M.db.colors.theme end,
            setValue = function(v) if v ~= "custom" then M.ApplyTheme(v) else M.db.colors.theme = v end; Apply(); Rebuild() end },
        { type = "dropdown", text = "Fill Color", values = { gradient = "Gradient", solid = "One Color", class = "Class Color", rainbow = "Moving Rainbow" },
            order = { "gradient", "solid", "class", "rainbow" },
            getValue = function() return M.db.colors.mode end,
            setValue = function(v) M.db.colors.mode = v; Apply(); Rebuild() end })
    p.Row(PartsButton())
    p.Head("BAR COLORS")
    p.Row(Color("colors", "fill1", "Fill (Start)", nil, mode("gradient", "solid"), true),
        Color("colors", "fill2", "Fill (End)", nil, mode("gradient"), true))
    p.Row(Color("colors", "quest", "Finished Quests"), Color("colors", "rested", "Rested"))
    p.Row(Color("colors", "track", "Background"), Color("colors", "border", "Outline"))
    p.Head("EFFECT COLORS")
    p.Row(Color("colors", "fx", "Fill Effect", nil, nil, true), Color("colors", "trackFx", "Empty Part Effect", nil, nil, true))
    p.Row(Color("colors", "questFx", "Finished Quests Effect"), Color("colors", "restedFx", "Rested Effect"))
    p.Row(Color("colors", "glow", "Glow", nil, mode("gradient", "solid"), true), Color("colors", "head", "Bright Tip", nil, nil, true))
    return p.Height()
end

function Build.Effects(parent, y0)
    local p = Page(parent, y0)
    local function NoFill() return M.db.fx.fill == "none" end
    local function NoTrack() return M.db.fx.track == "none" end
    p.Head("PREVIEW")
    p.Row({ type = "label", text = "See every effect at once",
            tooltip = "Shows a sample bar with some fill, finished quests, rested and an empty part. It ends when you close the settings or gain XP." },
        PartsButton())
    p.Head("FILL ANIMATION")
    p.Row(Drop("fx", "fill", "Effect", FX, FX_ORDER), Slider("fx", "fillAlpha", "Strength (%)", 5, 100, 5, nil, NoFill))
    p.Row(Slider("fx", "fillSpeed", "Speed (%)", 0, 300, 10, nil, NoFill), Slider("fx", "fillScale", "Pattern Size (%)", 40, 250, 10, nil, NoFill))
    p.Row(Toggle("fx", "fillDouble", "Second Layer", "Adds a larger copy drifting the other way, for depth.", NoFill))
    for _, part in ipairs({ { "quest", "FINISHED QUESTS ANIMATION" }, { "rested", "RESTED ANIMATION" } }) do
        local k = part[1]
        local function None() return M.db.fx[k] == "none" end
        p.Head(part[2])
        p.Row(Drop("fx", k, "Effect", FX, FX_ORDER), Slider("fx", k .. "Alpha", "Strength (%)", 5, 100, 5, nil, None))
        p.Row(Slider("fx", k .. "Speed", "Speed (%)", 0, 300, 10, nil, None))
    end
    p.Head("EMPTY PART ANIMATION")
    p.Row(Drop("fx", "track", "Effect", FX, FX_ORDER, "Only shows where the bar is still empty: past your XP, finished quests and rested XP. When those reach the end of the bar, there is nothing left to see."), Slider("fx", "trackAlpha", "Strength (%)", 5, 100, 5, nil, NoTrack))
    p.Row(Slider("fx", "trackSpeed", "Speed (%)", 0, 300, 10, nil, NoTrack))
    p.Head("LIGHT")
    p.Row(Slider("fx", "glow", "Glow (%)", 0, 100, 5), Toggle("fx", "breathe", "Breathing Glow", nil, function() return M.db.fx.glow == 0 end))
    p.Row(Toggle("fx", "head", "Bright Tip"), Slider("fx", "headSize", "Tip Size (%)", 40, 200, 10, nil, function() return not M.db.fx.head end))
    p.Row(Toggle("fx", "sheen", "Running Light"), Slider("fx", "sheenEvery", "Every (Seconds)", 2, 20, 1, nil, function() return not M.db.fx.sheen end))
    p.Row(Slider("fx", "sparkles", "Sparkles (%)", 0, 200, 10), Drop("fx", "fps", "Bar Animation Rate", { [20] = "20 FPS", [30] = "30 FPS", [60] = "60 FPS", [144] = "144 FPS" }, { 20, 30, 60, 144 },
        "Lower is lighter on your computer. Orbs and bubbles always run at full speed."))
    return p.Height()
end

function Build.Text(parent, y0)
    local p = Page(parent, y0)
    local fonts, order = { auto = "Match ZulUI / EllesmereUI" }, { "auto" }
    local lsm = M.LSM()
    for _, name in ipairs(lsm and lsm:List("font") or {}) do fonts[name] = name; order[#order + 1] = name end
    local function Off() return not M.db.text.show end
    p.Head("TEXT")
    p.Row(Toggle("text", "show", "Show the Text"), Toggle("text", "hover", "Only on Mouseover", nil, Off))
    p.Row(Drop("text", "font", "Font", fonts, order, "Also used by the XP bubble."), Slider("text", "size", "Size", 7, 24, 1, "The text shrinks by itself when it would be wider than the map.", Off))
    p.Row(Drop("text", "outline", "Font Outline", { [""] = "None", OUTLINE = "Thin", THICKOUTLINE = "Thick" }, { "", "OUTLINE", "THICKOUTLINE" }, nil, Off),
        Slider("text", "offset", "Move Down", -30, 40, 1, nil, Off))
    p.Row(Slider("text", "decimals", "Decimals", 0, 2, 1, nil, Off), Toggle("text", "tooltip", "Details on Mouseover", "Hover the text for exact numbers, experience per hour and time to level."))
    p.Head("WHAT IT SHOWS")
    p.Row(Toggle("text", "quest", "Finished Quests (? 19%)", "The experience of all quests you have finished but not handed in.", Off),
        Toggle("text", "rested", "Rested (Zz 150%)", nil, Off))
    p.Row(Toggle("text", "zero", "Show Them at 0%", nil, Off))
    p.Head("TEXT COLORS")
    p.Row(Color("text", "color", "Experience"), Color("text", "colorQuest", "Finished Quests"))
    p.Row(Color("text", "colorRest", "Rested"))
    return p.Height()
end

function Build.Bubble(parent, y0)
    local p = Page(parent, y0)
    local function Off() return not M.db.bubble.show end
    p.Head("PREVIEW"); p.Tests()
    p.Head("XP BUBBLE")
    p.Row(Toggle("bubble", "show", "Show the Bubble"), Drop("bubble", "style", "Style", { speech = "Speech Bubble", pill = "Rounded Box", text = "Text Only" }, { "speech", "pill", "text" }, nil, Off))
    p.Row(Slider("bubble", "scale", "Size (%)", 50, 200, 5, nil, Off), Slider("bubble", "time", "Time on Screen (%)", 50, 300, 10, nil, Off))
    p.Row(Toggle("bubble", "countUp", "Count Up", nil, Off), Toggle("bubble", "percent", "Show Percent of Level", nil, Off))
    p.Row(Drop("bubble", "gameText", "Game's Own XP Text", { show = "Show (Game Default)", brief = "Hide Briefly", always = "Hide All World Text" }, { "show", "brief", "always" },
        "The purple XP text of the game. It shares one size setting with damage numbers. Hide Briefly removes both for a few seconds after each gain. Hide All World Text removes both all the time.", Off),
        Slider("bubble", "gameTextTime", "Hide For (Seconds)", 1, 8, .2, "Used by Hide Briefly. Lower brings damage numbers back sooner.",
            function() return Off() or M.db.bubble.gameText ~= "brief" end))
    p.Note("Warning: hiding the game's XP text temporarily disables combat text (damage and healing numbers) after each XP gain. Hide All World Text disables it all the time.", 1, .25, .25)
    p.Row(Toggle("bubble", "icon", "Orb Icon", nil, Off), Toggle("bubble", "chip", "Show the x3", "How many gains the bubble holds.", Off))
    p.Row({ type = "slider", text = "Position X", min = -900, max = 900, step = 1, disabled = Off,
            tooltip = "From the center of the screen, where your character stands. You can also drag \"XP Bubble\" in Unlock Mode.",
            getValue = function() local q = M.db.bubble.pos; return q and q.point == "CENTER" and math.floor(q.x + .5) or 0 end,
            setValue = function(v)
                local q = M.db.bubble.pos
                M.db.bubble.pos = { point = "CENTER", relPoint = "CENTER", x = v, y = q and q.point == "CENTER" and q.y or 130 }
                M.Gain.PlaceHost()
            end },
        { type = "slider", text = "Position Y", min = -500, max = 500, step = 1, disabled = Off,
            getValue = function() local q = M.db.bubble.pos; return q and q.point == "CENTER" and math.floor(q.y + .5) or 130 end,
            setValue = function(v)
                local q = M.db.bubble.pos
                M.db.bubble.pos = { point = "CENTER", relPoint = "CENTER", x = q and q.point == "CENTER" and q.x or 0, y = v }
                M.Gain.PlaceHost()
            end })
    p.Head("BUBBLE COLORS")
    p.Row(Color("bubble", "bg", "Background"), Color("bubble", "border", "Border", nil, nil, true))
    p.Row(Color("bubble", "text", "Amount"), Color("bubble", "sub", "Small Text"))
    return p.Height()
end

function Build.Orbs(parent, y0)
    local p = Page(parent, y0)
    local function Off() return not M.db.orbs.show end
    p.Head("PREVIEW"); p.Tests()
    p.Head("XP ORBS")
    p.Row(Toggle("orbs", "show", "Show the Orbs"), Drop("orbs", "style", "Style",
        { orb = "Orb", bubble = "Bubble", star = "Star", crystal = "Crystal", flame = "Wisp" }, { "orb", "bubble", "star", "crystal", "flame" }, nil, Off))
    p.Row(Slider("orbs", "min", "Fewest Orbs", 1, 20, 1, "For a tiny gain. Bigger gains send more.", Off), Slider("orbs", "max", "Most Orbs", 1, 30, 1, nil, Off))
    p.Row(Slider("orbs", "size", "Size", 6, 40, 1, nil, Off), Slider("orbs", "speed", "Flight Speed (%)", 40, 250, 10, nil, Off))
    p.Row(Drop("orbs", "path", "Flight Path", { arc = "Sweeping Curve", swirl = "Swirl", direct = "Straight" }, { "arc", "swirl", "direct" }, nil, Off),
        Slider("orbs", "trail", "Trail Length", 0, 32, 1, nil, Off))
    p.Row(Slider("orbs", "glow", "Glow (%)", 0, 100, 5, nil, Off), Slider("orbs", "impact", "Impact (%)", 0, 200, 10, "The burst and ripple when an orb hits the bar.", Off))
    p.Head("ORB COLORS")
    p.Row(Color("orbs", "color1", "Color 1", nil, Off, true), Color("orbs", "color2", "Color 2", nil, Off, true))
    p.Row(Toggle("orbs", "questColor", "Gold Orbs for Quests", "Quest rewards use the quest text color.", Off))
    return p.Height()
end

function Build.Flow(parent, y0)
    local p = Page(parent, y0)
    local function Off() return not M.db.level.show end
    p.Head("PREVIEW"); p.Tests()
    p.Head("LEVEL UP")
    p.Row(Toggle("level", "show", "Level Up Celebration"), Toggle("level", "banner", "Level Up Bubble", nil, Off))
    p.Row(Slider("level", "burst", "Burst (%)", 0, 200, 10, nil, Off), Color("level", "color", "Color", nil, Off))
    p.Head("QUEUE")
    local function Combined() return M.db.queue.combine end
    p.Row(Toggle("queue", "combine", "Combine Gains in One Bubble", "Gains that arrive together, or while a bubble is still playing, share one bubble with a x3 beside it. Off: every gain gets a bubble of its own."),
        Toggle("queue", "afterCombat", "Wait Until Combat Ends", "XP earned in a fight is saved up. The bubble, the orbs and the bar play it all once you are out of combat."))
    p.Row(Toggle("queue", "catchUp", "Speed Up When Busy", "Animations play faster while several gains are waiting.", Combined),
        Slider("queue", "max", "Longest Queue", 1, 30, 1, "Beyond this, new gains are added to the last one waiting.", Combined))
    p.Row(Slider("queue", "fill", "Bar Fill Speed (%)", 30, 300, 10))
    p.Head("SOUND")
    local function Quiet() return not M.db.sound.on end
    p.Row(Toggle("sound", "on", "Sound Effects", "A rising note for each orb that lands, and a flourish on level up."),
        { type = "dropdown", text = "Sound Style", disabled = Quiet,
            tooltip = "Picking one plays a short sample.",
            values = { chime = "Soft Chimes", box = "Enchanted Music Box", wand = "Wand Sparks", spell = "Spellbook",
                harp = "Starlight Harp", brew = "Bubbling Cauldron" },
            order = { "chime", "box", "wand", "spell", "harp", "brew" },
            getValue = function() return M.db.sound.style end,
            setValue = function(v) M.db.sound.style = v; M.TasteSound() end })
    p.Row(Toggle("sound", "pop", "Bubble Sound", "Plays the moment the XP bubble appears.", Quiet),
        Toggle("sound", "cast", "Spell Cast Sound", "Plays when the orbs burst out of the bubble.", Quiet))
    p.Row({ type = "button", text = "Play a Sample", width = 180, onClick = M.TasteSound },
        Drop("sound", "channel", "Volume Channel", { Master = "Master", SFX = "Effects", Dialog = "Dialog", Ambience = "Ambience" }, { "Master", "SFX", "Dialog", "Ambience" }, "The game volume slider the sounds follow.", Quiet))
    return p.Height()
end

-------------------------------------------------------------------------------
--  Registration
-------------------------------------------------------------------------------
local PAGES = {
    General = Build.General, Layout = Build.Layout, Colors = Build.Colors, Effects = Build.Effects,
    Text = Build.Text, Bubble = Build.Bubble, Orbs = Build.Orbs, ["Level Up and Queue"] = Build.Flow,
}
local function BuildPage(page, parent, y) return PAGES[page](parent, y) end
local function Reset(...)
    local names = { ... }
    return function() M.ResetSection(unpack(names)); Apply(); M.Gain.PlaceHost() end
end

EllesmereUI.RegisterPlugin(ADDON, {
    label = "Minimap Exp Bar",
    position = "top",
    modules = {
        { key = "General", title = "General", description = "Turn the bar on, pick the minimap shape and try the effects.",
          pages = { "General" }, buildPage = BuildPage },
        { key = "Bar", title = "Bar", description = "Size, colors and animated effects of the bar around the minimap.",
          pages = { "Layout", "Colors", "Effects" }, buildPage = BuildPage, onReset = Reset("bar", "colors", "fx") },
        { key = "Text", title = "Text", description = "The percentages in the gap at the bottom.",
          pages = { "Text" }, buildPage = BuildPage, onReset = Reset("text") },
        { key = "Gains", title = "XP Gains", description = "The bubble by your character, the flying orbs, level ups and the queue.",
          pages = { "Bubble", "Orbs", "Level Up and Queue" }, buildPage = BuildPage, onReset = Reset("bubble", "orbs", "level", "queue", "sound") },
    },
})

if EllesmereUI.RegisterOnHide then
    EllesmereUI:RegisterOnHide(function() if M.Bar.preview then M.Bar.SetPreview(false) end end)
end

-- The bubble gets a mover in EllesmereUI's Unlock Mode.
if EllesmereUI.RegisterUnlockElements and EllesmereUI.MakeUnlockElement then
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:SetScript("OnEvent", function()
        EllesmereUI:RegisterUnlockElements({
            EllesmereUI.MakeUnlockElement({
                key = "EUI-MinimapExpBar_Bubble", label = "XP Bubble", group = "Minimap Exp Bar", order = 910,
                noResize = true, noSpecLayout = true,
                isHidden = function() return not (M.db.enabled and M.db.bubble.show) end,
                getFrame = function() return M.Gain.Host() end,
                getSize = function()
                    local h = M.Gain.Host()
                    if h then return h:GetSize() end
                    return 150, 44
                end,
                savePos = function(_, point, relPoint, x, y)
                    if not point then return end
                    M.db.bubble.pos = { point = point, relPoint = relPoint, x = x, y = y }
                    if not (EllesmereUI.IsUnlockModeActive and EllesmereUI:IsUnlockModeActive()) then M.Gain.PlaceHost() end
                end,
                loadPos = function()
                    local p = M.db.bubble.pos
                    if type(p) == "table" and p.point then return { point = p.point, relPoint = p.relPoint, x = p.x, y = p.y } end
                end,
                clearPos = function() M.db.bubble.pos = false; M.Gain.PlaceHost() end,
                applyPos = function() M.Gain.PlaceHost() end,
                elementOptions = { module = EllesmereUI.GetPluginModuleKey and EllesmereUI.GetPluginModuleKey(ADDON, "Gains"), page = "Bubble" },
            }),
        }, ADDON)
    end)
end
