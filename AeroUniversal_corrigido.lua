-- Aero Universal v4 (Roblox, pensado para Delta mobile)
-- ESP, itens, mira, gatilho, hitbox, mover, tela/FPS, jogadores, servidor, salvar config
local env = (getgenv and getgenv()) or _G
if env.AeroUnload then pcall(env.AeroUnload) end

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui          = game:GetService("CoreGui")
local Workspace        = game:GetService("Workspace")
local Lighting         = game:GetService("Lighting")
local VirtualUser      = game:GetService("VirtualUser")
local HttpService      = game:GetService("HttpService")
local TeleportService  = game:GetService("TeleportService")
local Stats            = game:GetService("Stats")

local LP = Players.LocalPlayer

-- funcoes opcionais do executor (nil quando o Delta nao oferece)
local execWrite, execRead, execIsFile = writefile, readfile, isfile
local execRequest = request or http_request
local execClick = mouse1click

---------------------------------------------------------------- configuracao
local Defaults = {
    -- ESP
    ESP = true, Chams = true, Box = true, Names = true, Distance = true, Health = true,
    Skeleton = false, Tracers = false, NPCs = false, ShowTeam = true, ESPMaxDist = 2000,
    DeadESPMode = "Vermelho", Theme = "Vermelho",
    -- Itens
    ItemESP = false, ItemPrompts = true, ItemTools = true, ItemFilter = "", ItemMaxDist = 300,
    -- Mira
    Aimbot = true, ShowFOV = true, WallCheck = true, TeamCheck = true, Sticky = true,
    AimPart = "Head", AimMode = "Hold", AimAlways = false,
    AimFOV = 150, Smooth = 0.25, Prediction = 0, AimMaxDist = 1000,
    Trigger = false, TrigDelay = 0.12,
    Hitbox = false, HitboxSize = 6,
    -- Mover
    Speed = false, SpeedValue = 32, Fly = false, FlySpeed = 60, InfJump = false, Noclip = false,
    -- Camera / extra
    Fullbright = false, CamFOVOn = false, CamFOV = 90, AntiAFK = true,
    ZoomFree = false, ZoomMax = 500, Force3rd = false, ThirdDist = 12,
    -- Tela / FPS
    FPSCounter = true, Boost = false, BoostTex = false, LowGfx = false,
    Stretch = false, StretchY = 0.7, StretchComp = "Mult",
    -- Botao de mirar e menu
    AimBtnShow = true, AimBtnEdit = false, AimBtnSize = 90, AimBtnAlpha = 0.25,
    BtnPreset = "Dir meio", BtnX = 0.92, BtnY = 0.5, MenuScale = 1,
    MenuBtnX = 0.05, MenuBtnY = 0.08,
}
local Transient = { AimBtnEdit = true }   -- nunca salvo em arquivo

local Ranges = {
    ESPMaxDist = { 100, 5000 }, ItemMaxDist = { 50, 3000 },
    AimFOV = { 25, 600 }, Smooth = { 0.05, 1 }, Prediction = { 0, 0.3 }, AimMaxDist = { 100, 5000 },
    TrigDelay = { 0.02, 1 }, HitboxSize = { 2, 30 },
    SpeedValue = { 16, 200 }, FlySpeed = { 20, 200 },
    CamFOV = { 40, 120 }, ZoomMax = { 10, 2000 }, ThirdDist = { 1, 60 },
    StretchY = { 0.4, 1 }, AimBtnSize = { 50, 200 }, AimBtnAlpha = { 0, 0.9 },
    BtnX = { 0.03, 0.97 }, BtnY = { 0.03, 0.97 }, MenuScale = { 0.6, 1.5 },
    MenuBtnX = { 0.02, 0.98 }, MenuBtnY = { 0.02, 0.98 },
}
local Options = {
    AimPart = { "Head", "Torso", "Root", "Auto" },
    AimMode = { "Hold", "Toggle" },
    StretchComp = { "Off", "Mult", "Div" },
    BtnPreset = { "Dir meio", "Dir baixo", "Dir cima", "Esq meio", "Esq baixo", "Livre" },
    DeadESPMode = { "Vermelho", "Cinza", "Ocultar" },
    Theme = { "Vermelho", "Azul", "Roxo", "Verde", "Laranja", "Branco" },
}
local BTN_PRESETS = {
    ["Dir meio"] = Vector2.new(0.92, 0.50), ["Dir baixo"] = Vector2.new(0.92, 0.78),
    ["Dir cima"] = Vector2.new(0.92, 0.25), ["Esq meio"] = Vector2.new(0.08, 0.50),
    ["Esq baixo"] = Vector2.new(0.08, 0.78),
}

local Config = {}
for k, v in pairs(Defaults) do Config[k] = v end

---------------------------------------------------------------- funcoes puras (testadas fora do jogo)
local function round2(v) return math.floor(v * 100 + 0.5) / 100 end

-- `filter` ja vem em minusculas; busca literal, sem padroes
local function matchesFilter(name, filter)
    if filter == "" then return false end
    return string.find(string.lower(name), filter, 1, true) ~= nil
end

-- converte uma coordenada Y de tela conforme o modo de compensacao do stretch
local function stretchY(y, cy, mode, k)
    if mode == "Mult" then return cy + (y - cy) * k end
    if mode == "Div" then return cy + (y - cy) / k end
    return y
end

-- o CFrame da camera continua esticado de um frame anterior? (UpVector deixa de ter tamanho 1)
local function needsStretchUndo(upMagnitude) return math.abs(upMagnitude - 1) > 0.02 end

local function formatStats(fps, ping)
    local s = ("FPS %d"):format(math.floor(fps + 0.5))
    if ping then s = s .. (" | Ping %dms"):format(math.floor(ping + 0.5)) end
    return s
end

-- escolhe um servidor publico com vaga, diferente do atual (formato da API games.roblox.com)
local function pickServer(data, jobId, rand)
    if type(data) ~= "table" or type(data.data) ~= "table" then return nil end
    local ok = {}
    for _, s in ipairs(data.data) do
        if type(s) == "table" and type(s.id) == "string" and s.id ~= jobId then
            local playing, maxP = tonumber(s.playing), tonumber(s.maxPlayers)
            if playing and maxP and playing < maxP then ok[#ok + 1] = s.id end
        end
    end
    if #ok == 0 then return nil end
    return ok[rand(1, #ok)]
end

-- aplica valores salvos sobre `cfg`, validando tipo, faixa e opcoes; devolve quantos entraram
local function mergeConfig(cfg, loaded, defaults, ranges, options, transient)
    if type(loaded) ~= "table" then return 0 end
    local n = 0
    for k, dv in pairs(defaults) do
        local v = loaded[k]
        if not transient[k] and type(v) == type(dv) then
            local ok = true
            if type(v) == "number" then
                if v ~= v or v == math.huge or v == -math.huge then
                    ok = false
                elseif ranges[k] then
                    v = math.clamp(v, ranges[k][1], ranges[k][2])
                end
            elseif type(v) == "string" then
                if options[k] and not table.find(options[k], v) then ok = false end
                if #v > 60 then ok = false end
            end
            if ok then cfg[k] = v; n = n + 1 end
        end
    end
    return n
end

if env.AERO_TEST then
    env.AeroPure = {
        round2 = round2, matchesFilter = matchesFilter, stretchY = stretchY,
        needsStretchUndo = needsStretchUndo, formatStats = formatStats,
        pickServer = pickServer, mergeConfig = mergeConfig,
        Config = Config, Defaults = Defaults, Ranges = Ranges, Options = Options, Transient = Transient,
    }
end

---------------------------------------------------------------- tema
local T = {
    bg = Color3.fromRGB(10, 10, 12), row = Color3.fromRGB(22, 22, 27), rowOff = Color3.fromRGB(48, 48, 56),
    red = Color3.fromRGB(220, 30, 45), redDark = Color3.fromRGB(120, 14, 26), redLine = Color3.fromRGB(60, 16, 22),
    text = Color3.fromRGB(235, 235, 238), dim = Color3.fromRGB(140, 140, 150),
    friend = Color3.fromRGB(90, 170, 255), enemy = Color3.fromRGB(255, 60, 70),
    white = Color3.new(1, 1, 1), black = Color3.new(0, 0, 0),
    item = Color3.fromRGB(255, 205, 70), itemName = Color3.fromRGB(210, 130, 255),
    deadGray = Color3.fromRGB(155, 155, 165),
}
local RED_HEX = "#DC1E2D"
local Root

local ThemePalettes = {
    Vermelho = { red = Color3.fromRGB(220, 30, 45), redDark = Color3.fromRGB(120, 14, 26), redLine = Color3.fromRGB(60, 16, 22) },
    Azul     = { red = Color3.fromRGB(38, 139, 255), redDark = Color3.fromRGB(18, 74, 133), redLine = Color3.fromRGB(16, 38, 64) },
    Roxo     = { red = Color3.fromRGB(168, 85, 247), redDark = Color3.fromRGB(84, 37, 138), redLine = Color3.fromRGB(40, 20, 61) },
    Verde    = { red = Color3.fromRGB(32, 184, 121), redDark = Color3.fromRGB(18, 107, 73), redLine = Color3.fromRGB(16, 59, 45) },
    Laranja  = { red = Color3.fromRGB(242, 140, 40), redDark = Color3.fromRGB(145, 74, 18), redLine = Color3.fromRGB(74, 43, 19) },
    Branco   = { red = Color3.fromRGB(205, 209, 220), redDark = Color3.fromRGB(83, 90, 108), redLine = Color3.fromRGB(48, 53, 66) },
}

local function colorHex(c)
    return ("#%02X%02X%02X"):format(
        math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
    )
end

local function applyTheme(name)
    local palette = ThemePalettes[name] or ThemePalettes.Vermelho
    local oldRed, oldDark, oldLine, oldHex = T.red, T.redDark, T.redLine, RED_HEX
    T.red, T.redDark, T.redLine = palette.red, palette.redDark, palette.redLine
    RED_HEX = colorHex(T.red)

    if not Root then return end
    local function recolor(c)
        if c == oldRed then return T.red end
        if c == oldDark then return T.redDark end
        if c == oldLine then return T.redLine end
        return c
    end

    for _, obj in ipairs(Root:GetDescendants()) do
        if obj:IsA("GuiObject") then
            obj.BackgroundColor3 = recolor(obj.BackgroundColor3)
        end
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            obj.TextColor3 = recolor(obj.TextColor3)
            if obj.RichText then
                obj.Text = obj.Text:gsub(oldHex, RED_HEX):gsub("#FF8A94", RED_HEX)
            end
        end
        if obj:IsA("UIStroke") then
            obj.Color = recolor(obj.Color)
        elseif obj:IsA("ScrollingFrame") then
            obj.ScrollBarImageColor3 = recolor(obj.ScrollBarImageColor3)
        elseif obj:IsA("UIGradient") then
            obj.Color = ColorSequence.new(T.redDark, T.bg)
        end
    end
end
applyTheme(Config.Theme)

---------------------------------------------------------------- base
local conns = {}
local alive = true

local function corner(o, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r)
    c.Parent = o
end

local function stroke(o, color, thick, alpha)
    local s = Instance.new("UIStroke")
    s.Color = color
    s.Thickness = thick
    s.Transparency = alpha or 0
    s.Parent = o
    return s
end

local function getGuiParent()
    local ok, h = pcall(function() return gethui and gethui() end)
    if ok and h then return h end
    return CoreGui
end

Root = Instance.new("ScreenGui")
Root.Name = "AeroUI"
Root.ResetOnSpawn = false
Root.IgnoreGuiInset = true
Root.DisplayOrder = 999
pcall(function() Root.Parent = getGuiParent() end)
if not Root.Parent then Root.Parent = LP:WaitForChild("PlayerGui") end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end

-- arrasta `target` ao segurar `handle`; canDrag decide se pode agora; onEnd roda ao soltar
local function makeDraggable(handle, target, canDrag, onEnd)
    local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
    conns[#conns + 1] = handle.InputBegan:Connect(function(i)
        if isPress(i) and (not canDrag or canDrag()) then
            dragging, dragInput, dragStart, startPos = true, i, i.Position, target.Position
            local c
            c = i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    c:Disconnect()
                    if onEnd then onEnd() end
                end
            end)
        end
    end)
    conns[#conns + 1] = UserInputService.InputChanged:Connect(function(i)
        if dragging and (i == dragInput or i.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = i.Position - dragStart
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

---------------------------------------------------------------- estado compartilhado
local hbOrig = setmetatable({}, { __mode = "k" })   -- parte -> propriedades originais (hitbox)
local Items = {}                                    -- instancia -> {part, text, kind}
local itemGen = 0
local spectating = nil
local statusSet = function() end

---------------------------------------------------------------- entidades
local NPCSet = {}
local npcScanned = false

local function considerNPC(inst)
    if inst:IsA("Humanoid") then
        local m = inst.Parent
        if m and m:IsA("Model") and m ~= LP.Character and not Players:GetPlayerFromCharacter(m) then
            NPCSet[m] = true
        end
    end
end

local function listEntities()
    local out = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character then out[#out + 1] = { model = p.Character, player = p } end
    end
    if Config.NPCs then
        for m in pairs(NPCSet) do
            if m:IsDescendantOf(Workspace) then out[#out + 1] = { model = m }
            else NPCSet[m] = nil end
        end
    end
    return out
end

local function entityInfo(m, includeDead)
    local hum = m:FindFirstChildOfClass("Humanoid")
    local dead = hum ~= nil and hum.Health <= 0
    if dead and not includeDead then return end
    local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
    if not root then return end
    return hum, root, dead
end

local function isTeammate(e)
    if not Config.TeamCheck or not e.player then return false end
    local p = e.player
    if p.Neutral or LP.Neutral then return false end
    return p.Team ~= nil and p.Team == LP.Team
end

-- projecao em pixels de viewport; compensa o stretch conforme Config.StretchComp
local function toScreen(cam, pos)
    local v = cam:WorldToViewportPoint(pos)
    local y = v.Y
    if Config.Stretch then
        y = stretchY(y, cam.ViewportSize.Y / 2, Config.StretchComp, Config.StretchY)
    end
    return Vector2.new(v.X, y), v.Z > 0
end

---------------------------------------------------------------- ESP de jogadores
local ESPObjects = {}

local function newLine(parent)
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.BorderSizePixel = 0
    f.Visible = false
    f.Parent = parent
    return f
end

local function setLine(f, a, b, color, thick)
    local d = b - a
    f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
    f.Size = UDim2.fromOffset(d.Magnitude, thick)
    f.Rotation = math.deg(math.atan2(d.Y, d.X))
    f.BackgroundColor3 = color
    f.Visible = true
end

local R15 = {
    {"Head","UpperTorso"},{"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"},{"LeftUpperArm","LeftLowerArm"},{"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"},{"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
    {"LowerTorso","LeftUpperLeg"},{"LeftUpperLeg","LeftLowerLeg"},{"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"},{"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
}
local R6 = {
    {"Head","Torso"},{"Torso","Left Arm"},{"Torso","Right Arm"},{"Torso","Left Leg"},{"Torso","Right Leg"},
}

local function makeESP(m)
    local o = {}
    local hl = Instance.new("Highlight")
    hl.FillTransparency = 0.6
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = m
    hl.Enabled = false
    hl.Parent = Root
    o.hl = hl

    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.Parent = Root
    o.boxStroke = stroke(box, T.enemy, 1.5)
    o.box = box

    local lbl = Instance.new("TextLabel")
    lbl.AnchorPoint = Vector2.new(0.5, 1)
    lbl.Size = UDim2.fromOffset(220, 16)
    lbl.BackgroundTransparency = 1
    lbl.TextStrokeTransparency = 0
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.Visible = false
    lbl.Parent = Root
    o.label = lbl

    local hb = Instance.new("Frame")
    hb.BackgroundColor3 = T.black
    hb.BorderSizePixel = 0
    hb.Visible = false
    hb.Parent = Root
    local hf = Instance.new("Frame")
    hf.BorderSizePixel = 0
    hf.Visible = false
    hf.Parent = Root
    o.hpBack, o.hpFill = hb, hf

    o.tracer = newLine(Root)
    o.bones = {}
    for i = 1, #R15 do o.bones[i] = newLine(Root) end

    ESPObjects[m] = o
    return o
end

local function hide2D(o)
    o.box.Visible = false
    o.label.Visible = false
    o.hpBack.Visible = false
    o.hpFill.Visible = false
    o.tracer.Visible = false
    for _, b in ipairs(o.bones) do b.Visible = false end
end

local function hideESP(o)
    o.hl.Enabled = false
    hide2D(o)
end

local function destroyESP(m)
    local o = ESPObjects[m]
    if not o then return end
    o.hl:Destroy(); o.box:Destroy(); o.label:Destroy()
    o.hpBack:Destroy(); o.hpFill:Destroy(); o.tracer:Destroy()
    for _, b in ipairs(o.bones) do b:Destroy() end
    ESPObjects[m] = nil
end

-- pontos de cima e de baixo do modelo; com a hitbox aumentada o GetBoundingBox cresceria junto
local function verticalExtent(m, root)
    if hbOrig[root] and root.Parent == m then
        local minY, maxY = math.huge, -math.huge
        for _, ch in ipairs(m:GetChildren()) do
            if ch ~= root and ch:IsA("BasePart") then
                local hy, py = ch.Size.Y / 2, ch.Position.Y
                if py + hy > maxY then maxY = py + hy end
                if py - hy < minY then minY = py - hy end
            end
        end
        if minY < maxY then
            local p = root.Position
            return Vector3.new(p.X, maxY, p.Z), Vector3.new(p.X, minY, p.Z)
        end
    end
    local cf, size = m:GetBoundingBox()
    return cf.Position + Vector3.new(0, size.Y / 2, 0), cf.Position - Vector3.new(0, size.Y / 2, 0)
end

local function drawESP(o, e, hum, root, dist, friendly, cam, dead)
    local m = e.model
    local col
    if dead then
        col = Config.DeadESPMode == "Cinza" and T.deadGray or T.enemy
    else
        col = friendly and T.friend or T.enemy
    end
    o.hl.Enabled = Config.Chams
    o.hl.FillColor, o.hl.OutlineColor = col, col

    local topW, botW = verticalExtent(m, root)
    local top, topOk = toScreen(cam, topW)
    local bot, botOk = toScreen(cam, botW)
    if not (topOk and botOk) then hide2D(o) return end

    local h = math.abs(bot.Y - top.Y)
    local w = h * 0.55
    local cx = (top.X + bot.X) / 2
    local x, y = cx - w / 2, math.min(top.Y, bot.Y)

    o.box.Visible = Config.Box
    o.box.Position = UDim2.fromOffset(x, y)
    o.box.Size = UDim2.fromOffset(w, h)
    o.boxStroke.Color = col

    local parts = {}
    if Config.Names then parts[#parts + 1] = e.player and e.player.DisplayName or m.Name end
    if Config.Distance then parts[#parts + 1] = ("%d st"):format(math.floor(dist)) end
    if dead then parts[#parts + 1] = "MORTO" end
    o.label.Visible = #parts > 0
    o.label.Text = table.concat(parts, " | ")
    o.label.TextColor3 = col
    o.label.Position = UDim2.fromOffset(cx, y - 2)

    if Config.Health and hum and hum.MaxHealth > 0 then
        local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
        o.hpBack.Visible, o.hpFill.Visible = true, true
        o.hpBack.Position = UDim2.fromOffset(x - 6, y)
        o.hpBack.Size = UDim2.fromOffset(3, h)
        o.hpFill.Position = UDim2.fromOffset(x - 6, y + h * (1 - frac))
        o.hpFill.Size = UDim2.fromOffset(3, h * frac)
        o.hpFill.BackgroundColor3 = Color3.fromRGB(255, 60, 60):Lerp(Color3.fromRGB(60, 255, 60), frac)
    else
        o.hpBack.Visible, o.hpFill.Visible = false, false
    end

    if Config.Tracers then
        setLine(o.tracer, Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y), Vector2.new(cx, y + h), col, 1.5)
    else
        o.tracer.Visible = false
    end

    local used = 0
    if Config.Skeleton then
        local set = m:FindFirstChild("UpperTorso") and R15 or (m:FindFirstChild("Torso") and R6)
        if set then
            for _, pair in ipairs(set) do
                local a, b = m:FindFirstChild(pair[1]), m:FindFirstChild(pair[2])
                if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
                    local pa, oa = toScreen(cam, a.Position)
                    local pb, ob = toScreen(cam, b.Position)
                    if oa and ob then
                        used = used + 1
                        setLine(o.bones[used], pa, pb, col, 1.5)
                    end
                end
            end
        end
    end
    for i = used + 1, #o.bones do o.bones[i].Visible = false end
end

local function updateESP(cam, ents)
    local seen = {}
    local camPos = cam.CFrame.Position
    for _, e in ipairs(ents) do
        local m = e.model
        seen[m] = true
        local o = ESPObjects[m] or makeESP(m)
        local hum, root, dead = entityInfo(m, true)
        local show = Config.ESP and root ~= nil
        if dead and Config.DeadESPMode == "Ocultar" then show = false end
        local dist = 0
        if show then
            dist = (root.Position - camPos).Magnitude
            if dist > Config.ESPMaxDist then show = false end
        end
        local friendly = show and isTeammate(e)
        if show and friendly and not Config.ShowTeam then show = false end
        if show then drawESP(o, e, hum, root, dist, friendly, cam, dead) else hideESP(o) end
    end
    for m in pairs(ESPObjects) do
        if not seen[m] then destroyESP(m) end
    end
end

---------------------------------------------------------------- ESP de itens
local MAX_ITEM_LABELS = 50
local itemLabels = {}

local function partOf(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Attachment") then
        local p = inst.Parent
        if p and p:IsA("BasePart") then return p end
        return nil
    end
    if inst:IsA("Tool") then
        local h = inst:FindFirstChild("Handle")
        if h and h:IsA("BasePart") then return h end
        return inst:FindFirstChildWhichIsA("BasePart")
    end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
    end
    return nil
end

local function insideCharacter(inst)
    local p = inst.Parent
    while p and p ~= Workspace do
        if p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then return true end
        p = p.Parent
    end
    return false
end

local function considerItem(inst)
    if not Config.ItemESP then return end
    local kind, text, part
    if Config.ItemPrompts and inst:IsA("ProximityPrompt") then
        part = partOf(inst.Parent)
        text = inst.ObjectText
        if text == "" then text = inst.ActionText end
        if text == "" and part then text = part.Name end
        kind = "prompt"
    elseif Config.ItemPrompts and inst:IsA("ClickDetector") then
        part = partOf(inst.Parent)
        text = part and part.Name
        kind = "click"
    elseif Config.ItemTools and inst:IsA("Tool") and not insideCharacter(inst) then
        part = partOf(inst)
        text = inst.Name
        kind = "tool"
    end
    if not kind and Config.ItemFilter ~= "" and matchesFilter(inst.Name, Config.ItemFilter)
        and (inst:IsA("BasePart") or inst:IsA("Model") or inst:IsA("Tool"))
        and not insideCharacter(inst) and not (inst:IsA("Model") and inst:FindFirstChildOfClass("Humanoid")) then
        part = partOf(inst)
        text = inst.Name
        kind = "name"
    end
    if kind and part and text then
        Items[inst] = { part = part, text = text, kind = kind }
    end
end

local function itemRescan()
    itemGen = itemGen + 1
    local gen = itemGen
    Items = {}
    if not Config.ItemESP then return end
    task.spawn(function()
        local n = 0
        for _, d in ipairs(Workspace:GetDescendants()) do
            if gen ~= itemGen or not alive then return end
            considerItem(d)
            n = n + 1
            if n % 500 == 0 then task.wait() end
        end
    end)
end

local function itemLabel(idx)
    local l = itemLabels[idx]
    if l then return l end
    l = Instance.new("TextLabel")
    l.AnchorPoint = Vector2.new(0.5, 0.5)
    l.Size = UDim2.fromOffset(200, 14)
    l.BackgroundTransparency = 1
    l.TextStrokeTransparency = 0
    l.Font = Enum.Font.GothamBold
    l.TextSize = 12
    l.Visible = false
    l.Parent = Root
    itemLabels[idx] = l
    return l
end

local function updateItems(cam)
    if not Config.ItemESP then
        for _, l in ipairs(itemLabels) do l.Visible = false end
        return
    end
    local camPos = cam.CFrame.Position
    local list = {}
    for _, it in pairs(Items) do
        if it.part.Parent then
            local d = (it.part.Position - camPos).Magnitude
            if d <= Config.ItemMaxDist then list[#list + 1] = { it = it, d = d } end
        end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    local used = 0
    for _, entry in ipairs(list) do
        if used >= MAX_ITEM_LABELS then break end
        local sp, onScr = toScreen(cam, entry.it.part.Position)
        if onScr then
            used = used + 1
            local l = itemLabel(used)
            l.Position = UDim2.fromOffset(sp.X, sp.Y)
            l.Text = ("%s [%d]"):format(entry.it.text, math.floor(entry.d))
            l.TextColor3 = entry.it.kind == "name" and T.itemName or T.item
            l.Visible = true
        end
    end
    for i = used + 1, #itemLabels do itemLabels[i].Visible = false end
end

---------------------------------------------------------------- mira, gatilho, hitbox
local aimHeld, aimToggled, lockedModel = false, false, nil
local lastShot = -math.huge

local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.Position = UDim2.fromScale(0.5, 0.5)
fovCircle.BackgroundTransparency = 1
fovCircle.Visible = false
fovCircle.Parent = Root
corner(fovCircle, 9999)
stroke(fovCircle, T.red, 1.5)

local function isVisible(cam, part, m)
    local filter = {}
    if LP.Character then filter[#filter + 1] = LP.Character end
    filter[#filter + 1] = m
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = filter
    params.RespectCanCollide = true
    local origin = cam.CFrame.Position
    return Workspace:Raycast(origin, part.Position - origin, params) == nil
end

local function candidateParts(m)
    local list = {}
    local function add(n)
        local p = m:FindFirstChild(n)
        if p and p:IsA("BasePart") then list[#list + 1] = p end
    end
    local mode = Config.AimPart
    if mode == "Head" then add("Head")
    elseif mode == "Torso" then add("UpperTorso"); if #list == 0 then add("Torso") end
    elseif mode == "Root" then add("HumanoidRootPart")
    else add("Head"); add("UpperTorso"); add("Torso"); add("HumanoidRootPart") end
    if #list == 0 then
        local _, root = entityInfo(m)
        if root then list[1] = root end
    end
    return list
end

local function evaluate(e, cam, center, fov)
    local m = e.model
    local _, root = entityInfo(m)
    if not root or isTeammate(e) then return end
    if (root.Position - cam.CFrame.Position).Magnitude > Config.AimMaxDist then return end
    local bestPart, bestD
    for _, part in ipairs(candidateParts(m)) do
        local sp, onScr = toScreen(cam, part.Position)
        if onScr then
            local d = (sp - center).Magnitude
            if d <= fov and (not bestD or d < bestD)
                and (not Config.WallCheck or isVisible(cam, part, m)) then
                bestPart, bestD = part, d
            end
        end
    end
    return bestPart, bestD
end

local function aimPosition(part)
    return part.Position + part.AssemblyLinearVelocity * Config.Prediction
end

local function getTargetPos(cam, ents)
    local center = cam.ViewportSize / 2
    if Config.Sticky and lockedModel then
        for _, e in ipairs(ents) do
            if e.model == lockedModel then
                local part = evaluate(e, cam, center, Config.AimFOV)
                if part then return aimPosition(part) end
            end
        end
        lockedModel = nil
    end
    local bestPart, bestD, bestModel
    for _, e in ipairs(ents) do
        local part, d = evaluate(e, cam, center, Config.AimFOV)
        if part and (not bestD or d < bestD) then bestPart, bestD, bestModel = part, d, e.model end
    end
    if bestPart then
        lockedModel = bestModel
        return aimPosition(bestPart)
    end
end

local function aimActive()
    if Config.AimAlways then return true end
    if Config.AimMode == "Toggle" then return aimToggled end
    return aimHeld
end

local function aimStep(cam, dt, ents)
    fovCircle.Visible = Config.Aimbot and Config.ShowFOV
    fovCircle.Size = UDim2.fromOffset(Config.AimFOV * 2, Config.AimFOV * 2)
    if spectating or not (Config.Aimbot and aimActive()) then lockedModel = nil return end
    local pos = getTargetPos(cam, ents)
    if not pos then return end
    local goal = CFrame.lookAt(cam.CFrame.Position, pos)
    local a = 1 - (1 - math.clamp(Config.Smooth, 0.01, 1)) ^ (dt * 60)
    cam.CFrame = cam.CFrame:Lerp(goal, a)
end

-- dispara a arma equipada (Tool:Activate); sem Tool, tenta o clique do executor se existir
local function fireWeapon()
    local char = LP.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if tool then
        pcall(function() tool:Activate() end)
        task.delay(0.05, function() pcall(function() tool:Deactivate() end) end)
        return "tool"
    end
    if execClick then
        pcall(execClick)
        return "click"
    end
    return nil
end

local function triggerStep(cam, ents)
    if not Config.Trigger or spectating then return end
    local now = os.clock()
    if now - lastShot < Config.TrigDelay then return end
    local char = LP.Character
    if not char then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char }
    local res = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * Config.AimMaxDist, params)
    if not res or not res.Instance then return end
    local target
    for _, e in ipairs(ents) do
        if res.Instance:IsDescendantOf(e.model) then target = e break end
    end
    if not target or isTeammate(target) or not entityInfo(target.model) then return end
    lastShot = now
    fireWeapon()
end

local function hitboxStep(ents)
    local active = {}
    if Config.Hitbox then
        local s = Config.HitboxSize
        for _, e in ipairs(ents) do
            local _, root = entityInfo(e.model)
            if root and not isTeammate(e) then
                active[root] = true
                if not hbOrig[root] then
                    hbOrig[root] = { Size = root.Size, Transparency = root.Transparency,
                        CanCollide = root.CanCollide, Massless = root.Massless }
                end
                root.Size = Vector3.new(s, s, s)
                root.Transparency = 0.7
                root.CanCollide = false
                root.Massless = true
            end
        end
    end
    for part, o in pairs(hbOrig) do
        if not active[part] then
            if part.Parent then
                pcall(function()
                    part.Size = o.Size
                    part.Transparency = o.Transparency
                    part.CanCollide = o.CanCollide
                    part.Massless = o.Massless
                end)
            end
            hbOrig[part] = nil
        end
    end
end

---------------------------------------------------------------- mover / camera / extra
local origWalk, origCamFov, flyBV, camOrig
local noclipped = {}

-- iluminacao compartilhada entre Fullbright e FPS Booster
local lightBase, fbOn = nil, false
local FB_KEYS = { "Brightness", "ClockTime", "FogEnd", "Ambient", "OutdoorAmbient" }

local function applyLighting()
    local fb, bo = Config.Fullbright, Config.Boost
    if (fb or bo) and not lightBase then
        lightBase = {
            Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd,
            GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
        }
    end
    if fb then
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 1e6
        Lighting.Ambient = Color3.fromRGB(178, 178, 178)
        Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
        fbOn = true
    elseif fbOn and lightBase then
        for _, k in ipairs(FB_KEYS) do Lighting[k] = lightBase[k] end
        fbOn = false
    end
    if fb or bo then
        Lighting.GlobalShadows = false
    elseif lightBase then
        Lighting.GlobalShadows = lightBase.GlobalShadows
        lightBase = nil
    end
end

-- zoom livre e terceira pessoa forcada; guarda e restaura os limites originais
local function applyCameraLimits()
    local on = Config.ZoomFree or Config.Force3rd
    if on then
        if not camOrig then
            camOrig = { Max = LP.CameraMaxZoomDistance, Min = LP.CameraMinZoomDistance, Mode = LP.CameraMode }
        end
        local minD = Config.Force3rd and Config.ThirdDist or (Config.ZoomFree and 0.5 or camOrig.Min)
        local maxD = Config.ZoomFree and Config.ZoomMax or camOrig.Max
        maxD = math.max(maxD, minD)
        if LP.CameraMaxZoomDistance ~= maxD then LP.CameraMaxZoomDistance = maxD end
        if LP.CameraMinZoomDistance ~= minD then LP.CameraMinZoomDistance = minD end
        if Config.Force3rd and LP.CameraMode ~= Enum.CameraMode.Classic then
            LP.CameraMode = Enum.CameraMode.Classic
        end
    elseif camOrig then
        LP.CameraMaxZoomDistance = camOrig.Max
        LP.CameraMinZoomDistance = camOrig.Min
        LP.CameraMode = camOrig.Mode
        camOrig = nil
    end
end

local function restoreNoclip()
    for part, was in pairs(noclipped) do
        if part.Parent then part.CanCollide = was end
        noclipped[part] = nil
    end
end

local function moveStep()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = hum and hum.RootPart

    if hum then
        if Config.Speed then
            origWalk = origWalk or hum.WalkSpeed
            hum.WalkSpeed = Config.SpeedValue
        elseif origWalk then
            hum.WalkSpeed = origWalk
            origWalk = nil
        end
    end

    if Config.Fly and hum and root then
        if not flyBV or flyBV.Parent ~= root then
            if flyBV then flyBV:Destroy() end
            flyBV = Instance.new("BodyVelocity")
            flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            flyBV.Velocity = Vector3.zero
            flyBV.Parent = root
        end
        local cam = Workspace.CurrentCamera
        local md = hum.MoveDirection
        local vel = Vector3.zero
        if cam and md.Magnitude > 0 then
            local look = cam.CFrame.LookVector
            local flat = Vector3.new(look.X, 0, look.Z)
            if flat.Magnitude > 1e-3 then
                flat = flat.Unit
                local right = flat:Cross(Vector3.yAxis)
                vel = (look * md:Dot(flat) + cam.CFrame.RightVector * md:Dot(right)) * Config.FlySpeed
            end
        end
        flyBV.Velocity = vel
    elseif flyBV then
        flyBV:Destroy()
        flyBV = nil
    end

    applyLighting()
    applyCameraLimits()
end

local function noclipStep()
    local char = LP.Character
    if Config.Noclip and char then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") and d.CanCollide then
                noclipped[d] = true
                d.CanCollide = false
            end
        end
    elseif next(noclipped) then
        restoreNoclip()
    end
end

---------------------------------------------------------------- FPS booster
local boostOrig = setmetatable({}, { __mode = "k" })   -- instancia -> {propriedade = original}
local saRemoved = {}                                    -- SurfaceAppearance removido -> Parent original
local boostGen = 0
local origQuality

local function setProp(inst, prop, value)
    local ok, cur = pcall(function() return inst[prop] end)
    if not ok then return end
    local t = boostOrig[inst]
    if not t then t = {}; boostOrig[inst] = t end
    if t[prop] == nil then t[prop] = cur end
    pcall(function() inst[prop] = value end)
end

local function isEffect(d)
    return d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Smoke")
        or d:IsA("Fire") or d:IsA("Sparkles") or d:IsA("PostEffect") or d:IsA("Clouds")
end

local function boostInstance(d)
    if Config.Boost then
        if d:IsA("BasePart") then
            if not d:IsA("Terrain") then
                setProp(d, "Material", Enum.Material.SmoothPlastic)
                setProp(d, "Reflectance", 0)
                setProp(d, "CastShadow", false)
            end
        elseif isEffect(d) then
            setProp(d, "Enabled", false)
        end
    end
    if Config.BoostTex then
        if d:IsA("Decal") then            -- inclui Texture
            setProp(d, "Transparency", 1)
        elseif d:IsA("SurfaceAppearance") then
            if saRemoved[d] == nil then saRemoved[d] = d.Parent end
            pcall(function() d.Parent = nil end)
        elseif d:IsA("MeshPart") then
            setProp(d, "TextureID", "")
        elseif d:IsA("SpecialMesh") then
            setProp(d, "TextureId", "")
        end
    end
end

local function boostGlobals()
    local terrain = Workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        setProp(terrain, "WaterWaveSize", 0)
        setProp(terrain, "WaterWaveSpeed", 0)
        setProp(terrain, "WaterReflectance", 0)
        setProp(terrain, "Decoration", false)
    end
end

-- devolve false se `step` mandou parar
local function restoreBoost(step)
    local list = {}
    for inst in pairs(boostOrig) do list[#list + 1] = inst end
    for _, inst in ipairs(list) do
        if step and not step() then return false end
        local props = boostOrig[inst]
        if props then
            for prop, v in pairs(props) do
                pcall(function() inst[prop] = v end)
            end
            boostOrig[inst] = nil
        end
    end
    local sa = {}
    for d in pairs(saRemoved) do sa[#sa + 1] = d end
    for _, d in ipairs(sa) do
        local parent = saRemoved[d]
        saRemoved[d] = nil   -- antes de reparentar: o handler de DescendantAdded pode remover de novo e registrar
        pcall(function() d.Parent = parent end)
    end
    return true
end

local function applyQuality()
    pcall(function()
        local r = settings().Rendering
        if Config.LowGfx then
            origQuality = origQuality or r.QualityLevel
            r.QualityLevel = Enum.QualityLevel.Level01
        elseif origQuality then
            r.QualityLevel = origQuality
            origQuality = nil
        end
    end)
end

-- restaura tudo e reaplica conforme os toggles atuais, em pedacos para nao travar
local function boostRefresh()
    boostGen = boostGen + 1
    local gen = boostGen
    task.spawn(function()
        local n = 0
        local function step()
            n = n + 1
            if n % 400 == 0 then task.wait() end
            return gen == boostGen and alive
        end
        if not restoreBoost(step) then return end
        if Config.Boost or Config.BoostTex then
            if Config.Boost then boostGlobals() end
            for _, r in ipairs({ Workspace, Lighting }) do
                for _, d in ipairs(r:GetDescendants()) do
                    if not step() then return end
                    boostInstance(d)
                end
            end
        end
    end)
end

---------------------------------------------------------------- jogadores, servidor, config salva
local function teleportTo(p)
    local myChar, tChar = LP.Character, p.Character
    if not myChar or not tChar then return false end
    local _, troot = entityInfo(tChar)
    if not troot then return false end
    myChar:PivotTo(troot.CFrame * CFrame.new(0, 0, 4))
    local _, myRoot = entityInfo(myChar)
    if myRoot then myRoot.AssemblyLinearVelocity = Vector3.zero end
    return true
end

local function stopSpectate()
    spectating = nil
    local cam = Workspace.CurrentCamera
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if cam and hum then cam.CameraSubject = hum end
end

local function spectateStep(cam)
    if not spectating then return end
    if not spectating.Parent then stopSpectate() return end
    local hum = spectating.Character and spectating.Character:FindFirstChildOfClass("Humanoid")
    if hum and cam.CameraSubject ~= hum then cam.CameraSubject = hum end
end

local function rejoin()
    statusSet("Reentrando no servidor...")
    local ok, err
    if #Players:GetPlayers() <= 1 then
        ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
    else
        ok, err = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP) end)
    end
    if not ok then statusSet("Falha ao reentrar: " .. tostring(err)) end
end

local function serverHop()
    task.spawn(function()
        statusSet("Buscando servidores...")
        local id
        if execRequest then
            local url = ("https://games.roblox.com/v1/games/%.0f/servers/Public?sortOrder=Asc&limit=100"):format(game.PlaceId)
            local ok, res = pcall(execRequest, { Url = url, Method = "GET" })
            if ok and type(res) == "table" and type(res.Body) == "string" then
                local okj, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
                if okj then id = pickServer(data, game.JobId, math.random) end
            end
        end
        local ok, err
        if id then
            statusSet("Trocando de servidor...")
            ok, err = pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LP) end)
        else
            statusSet(execRequest and "Lista indisponivel, usando teleporte comum..."
                or "Sem request no executor, usando teleporte comum...")
            ok, err = pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
        end
        if not ok then statusSet("Falha ao trocar: " .. tostring(err)) end
    end)
end

local SAVE_FILE = "AeroConfig.json"
local afterLoad = function() end

local function snapshotConfig()
    local t = {}
    for k in pairs(Defaults) do
        if not Transient[k] then t[k] = Config[k] end
    end
    return t
end

local function saveConfig()
    local t = snapshotConfig()
    env.AeroSaved = t   -- guarda tambem na memoria da sessao
    if not execWrite then
        statusSet("writefile indisponivel: salvo so ate fechar o Roblox")
        return
    end
    local ok, err = pcall(function() execWrite(SAVE_FILE, HttpService:JSONEncode(t)) end)
    statusSet(ok and "Config salva em " .. SAVE_FILE or "Falha ao salvar: " .. tostring(err))
end

local function loadConfig(silent)
    local data
    if execRead and execIsFile then
        local okF, exists = pcall(execIsFile, SAVE_FILE)
        if okF and exists then
            local okR, body = pcall(execRead, SAVE_FILE)
            if okR and type(body) == "string" then
                local okJ, decoded = pcall(function() return HttpService:JSONDecode(body) end)
                if okJ then data = decoded end
            end
        end
    end
    if not data then data = env.AeroSaved end
    if not data then
        if not silent then statusSet("Nenhuma config salva encontrada") end
        return
    end
    local n = mergeConfig(Config, data, Defaults, Ranges, Options, Transient)
    Config.AimBtnEdit = false
    afterLoad()
    statusSet(("Config carregada (%d valores)"):format(n))
end

local function resetConfig()
    for k, v in pairs(Defaults) do Config[k] = v end
    afterLoad()
    statusSet("Config restaurada para o padrao")
end

---------------------------------------------------------------- widgets (botao de mirar, contador)
local aimBtn = Instance.new("TextButton")
aimBtn.AnchorPoint = Vector2.new(0.5, 0.5)
aimBtn.AutoButtonColor = false
aimBtn.Active = true
aimBtn.Text = "MIRAR"
aimBtn.TextColor3 = T.white
aimBtn.Font = Enum.Font.GothamBold
aimBtn.Parent = Root
corner(aimBtn, 9999)
local aimBtnStroke = stroke(aimBtn, T.red, 2)

local refreshAll = function() end

local function applyBtnPos()
    local p = BTN_PRESETS[Config.BtnPreset]
    if p then Config.BtnX, Config.BtnY = p.X, p.Y end
    Config.BtnX = math.clamp(Config.BtnX, Ranges.BtnX[1], Ranges.BtnX[2])
    Config.BtnY = math.clamp(Config.BtnY, Ranges.BtnY[1], Ranges.BtnY[2])
    aimBtn.Position = UDim2.fromScale(Config.BtnX, Config.BtnY)
end
applyBtnPos()

local function refreshAimBtn()
    local edit = Config.AimBtnEdit
    aimBtn.Visible = Config.AimBtnShow or edit
    aimBtn.Size = UDim2.fromOffset(Config.AimBtnSize, Config.AimBtnSize)
    aimBtn.TextSize = math.clamp(math.floor(Config.AimBtnSize / 5), 11, 28)
    aimBtn.BackgroundTransparency = Config.AimBtnAlpha
    if edit then
        aimBtn.Text = "MOVER"
        aimBtn.BackgroundColor3 = Color3.fromRGB(200, 150, 30)
    else
        aimBtn.Text = Config.AimAlways and "AUTO" or "MIRAR"
        aimBtn.BackgroundColor3 = (Config.Aimbot and aimActive()) and T.red or T.redDark
    end
end

conns[#conns + 1] = aimBtn.InputBegan:Connect(function(i)
    if not isPress(i) or Config.AimBtnEdit then return end
    if Config.AimMode == "Toggle" then
        aimToggled = not aimToggled
    else
        aimHeld = true
    end
end)
conns[#conns + 1] = aimBtn.InputEnded:Connect(function(i)
    if isPress(i) then aimHeld = false end
end)
makeDraggable(aimBtn, aimBtn, function() return Config.AimBtnEdit end, function()
    local vs = Root.AbsoluteSize
    if vs.X > 0 and vs.Y > 0 then
        local c = aimBtn.AbsolutePosition + aimBtn.AbsoluteSize / 2
        Config.BtnX, Config.BtnY = c.X / vs.X, c.Y / vs.Y
        Config.BtnPreset = "Livre"
        applyBtnPos()
        refreshAll()
    end
end)

local fpsLabel = Instance.new("TextLabel")
fpsLabel.AnchorPoint = Vector2.new(0.5, 0)
fpsLabel.Position = UDim2.new(0.5, 0, 0, 4)
fpsLabel.Size = UDim2.fromOffset(180, 18)
fpsLabel.BackgroundTransparency = 1
fpsLabel.TextColor3 = T.red
fpsLabel.TextStrokeTransparency = 0.3
fpsLabel.Font = Enum.Font.GothamBold
fpsLabel.TextSize = 14
fpsLabel.Visible = Config.FPSCounter
fpsLabel.Parent = Root

local function readPing()
    local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
    if ok and type(v) == "number" then return v end
end

---------------------------------------------------------------- frame principal
local fpsAcc, fpsFrames = 0, 0
local stretchApplied = nil

local function onFrame(dt)
    local cam = Workspace.CurrentCamera
    if not cam then return end

    -- desfaz o stretch do frame anterior se o jogo nao reescreveu o CFrame da camera
    if stretchApplied then
        if needsStretchUndo(cam.CFrame.UpVector.Magnitude) then
            cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, 1 / stretchApplied, 0, 0, 0, 1)
        end
        stretchApplied = nil
    end

    if Config.CamFOVOn then
        origCamFov = origCamFov or cam.FieldOfView
        cam.FieldOfView = Config.CamFOV
    elseif origCamFov then
        cam.FieldOfView = origCamFov
        origCamFov = nil
    end
    if Config.NPCs and not npcScanned then
        npcScanned = true
        task.spawn(function()
            for _, d in ipairs(Workspace:GetDescendants()) do considerNPC(d) end
        end)
    end

    local ents = listEntities()
    spectateStep(cam)
    if Config.Hitbox or next(hbOrig) then hitboxStep(ents) end
    aimStep(cam, dt, ents)
    triggerStep(cam, ents)
    updateESP(cam, ents)
    updateItems(cam)

    -- por ultimo: mira, gatilho e ESP usam a camera sem esticar
    if Config.Stretch then
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, Config.StretchY, 0, 0, 0, 1)
        stretchApplied = Config.StretchY
    end
    refreshAimBtn()

    fpsAcc = fpsAcc + dt
    fpsFrames = fpsFrames + 1
    if fpsAcc >= 0.5 then
        fpsLabel.Visible = Config.FPSCounter
        if Config.FPSCounter then
            fpsLabel.Text = formatStats(fpsFrames / fpsAcc, readPing())
        end
        fpsAcc, fpsFrames = 0, 0
    end
end

---------------------------------------------------------------- descarregar
local function unload()
    alive = false
    boostGen = boostGen + 1
    itemGen = itemGen + 1
    for _, c in ipairs(conns) do c:Disconnect() end
    pcall(function() RunService:UnbindFromRenderStep("AeroFrame") end)
    for m in pairs(ESPObjects) do destroyESP(m) end
    stopSpectate()
    Config.Hitbox = false
    hitboxStep({})
    local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if hum and origWalk then hum.WalkSpeed = origWalk end
    if flyBV then flyBV:Destroy() flyBV = nil end
    restoreNoclip()
    Config.Fullbright, Config.Boost, Config.LowGfx = false, false, false
    Config.ZoomFree, Config.Force3rd = false, false
    applyLighting()
    applyQuality()
    applyCameraLimits()
    restoreBoost()
    local cam = Workspace.CurrentCamera
    if cam and stretchApplied and needsStretchUndo(cam.CFrame.UpVector.Magnitude) then
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, 1 / stretchApplied, 0, 0, 0, 1)
    end
    if cam and origCamFov then cam.FieldOfView = origCamFov end
    Root:Destroy()
    if env.AeroUnload == unload then env.AeroUnload = nil end
end

---------------------------------------------------------------- menu
local holder = Instance.new("Frame")           -- recebe o arrasto; o painel dentro leva o UIScale
holder.BackgroundTransparency = 1
holder.Size = UDim2.fromOffset(0, 0)
holder.Position = UDim2.fromOffset(60, 10)
holder.Parent = Root
holder.Visible = false -- abre pelo botao flutuante

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(300, 350)
panel.BackgroundColor3 = T.bg
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Parent = holder
corner(panel, 10)
stroke(panel, T.red, 1.5)

local uiScale = Instance.new("UIScale")
uiScale.Scale = Config.MenuScale
uiScale.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 30)
title.BackgroundColor3 = T.redDark
title.BorderSizePixel = 0
title.RichText = true
title.Text = ('<font color="#FFFFFF">AERO</font>  <font color="#FF8A94">v4</font>   <font color="#B0B0B8">arraste aqui</font>')
title.TextColor3 = T.white
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Active = true
title.Parent = panel
corner(title, 10)
local titleGrad = Instance.new("UIGradient")
titleGrad.Color = ColorSequence.new(T.redDark, T.bg)
titleGrad.Parent = title
makeDraggable(title, holder)

local tabBar = Instance.new("ScrollingFrame")
tabBar.Size = UDim2.new(1, -8, 0, 28)
tabBar.Position = UDim2.fromOffset(4, 34)
tabBar.BackgroundTransparency = 1
tabBar.BorderSizePixel = 0
tabBar.ScrollBarThickness = 0
tabBar.ScrollingDirection = Enum.ScrollingDirection.X
tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
tabBar.CanvasSize = UDim2.new()
tabBar.Parent = panel
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 4)
tabLayout.Parent = tabBar

local statusBar = Instance.new("TextLabel")
statusBar.AnchorPoint = Vector2.new(0, 1)
statusBar.Position = UDim2.new(0, 8, 1, -3)
statusBar.Size = UDim2.new(1, -16, 0, 16)
statusBar.BackgroundTransparency = 1
statusBar.TextColor3 = T.dim
statusBar.Font = Enum.Font.Gotham
statusBar.TextSize = 11
statusBar.TextXAlignment = Enum.TextXAlignment.Left
statusBar.TextTruncate = Enum.TextTruncate.AtEnd
statusBar.Text = "pronto"
statusBar.Parent = panel
statusSet = function(msg) statusBar.Text = msg end

local pages, tabButtons, orders = {}, {}, {}
local tabNames = { "ESP", "Itens", "Mira", "Mover", "Tela", "Botão", "Players", "Servidor", "Extra" }

local function nextOrder(page)
    orders[page] = (orders[page] or 0) + 1
    return orders[page]
end

local function newPage(name)
    local sf = Instance.new("ScrollingFrame")
    sf.Size = UDim2.new(1, -8, 1, -88)
    sf.Position = UDim2.fromOffset(4, 66)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0
    sf.ScrollBarThickness = 3
    sf.ScrollBarImageColor3 = T.red
    sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sf.CanvasSize = UDim2.new()
    sf.Visible = false
    sf.Parent = panel
    local l = Instance.new("UIListLayout")
    l.Padding = UDim.new(0, 4)
    l.SortOrder = Enum.SortOrder.LayoutOrder
    l.Parent = sf
    pages[name] = sf
    return sf
end

local function showPage(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabButtons) do
        local on = (n == name)
        b.BackgroundColor3 = on and T.red or T.row
        b.TextColor3 = on and T.white or T.dim
    end
end

for i, name in ipairs(tabNames) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(#name > 5 and 72 or 56, 24)
    b.LayoutOrder = i
    b.BackgroundColor3 = T.row
    b.TextColor3 = T.dim
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.Text = name
    b.AutoButtonColor = false
    b.Parent = tabBar
    corner(b, 6)
    b.Activated:Connect(function() showPage(name) end)
    tabButtons[name] = b
    newPage(name)
end

local refreshers = {}
refreshAll = function()
    for _, f in ipairs(refreshers) do f() end
end

local function newRow(page, h)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, h or 30)
    row.LayoutOrder = nextOrder(page)
    row.BackgroundColor3 = T.row
    row.BorderSizePixel = 0
    row.Parent = pages[page]
    corner(row, 6)
    stroke(row, T.redLine, 1)
    return row
end

local function rowLabel(row, text, widthOffset)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, widthOffset or -60, 1, 0)
    l.Position = UDim2.fromOffset(10, 0)
    l.BackgroundTransparency = 1
    l.RichText = true
    l.TextColor3 = T.text
    l.Font = Enum.Font.GothamBold
    l.TextSize = 13
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = text
    l.Parent = row
    return l
end

local function addSection(page, text)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -8, 0, 18)
    l.LayoutOrder = nextOrder(page)
    l.BackgroundTransparency = 1
    l.TextColor3 = T.red
    l.Font = Enum.Font.GothamBold
    l.TextSize = 11
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = "  " .. string.upper(text)
    l.Parent = pages[page]
end

local function addNote(page, text)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -8, 0, 0)
    l.AutomaticSize = Enum.AutomaticSize.Y
    l.LayoutOrder = nextOrder(page)
    l.BackgroundTransparency = 1
    l.TextColor3 = T.dim
    l.Font = Enum.Font.Gotham
    l.TextSize = 11
    l.TextWrapped = true
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.Text = text
    l.Parent = pages[page]
    return l
end

local function addToggle(page, label, key, onChange)
    local row = newRow(page)
    rowLabel(row, label, -60)
    local sw = Instance.new("Frame")
    sw.AnchorPoint = Vector2.new(1, 0.5)
    sw.Position = UDim2.new(1, -8, 0.5, 0)
    sw.Size = UDim2.fromOffset(40, 18)
    sw.BorderSizePixel = 0
    sw.Parent = row
    corner(sw, 9)
    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.Size = UDim2.fromOffset(14, 14)
    knob.BackgroundColor3 = T.white
    knob.BorderSizePixel = 0
    knob.Parent = sw
    corner(knob, 7)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromScale(1, 1)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row
    local function refresh()
        local on = Config[key]
        sw.BackgroundColor3 = on and T.red or T.rowOff
        knob.Position = on and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
    end
    btn.Activated:Connect(function()
        Config[key] = not Config[key]
        refresh()
        if onChange then onChange() end
    end)
    refreshers[#refreshers + 1] = refresh
    refresh()
end

local function addStepper(page, label, key, step, onChange)
    local mn, mx = Ranges[key][1], Ranges[key][2]
    local row = newRow(page)
    local lbl = rowLabel(row, "", -70)
    local function refresh()
        lbl.Text = ('%s  <font color="%s">%s</font>'):format(label, RED_HEX, tostring(round2(Config[key])))
    end
    local function bump(d)
        Config[key] = round2(math.clamp(Config[key] + d, mn, mx))
        refresh()
        if onChange then onChange() end
    end
    local function small(txt, x, d)
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(28, 22)
        b.AnchorPoint = Vector2.new(1, 0.5)
        b.Position = UDim2.new(1, x, 0.5, 0)
        b.BackgroundColor3 = T.redDark
        b.TextColor3 = T.white
        b.Font = Enum.Font.GothamBold
        b.TextSize = 16
        b.Text = txt
        b.Parent = row
        corner(b, 6)
        b.Activated:Connect(function() bump(d) end)
    end
    small("-", -38, -step)
    small("+", -6, step)
    refreshers[#refreshers + 1] = refresh
    refresh()
end

local function addCycle(page, label, key, onChange)
    local opts = Options[key]
    local row = newRow(page)
    local lbl = rowLabel(row, "", -10)
    local function refresh()
        lbl.Text = ('%s  <font color="%s">%s</font>'):format(label, RED_HEX, tostring(Config[key]))
    end
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.fromScale(1, 1)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.Parent = row
    btn.Activated:Connect(function()
        local idx = table.find(opts, Config[key]) or 0
        Config[key] = opts[idx % #opts + 1]
        refresh()
        if onChange then onChange() end
    end)
    refreshers[#refreshers + 1] = refresh
    refresh()
end

local function addAction(page, text, cb, danger)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 30)
    b.LayoutOrder = nextOrder(page)
    b.BackgroundColor3 = danger and T.red or T.redDark
    b.TextColor3 = T.white
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.Text = text
    b.Parent = pages[page]
    corner(b, 6)
    b.Activated:Connect(cb)
    return b
end

local filterBox
local function addFilterBox(page)
    local row = newRow(page)
    rowLabel(row, "Filtro de nome", -120)
    filterBox = Instance.new("TextBox")
    filterBox.AnchorPoint = Vector2.new(1, 0.5)
    filterBox.Position = UDim2.new(1, -6, 0.5, 0)
    filterBox.Size = UDim2.fromOffset(110, 22)
    filterBox.BackgroundColor3 = T.bg
    filterBox.TextColor3 = T.text
    filterBox.PlaceholderText = "ex: key, coin"
    filterBox.PlaceholderColor3 = T.dim
    filterBox.Font = Enum.Font.Gotham
    filterBox.TextSize = 12
    filterBox.ClearTextOnFocus = false
    filterBox.Text = Config.ItemFilter
    filterBox.Parent = row
    corner(filterBox, 6)
    stroke(filterBox, T.redLine, 1)
    filterBox.FocusLost:Connect(function()
        local txt = string.lower(filterBox.Text)
        txt = string.sub(txt, 1, 60)
        Config.ItemFilter = txt
        filterBox.Text = txt
        itemRescan()
    end)
end

-- ESP
addSection("ESP", "Jogadores")
addToggle("ESP", "ESP", "ESP")
addToggle("ESP", "Chams", "Chams")
addToggle("ESP", "Caixa", "Box")
addToggle("ESP", "Nomes", "Names")
addToggle("ESP", "Distância", "Distance")
addToggle("ESP", "Vida", "Health")
addToggle("ESP", "Esqueleto", "Skeleton")
addToggle("ESP", "Tracers", "Tracers")
addToggle("ESP", "NPCs", "NPCs")
addToggle("ESP", "Mostrar aliados", "ShowTeam")
addCycle("ESP", "Jogadores mortos", "DeadESPMode")
addNote("ESP", "Vermelho ou cinza mantém o ESP com a etiqueta MORTO. Ocultar remove os jogadores mortos do ESP. Mortos nunca entram na seleção da mira.")
addStepper("ESP", "Dist. máx", "ESPMaxDist", 100)
-- Itens
addSection("Itens", "ESP de itens")
addToggle("Itens", "Ligar ESP de itens", "ItemESP", itemRescan)
addToggle("Itens", "Prompts e cliques", "ItemPrompts", itemRescan)
addToggle("Itens", "Ferramentas no chão", "ItemTools", itemRescan)
addFilterBox("Itens")
addStepper("Itens", "Dist. máx", "ItemMaxDist", 50, nil)
addNote("Itens", "Prompts e cliques cobrem a maioria dos itens coletáveis. O filtro de nome acha qualquer objeto cujo nome contenha o texto (deixe vazio para desligar). Mostra os 50 mais próximos.")
-- Mira
addSection("Mira", "Aimbot")
addToggle("Mira", "Aimbot", "Aimbot")
addToggle("Mira", "Círculo FOV", "ShowFOV")
addToggle("Mira", "Wall check", "WallCheck")
addToggle("Mira", "Team check", "TeamCheck")
addToggle("Mira", "Alvo fixo", "Sticky")
addToggle("Mira", "Mira sempre ativa", "AimAlways")
addCycle("Mira", "Parte", "AimPart")
addCycle("Mira", "Modo", "AimMode")
addStepper("Mira", "FOV", "AimFOV", 25)
addStepper("Mira", "Suavização", "Smooth", 0.05)
addStepper("Mira", "Predição", "Prediction", 0.01)
addStepper("Mira", "Dist. máx", "AimMaxDist", 100)
addSection("Mira", "Gatilho")
addToggle("Mira", "Triggerbot", "Trigger")
addStepper("Mira", "Intervalo (s)", "TrigDelay", 0.02)
addNote("Mira", "O gatilho aciona a ferramenta equipada quando o centro da tela está sobre um inimigo. Funciona em armas que usam Tool.Activated.")
addSection("Mira", "Hitbox")
addToggle("Mira", "Expandir hitbox", "Hitbox")
addStepper("Mira", "Tamanho", "HitboxSize", 1)
addNote("Mira", "Só tem efeito em jogos que calculam o acerto no cliente. O servidor pode ignorar.")
-- Mover
addSection("Mover", "Movimento")
addToggle("Mover", "Speed", "Speed")
addStepper("Mover", "Velocidade", "SpeedValue", 8)
addToggle("Mover", "Fly", "Fly")
addStepper("Mover", "Vel. fly", "FlySpeed", 10)
addToggle("Mover", "Pulo infinito", "InfJump")
addToggle("Mover", "Noclip", "Noclip")
addSection("Mover", "Câmera")
addToggle("Mover", "Zoom livre", "ZoomFree")
addStepper("Mover", "Zoom máx", "ZoomMax", 50)
addToggle("Mover", "Forçar 3ª pessoa", "Force3rd")
addStepper("Mover", "Dist. 3ª pessoa", "ThirdDist", 1)
-- Tela
addSection("Tela", "Desempenho")
addToggle("Tela", "Contador FPS e ping", "FPSCounter")
addToggle("Tela", "FPS Booster", "Boost", boostRefresh)
addToggle("Tela", "Sem texturas", "BoostTex", boostRefresh)
addToggle("Tela", "Gráfico mínimo", "LowGfx", applyQuality)
addSection("Tela", "Tela esticada")
addToggle("Tela", "Tela esticada", "Stretch")
addStepper("Tela", "Esticar (menor = mais)", "StretchY", 0.05)
addCycle("Tela", "Compensar ESP", "StretchComp")
addNote("Tela", "Se a caixa do ESP ficar fora do jogador com a tela esticada, alterne Compensar ESP entre Off, Mult e Div até alinhar.")
-- Botão
addSection("Botão", "Botão de mirar")
addToggle("Botão", "Mostrar botão", "AimBtnShow")
addToggle("Botão", "Editar/mover botão", "AimBtnEdit", function() aimHeld = false end)
addStepper("Botão", "Tamanho", "AimBtnSize", 10)
addStepper("Botão", "Transparência", "AimBtnAlpha", 0.05)
addCycle("Botão", "Posição", "BtnPreset", applyBtnPos)
addAction("Botão", "Voltar à posição padrão", function()
    Config.BtnPreset = "Dir meio"
    applyBtnPos()
    refreshAll()
end)
addSection("Botão", "Menu")
addStepper("Botão", "Tamanho do menu", "MenuScale", 0.1, function() uiScale.Scale = Config.MenuScale end)

-- Players (lista dinamica)
addSection("Players", "Jogadores no servidor")
addAction("Players", "Parar de espectar", function() stopSpectate() statusSet("Câmera de volta em você") end)

local function rebuildPlayers()
    local page = pages["Players"]
    for _, ch in ipairs(page:GetChildren()) do
        if string.sub(ch.Name, 1, 2) == "P_" then ch:Destroy() end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then
            local row = Instance.new("Frame")
            row.Name = "P_" .. p.Name
            row.Size = UDim2.new(1, -8, 0, 30)
            row.LayoutOrder = 100 + p.UserId % 100000
            row.BackgroundColor3 = T.row
            row.BorderSizePixel = 0
            row.Parent = page
            corner(row, 6)
            stroke(row, T.redLine, 1)
            local l = rowLabel(row, "", -100)
            l.RichText = false
            l.TextTruncate = Enum.TextTruncate.AtEnd
            l.Text = p.DisplayName
            local function small(txt, x, w, cb)
                local b = Instance.new("TextButton")
                b.Size = UDim2.fromOffset(w, 22)
                b.AnchorPoint = Vector2.new(1, 0.5)
                b.Position = UDim2.new(1, x, 0.5, 0)
                b.BackgroundColor3 = T.redDark
                b.TextColor3 = T.white
                b.Font = Enum.Font.GothamBold
                b.TextSize = 12
                b.Text = txt
                b.Parent = row
                corner(b, 6)
                b.Activated:Connect(cb)
            end
            small("VER", -6, 38, function()
                spectating = p
                statusSet("Espectando " .. p.DisplayName)
            end)
            small("TP", -50, 34, function()
                statusSet(teleportTo(p) and ("Teleportado para " .. p.DisplayName)
                    or "Não foi possível teleportar (sem personagem)")
            end)
        end
    end
end
-- Servidor
addSection("Servidor", "Servidor")
addAction("Servidor", "Reentrar no servidor", rejoin)
addAction("Servidor", "Trocar de servidor", serverHop)
addNote("Servidor", ("PlaceId %s\nJobId %s"):format(tostring(game.PlaceId), tostring(game.JobId)))
addNote("Servidor", "Trocar de servidor usa a função request do executor para listar servidores; sem ela, usa o teleporte comum do Roblox.")
-- Extra
addSection("Extra", "Visual")
addToggle("Extra", "Fullbright", "Fullbright")
addToggle("Extra", "FOV câmera", "CamFOVOn")
addStepper("Extra", "FOV valor", "CamFOV", 5)
addToggle("Extra", "Anti-AFK", "AntiAFK")
addSection("Extra", "Interface")
addCycle("Extra", "Cor da interface", "Theme", function()
    applyTheme(Config.Theme)
    statusSet("Tema aplicado: " .. Config.Theme)
end)
addNote("Extra", "Altera a cor dos destaques, abas, botões e contornos. A escolha também é salva na configuração.")
addSection("Extra", "Configuração")
addAction("Extra", "Salvar config", saveConfig)
addAction("Extra", "Carregar config", function() loadConfig(false) end)
addAction("Extra", "Restaurar padrão", resetConfig)
addSection("Extra", "Sistema")
addAction("Extra", "Descarregar tudo", unload, true)

afterLoad = function()
    applyTheme(Config.Theme)
    refreshAll()
    uiScale.Scale = Config.MenuScale
    applyBtnPos()
    applyQuality()
    boostRefresh()
    itemRescan()
    if filterBox then filterBox.Text = Config.ItemFilter end
end

applyTheme(Config.Theme)
showPage("ESP")

-- botao do menu: pode ser arrastado no celular ou no PC sem ativar modo de edicao
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "MenuToggleButton"
toggleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
toggleBtn.Size = UDim2.fromOffset(44, 44)
toggleBtn.Position = UDim2.fromScale(
    math.clamp(Config.MenuBtnX, Ranges.MenuBtnX[1], Ranges.MenuBtnX[2]),
    math.clamp(Config.MenuBtnY, Ranges.MenuBtnY[1], Ranges.MenuBtnY[2])
)
toggleBtn.Text = "≡"
toggleBtn.TextSize = 22
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextColor3 = T.red
toggleBtn.BackgroundColor3 = T.bg
toggleBtn.AutoButtonColor = false
toggleBtn.Active = true
toggleBtn.Parent = Root
corner(toggleBtn, 8)
stroke(toggleBtn, T.red, 1.5)

local menuDragging, menuDragInput = false, nil
local menuDragStart, menuStartPos = nil, nil
local menuMoved, menuWasDragged = false, false
local MENU_DRAG_THRESHOLD = 6

conns[#conns + 1] = toggleBtn.InputBegan:Connect(function(input)
    if not isPress(input) then return end
    menuWasDragged = false
    menuDragging = true
    menuDragInput = input
    menuDragStart = input.Position
    menuStartPos = toggleBtn.AbsolutePosition + toggleBtn.AbsoluteSize / 2
    menuMoved = false
end)

conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
    if not menuDragging then return end
    local isMatchingTouch = input == menuDragInput
    local isMouseMove = menuDragInput.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if not isMatchingTouch and not isMouseMove then return end

    local delta = input.Position - menuDragStart
    if delta.Magnitude >= MENU_DRAG_THRESHOLD then menuMoved = true end
    if not menuMoved then return end

    local size = Root.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then return end
    local halfX, halfY = toggleBtn.AbsoluteSize.X / 2, toggleBtn.AbsoluteSize.Y / 2
    local px = math.clamp(menuStartPos.X + delta.X, halfX + 4, size.X - halfX - 4)
    local py = math.clamp(menuStartPos.Y + delta.Y, halfY + 4, size.Y - halfY - 4)
    toggleBtn.Position = UDim2.fromOffset(px, py)
end)

conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
    if not menuDragging then return end
    local isMatching = input == menuDragInput
        or (menuDragInput and menuDragInput.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseButton1)
    if not isMatching then return end

    menuDragging = false
    if menuMoved then
        local size = Root.AbsoluteSize
        if size.X > 0 and size.Y > 0 then
            local center = toggleBtn.AbsolutePosition + toggleBtn.AbsoluteSize / 2
            Config.MenuBtnX = math.clamp(center.X / size.X, Ranges.MenuBtnX[1], Ranges.MenuBtnX[2])
            Config.MenuBtnY = math.clamp(center.Y / size.Y, Ranges.MenuBtnY[1], Ranges.MenuBtnY[2])
        end
        menuWasDragged = true
    end
    menuDragInput, menuDragStart, menuStartPos = nil, nil, nil
end)

conns[#conns + 1] = toggleBtn.Activated:Connect(function()
    if menuWasDragged then return end
    if not Config.AimBtnEdit then holder.Visible = not holder.Visible end
end)

---------------------------------------------------------------- ligacoes
conns[#conns + 1] = Players.PlayerAdded:Connect(rebuildPlayers)
conns[#conns + 1] = Players.PlayerRemoving:Connect(function(p)
    if p.Character then destroyESP(p.Character) end
    if spectating == p then stopSpectate() end
    task.defer(rebuildPlayers)
end)
conns[#conns + 1] = Workspace.DescendantAdded:Connect(function(d)
    considerNPC(d)
    considerItem(d)
    if Config.Boost or Config.BoostTex then boostInstance(d) end
end)
conns[#conns + 1] = Workspace.DescendantRemoving:Connect(function(d)
    Items[d] = nil
end)
conns[#conns + 1] = Lighting.DescendantAdded:Connect(function(d)
    if Config.Boost or Config.BoostTex then boostInstance(d) end
end)
conns[#conns + 1] = RunService.Heartbeat:Connect(moveStep)
conns[#conns + 1] = RunService.Stepped:Connect(noclipStep)
conns[#conns + 1] = UserInputService.JumpRequest:Connect(function()
    if Config.InfJump then
        local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end)
conns[#conns + 1] = LP.Idled:Connect(function()
    if Config.AntiAFK then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end)
conns[#conns + 1] = LP.CharacterAdded:Connect(function()
    origWalk = nil
    flyBV = nil
    noclipped = {}
end)

rebuildPlayers()
loadConfig(true)

RunService:BindToRenderStep("AeroFrame", Enum.RenderPriority.Camera.Value + 1, onFrame)
env.AeroUnload = unload
