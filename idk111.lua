--==================================================================
--  Toilet Tower Defense | Legacy Macro (Delta)  v4
--  Мобільна + ПК версія. Кнопка TDT зліва зверху — меню
--==================================================================
if getgenv().TDTMacroCleanup then pcall(getgenv().TDTMacroCleanup) end

local Players = game:GetService("Players")
local UIS     = game:GetService("UserInputService")
local VU      = game:GetService("VirtualUser")
local VIM     = game:GetService("VirtualInputManager")
local Http    = game:GetService("HttpService")
local TPS     = game:GetService("TeleportService")

local LP   = Players.LocalPlayer
local SAVE = "TDT_Legacy_Macro.json"

local S = {
    recording = false, playing = false,
    events = {}, t0 = 0,
    mode = "clicks", loop = false,
    delay = 2, restart = 20, maxEv = 6000,
    confirm = true, retries = 2,
    timeout = 0.6, radius = 70, blockFor = 4,
    autoplay = false, input = "auto",
}

local CONNS, OLD_NAMECALL = {}, nil
local BLOCKED = {}
local PLAY_TOKEN = 0
local function track(c) CONNS[#CONNS+1] = c end

local BLOCK = { "ping","heartbeat","chat","mouse","camera","cam","move",
                "walk","jump","sprint","analytics","timer","position","update" }
local function blockedName(n)
    n = string.lower(n)
    for _, f in ipairs(BLOCK) do if string.find(n, f, 1, true) then return true end end
    return false
end

local SKIP_KEYS = {
    [Enum.KeyCode.W]=1,[Enum.KeyCode.A]=1,[Enum.KeyCode.S]=1,[Enum.KeyCode.D]=1,
    [Enum.KeyCode.Space]=1,[Enum.KeyCode.LeftShift]=1,[Enum.KeyCode.LeftControl]=1,
    [Enum.KeyCode.RightControl]=1,
}

--==================== серіалізація ====================
local function resolve(path)
    local node = game
    for part in string.gmatch(path, "[^%.]+") do
        local ok, ch = pcall(function() return node:FindFirstChild(part) end)
        if not ok or not ch then return nil end
        node = ch
    end
    return node
end

local function enc(v)
    local t = typeof(v)
    if t == "Instance" then return { k="inst", v=v:GetFullName() } end
    if t == "Vector2"  then return { k="v2", x=v.X, y=v.Y } end
    if t == "Vector3"  then return { k="v3", x=v.X, y=v.Y, z=v.Z } end
    if t == "CFrame"   then return { k="cf", v={ v:GetComponents() } } end
    if t == "Color3"   then return { k="c3", r=v.R, g=v.G, b=v.B } end
    if t == "UDim2"    then return { k="ud2", x={v.X.Scale,v.X.Offset}, y={v.Y.Scale,v.Y.Offset} } end
    if t == "table"    then
        local o = { k="tbl", v={} }
        for i, x in ipairs(v) do o.v[i] = enc(x) end
        return o
    end
    if t == "string" or t == "number" or t == "boolean" then return { k=t, v=v } end
    return { k="nil" }
end

local function dec(e)
    if type(e) ~= "table" then return nil end
    local k = e.k
    if k == "inst" then return resolve(e.v) end
    if k == "v2"   then return Vector2.new(e.x, e.y) end
    if k == "v3"   then return Vector3.new(e.x, e.y, e.z) end
    if k == "cf"   then return CFrame.new(table.unpack(e.v)) end
    if k == "c3"   then return Color3.new(e.r, e.g, e.b) end
    if k == "ud2"  then return UDim2.new(e.x[1], e.x[2], e.y[1], e.y[2]) end
    if k == "tbl"  then
        local o = {}
        for i, x in ipairs(e.v) do o[i] = dec(x) end
        return o
    end
    if k == "nil" then return nil end
    return e.v
end

--==================== стан екрана ====================
local function findPlayAgain()
    local roots = {}
    local pg = LP:FindFirstChild("PlayerGui"); if pg then roots[#roots+1] = pg end
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then roots[#roots+1] = cg end
    for _, root in ipairs(roots) do
        for _, d in ipairs(root:GetDescendants()) do
            if (d:IsA("TextButton") or d:IsA("TextLabel")) and d.Visible and d.AbsoluteSize.X > 4 then
                local tx = string.lower(d.Text or "")
                if string.find(tx,"play again",1,true) or string.find(tx,"replay",1,true)
                or string.find(tx,"again",1,true) then return d end
            end
        end
    end
    return nil
end

local function isRoundActive()
    if findPlayAgain() then return false end
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then return false end
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("TextButton") and d.Visible and d.AbsoluteSize.X > 4 then
            local tx = string.lower(d.Text or "")
            if string.find(tx,"skip",1,true) or string.find(tx,"wave",1,true)
            or string.find(tx,"start",1,true) then return true end
        end
    end
    return false
end

local function sig()
    local out = { tostring(#workspace:GetChildren()) }
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("GuiObject") and d.Visible then
                n = n + 1
                if d:IsA("TextLabel") or d:IsA("TextButton") then
                    local tx = d.Text or ""
                    if #tx > 0 and not string.match(tx, "^[%d%s,%.%$%%:%-]+$") then
                        out[#out+1] = tx
                    end
                end
            end
        end
        out[#out+1] = tostring(n)
    end
    return table.concat(out, "|")
end

local function safeSig()
    local ok, v = pcall(sig)
    return ok and v or ""
end

--==================== запис ====================
local STATUS
local function push(ev)
    if not S.recording or S.playing then return end
    if #S.events >= S.maxEv then return end
    ev.t = os.clock() - S.t0
    ev.id = #S.events + 1
    S.events[#S.events+1] = ev
    if STATUS then STATUS.Text = ("Записано: %d"):format(#S.events) end
end

--==================== GUI ====================
local GUI = Instance.new("ScreenGui")
GUI.Name = "TDT_Macro_UI"
GUI.ResetOnSpawn = false
GUI.DisplayOrder = 999
GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local okCg, CG = pcall(function() return game:GetService("CoreGui") end)
GUI.Parent = (okCg and CG) or LP:WaitForChild("PlayerGui")

-- маленька кнопка-перемикач (на мобілці немає RightControl)
local MINI = Instance.new("TextButton")
MINI.Size = UDim2.fromOffset(46, 30)
MINI.Position = UDim2.fromOffset(24, 74)
MINI.BackgroundColor3 = Color3.fromRGB(150, 40, 40)
MINI.BorderSizePixel = 0
MINI.Font = Enum.Font.GothamBold
MINI.TextSize = 12
MINI.TextColor3 = Color3.new(1,1,1)
MINI.Text = "TDT"
MINI.Parent = GUI
Instance.new("UICorner", MINI).CornerRadius = UDim.new(0, 6)

local MAIN = Instance.new("Frame")
MAIN.Size = UDim2.fromOffset(280, 432)
MAIN.Position = UDim2.new(0, 24, 0, 110)
MAIN.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
MAIN.BorderSizePixel = 0
MAIN.Parent = GUI
Instance.new("UICorner", MAIN).CornerRadius = UDim.new(0, 8)
local st = Instance.new("UIStroke", MAIN)
st.Color = Color3.fromRGB(60, 65, 80)

MINI.MouseButton1Click:Connect(function()
    MAIN.Visible = not MAIN.Visible
end)

local TITLE = Instance.new("TextLabel")
TITLE.Size = UDim2.new(1, 0, 0, 28)
TITLE.BackgroundTransparency = 1
TITLE.Font = Enum.Font.GothamBold
TITLE.TextSize = 13
TITLE.TextColor3 = Color3.fromRGB(235, 235, 240)
TITLE.Text = "TDT LEGACY MACRO v4"
TITLE.Parent = MAIN

do
    local dragging, dragStart, startPos
    TITLE.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, i.Position, MAIN.Position
        end
    end)
    track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
        or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            MAIN.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                      startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
        or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end))
end

local function btn(text, y, color, cb)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 28)
    b.Position = UDim2.fromOffset(10, y)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 12
    b.TextColor3 = Color3.fromRGB(240, 240, 245)
    b.Text = text
    b.Parent = MAIN
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(cb)
        if not ok and STATUS then STATUS.Text = "Помилка: " .. tostring(err):sub(1, 60) end
    end)
    return b
end

btn("● ПОЧАТИ ЗАПИС", 32, Color3.fromRGB(150, 40, 40), function()
    if S.playing then return end
    S.events, S.t0, S.recording, BLOCKED = {}, os.clock(), true, {}
    STATUS.Text = "ЗАПИС..."
end)

btn("▶ ВІДТВОРИТИ", 64, Color3.fromRGB(35, 110, 60), function() startLoop() end)

btn("■ СТОП", 96, Color3.fromRGB(70, 70, 80), function()
    S.recording = false
    S.playing = false
    PLAY_TOKEN = PLAY_TOKEN + 1
    STATUS.Text = "Зупинено. Подій: " .. #S.events
end)

local modeBtn = btn("РЕЖИМ: КЛІКИ", 128, Color3.fromRGB(45, 60, 95), function()
    if S.mode == "clicks" then S.mode = "remotes"
    elseif S.mode == "remotes" then S.mode = "both"
    else S.mode = "clicks" end
    modeBtn.Text = "РЕЖИМ: " .. string.upper(S.mode)
end)

local loopBtn = btn("ЦИКЛ: ВИКЛ", 160, Color3.fromRGB(45, 60, 95), function()
    S.loop = not S.loop
    loopBtn.Text = "ЦИКЛ: " .. (S.loop and "ВКЛ" or "ВИКЛ")
    loopBtn.BackgroundColor3 = S.loop and Color3.fromRGB(35, 110, 60) or Color3.fromRGB(45, 60, 95)
end)

local autoBtn = btn("АВТОСТАРТ ПІСЛЯ РЕДЖОЙНУ: ВИКЛ", 192, Color3.fromRGB(45, 60, 95), function()
    S.autoplay = not S.autoplay
    autoBtn.Text = "АВТОСТАРТ: " .. (S.autoplay and "ВКЛ" or "ВИКЛ")
    autoBtn.BackgroundColor3 = S.autoplay and Color3.fromRGB(35, 110, 60) or Color3.fromRGB(45, 60, 95)
end)

local checkBtn = btn("ПЕРЕВІРКА ДІЙ: ВКЛ", 224, Color3.fromRGB(35, 110, 60), function()
    S.confirm = not S.confirm
    checkBtn.Text = "ПЕРЕВІРКА ДІЙ: " .. (S.confirm and "ВКЛ" or "ВИКЛ")
    checkBtn.BackgroundColor3 = S.confirm and Color3.fromRGB(35, 110, 60) or Color3.fromRGB(45, 60, 95)
end)

local inputBtn = btn("ВВІД: АВТО", 256, Color3.fromRGB(45, 60, 95), function()
    if S.input == "auto" then S.input = "vu"
    elseif S.input == "vu" then S.input = "vim"
    else S.input = "auto" end
    inputBtn.Text = "ВВІД: " .. string.upper(S.input)
end)

btn("ЗБЕРЕГТИ", 288, Color3.fromRGB(60, 50, 100), function() saveMacro() end)
btn("ЗАВАНТАЖИТИ", 320, Color3.fromRGB(60, 50, 100), function() loadMacro(false) end)
btn("ОЧИСТИТИ", 352, Color3.fromRGB(70, 70, 80), function()
    S.events = {}
    STATUS.Text = "Очищено"
end)

STATUS = Instance.new("TextLabel")
STATUS.Size = UDim2.new(1, -20, 0, 40)
STATUS.Position = UDim2.fromOffset(10, 384)
STATUS.BackgroundTransparency = 1
STATUS.Font = Enum.Font.Gotham
STATUS.TextSize = 11
STATUS.TextWrapped = true
STATUS.TextXAlignment = Enum.TextXAlignment.Left
STATUS.TextYAlignment = Enum.TextYAlignment.Top
STATUS.TextColor3 = Color3.fromRGB(150, 155, 170)
STATUS.Text = "Готово"
STATUS.Parent = MAIN

local function overGui(pos)
    local p, s = MAIN.AbsolutePosition, MAIN.AbsoluteSize
    if not MAIN.Visible then
        local mp, ms = MINI.AbsolutePosition, MINI.AbsoluteSize
        return pos.X >= mp.X and pos.X <= mp.X + ms.X and pos.Y >= mp.Y and pos.Y <= mp.Y + ms.Y
    end
    return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
end

--==================== запис кліків / тачів / клавіш ====================
track(UIS.InputBegan:Connect(function(input, _gp)
    if S.playing or not S.recording then return end
    local it = input.UserInputType
    if it == Enum.UserInputType.MouseButton1 or it == Enum.UserInputType.Touch then
        if overGui(input.Position) then return end
        local last = S.events[#S.events]
        if last and last.kind == "click"
        and math.abs(last.x - input.Position.X) < 6
        and math.abs(last.y - input.Position.Y) < 6
        and (os.clock() - S.t0 - last.t) < 0.06 then return end
        push({ kind = "click", x = input.Position.X, y = input.Position.Y,
               touch = (it == Enum.UserInputType.Touch) })
    elseif it == Enum.UserInputType.Keyboard then
        if SKIP_KEYS[input.KeyCode] then return end
        push({ kind = "key", key = input.KeyCode.Name })
    end
end))

--==================== запис ремоутів + звʼязка з кліком ====================
OLD_NAMECALL = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    local m = getnamecallmethod()
    if S.recording and not S.playing and (m == "FireServer" or m == "InvokeServer")
    and typeof(self) == "Instance"
    and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction"))
    and not blockedName(self.Name) then
        local packed = {}
        for i = 1, select("#", ...) do packed[i] = enc((select(i, ...))) end
        local now = os.clock() - S.t0
        local paired
        for i = #S.events, 1, -1 do
            local e = S.events[i]
            if now - e.t > 0.25 then break end
            if e.kind == "click" and not e.paired then paired = e; break end
        end
        if paired then paired.paired = true end
        push({ kind = "remote", path = self:GetFullName(), method = m,
               args = packed, paired = paired ~= nil })
    end
    return OLD_NAMECALL(self, ...)
end))

--==================== відтворення ====================
local function insetY()
    local ok, v = pcall(function() return UIS:GetGuiInset() end)
    if ok and typeof(v) == "Vector2" then return v.Y end
    return 36
end

local function mouseClick(x, y)
    local iy = insetY()
    pcall(function()
        VIM:SendMouseButtonEvent(x, y - iy, 0, true, game, 0)
        task.wait(0.03)
        VIM:SendMouseButtonEvent(x, y - iy, 0, false, game, 0)
    end)
end

local function clickAt(x, y, touch)
    local cur = UIS:GetMouseLocation()
    pcall(mousemoverel, x - cur.X, y - cur.Y)
    task.wait(0.02)
    local m = S.input
    if m == "auto" then m = touch and "vu" or "vim" end
    if m == "vim" then
        mouseClick(x, y)
    else
        pcall(function() VU:ClickButton1(Vector2.new(x, y)) end)
    end
end

local function fireRemote(ev)
    local inst = resolve(ev.path)
    if not inst then return false end
    local args = {}
    for i, e in ipairs(ev.args) do args[i] = dec(e) end
    local ok, ret = pcall(function()
        if ev.method == "FireServer" then return inst:FireServer(table.unpack(args))
        else return inst:InvokeServer(table.unpack(args)) end
    end)
    if not ok then return false end
    if ev.method == "InvokeServer" and ret == nil then return false end
    return true
end

local function perform(action)
    if not S.confirm then action(); return true end
    local before = safeSig()
    for attempt = 1, S.retries do
        action()
        local t0 = os.clock()
        while os.clock() - t0 < S.timeout do
            task.wait(0.1)
            if safeSig() ~= before then return true end
        end
        if attempt < S.retries then task.wait(0.15) end
    end
    return false
end

local function isBlocked(x, y)
    local now = os.clock()
    for i = #BLOCKED, 1, -1 do
        local b = BLOCKED[i]
        if b.exp < now then table.remove(BLOCKED, i)
        elseif math.abs(b.x - x) < S.radius and math.abs(b.y - y) < S.radius then
            return true
        end
    end
    return false
end

local function replayOnce()
    if #S.events == 0 then STATUS.Text = "Немає подій"; return false end
    S.recording, S.playing = false, true
    STATUS.Text = "Відтворення..."
    local events = table.clone(S.events)
    local start, failed = os.clock(), 0

    for _, ev in ipairs(events) do
        task.spawn(function()
            local w = ev.t - (os.clock() - start)
            if w > 0 then task.wait(w) end
            if not S.playing then return end

            if ev.kind == "key" then
                pcall(function() VU:PressKey(Enum.KeyCode[ev.key]) end)
                return
            end

            if ev.kind == "click" then
                if S.mode == "remotes" then return end
                if isBlocked(ev.x, ev.y) then
                    STATUS.Text = ("Пропуск дії %d (зона не відповідає)"):format(ev.id)
                    return
                end
                local menuClick = findPlayAgain() ~= nil
                local ok
                if menuClick then clickAt(ev.x, ev.y, ev.touch); ok = true
                else ok = perform(function() clickAt(ev.x, ev.y, ev.touch) end) end
                if not ok then
                    failed = failed + 1
                    BLOCKED[#BLOCKED+1] = { x = ev.x, y = ev.y, exp = os.clock() + S.blockFor }
                    STATUS.Text = ("Дія %d не підтверджена — зона заблокована"):format(ev.id)
                end
            elseif ev.kind == "remote" then
                if S.mode == "clicks" then return end
                if S.mode == "both" and ev.paired then return end
                if not perform(function() fireRemote(ev) end) then failed = failed + 1 end
            end
        end)
    end

    task.wait(events[#events].t + 1.5)
    S.playing = false
    if failed > 0 then
        STATUS.Text = ("Завершено, не підтверджено дій: %d"):format(failed)
    else
        STATUS.Text = "Макро завершено"
    end
    return true
end

--==================== Play Again ====================
local function pressPlayAgain()
    local t0 = os.clock()
    while os.clock() - t0 < 25 do
        local b = findPlayAgain()
        if b then
            local c = b.AbsolutePosition + b.AbsoluteSize / 2
            clickAt(c.X, c.Y, false)
            return true
        end
        task.wait(0.3)
    end
    pcall(function() TPS:Teleport(game.PlaceId, LP) end)
    return false
end

local function waitForRound()
    local t0 = os.clock()
    while os.clock() - t0 < 25 do
        if not findPlayAgain() then break end
        task.wait(0.3)
    end
    task.wait(1.5)
    local t1 = os.clock()
    while os.clock() - t1 < S.restart do
        if isRoundActive() then return true end
        task.wait(0.25)
    end
    return false
end

function startLoop()
    if #S.events == 0 then STATUS.Text = "Спочатку запиши макрос"; return end
    if S.playing then return end
    PLAY_TOKEN = PLAY_TOKEN + 1
    local token = PLAY_TOKEN
    task.spawn(function()
        while token == PLAY_TOKEN do
            local done = replayOnce()
            if not done or not S.loop then break end
            task.wait(S.delay)
            if token ~= PLAY_TOKEN then break end
            pressPlayAgain()
            STATUS.Text = "Очікування нового раунду..."
            local started = waitForRound()
            if not started then STATUS.Text = "Раунд не підтверджено — примусовий старт" end
            if token ~= PLAY_TOKEN then break end
        end
    end)
end

--==================== файл ====================
local function hasFS()
    return type(writefile) == "function" and type(readfile) == "function"
       and type(isfile) == "function"
end

function saveMacro()
    if not hasFS() then STATUS.Text = "Екзекутор не має файлового API"; return end
    if #S.events == 0 then STATUS.Text = "Нічого зберігати"; return end
    local payload = Http:JSONEncode({
        mode = S.mode, loop = S.loop, delay = S.delay,
        restart = S.restart, autoplay = S.autoplay, input = S.input,
        events = S.events,
    })
    local ok = pcall(writefile, SAVE, payload)
    if not ok then STATUS.Text = "Помилка запису файлу"; return end
    local ok2, size = pcall(function() return #readfile(SAVE) end)
    if not ok2 or size ~= #payload then
        STATUS.Text = "Файл записано некоректно"
        return
    end
    STATUS.Text = ("Збережено %d подій (%d байт)"):format(#S.events, size)
end

function loadMacro(loud)
    if not hasFS() or not isfile(SAVE) then
        if loud then STATUS.Text = "Файл макросу не знайдено" end
        return false
    end
    local ok, data = pcall(function() return Http:JSONDecode(readfile(SAVE)) end)
    if not ok or type(data) ~= "table" or type(data.events) ~= "table" or #data.events == 0 then
        if loud then STATUS.Text = "Файл пошкоджений" end
        return false
    end
    S.events   = data.events
    S.mode     = data.mode or "clicks"
    S.loop     = data.loop == true
    S.delay    = tonumber(data.delay) or 2
    S.restart  = tonumber(data.restart) or 20
    S.autoplay = data.autoplay == true
    S.input    = data.input or "auto"
    modeBtn.Text  = "РЕЖИМ: " .. string.upper(S.mode)
    loopBtn.Text  = "ЦИКЛ: " .. (S.loop and "ВКЛ" or "ВИКЛ")
    loopBtn.BackgroundColor3 = S.loop and Color3.fromRGB(35,110,60) or Color3.fromRGB(45,60,95)
    autoBtn.Text  = "АВТОСТАРТ: " .. (S.autoplay and "ВКЛ" or "ВИКЛ")
    autoBtn.BackgroundColor3 = S.autoplay and Color3.fromRGB(35,110,60) or Color3.fromRGB(45,60,95)
    inputBtn.Text = "ВВІД: " .. string.upper(S.input)
    STATUS.Text = ("Завантажено %d подій"):format(#S.events)
    return true
end

--==================== автостарт ====================
task.spawn(function()
    if not loadMacro(false) then return end
    if not S.autoplay or #S.events == 0 then return end
    if getgenv().TDT_AutoStarted then return end
    getgenv().TDT_AutoStarted = true

    STATUS.Text = "Автостарт: очікування раунду..."
    local t0 = os.clock()
    while os.clock() - t0 < 60 do
        if S.playing or S.recording then return end
        if isRoundActive() then
            task.wait(2)
            startLoop()
            return
        end
        task.wait(0.5)
    end
    STATUS.Text = "Автостарт: раунд не визначено"
end)

--==================== анти-AFK ====================
track(task.spawn(function()
    while GUI.Parent do
        task.wait(45)
        pcall(function() VU:CaptureController() end)
        if not S.recording and not S.playing then
            pcall(function() VU:ClickButton1(UIS:GetMouseLocation()) end)
        end
    end
end))

track(UIS.InputBegan:Connect(function(i, gp)
    if gp then return end
    if i.KeyCode == Enum.KeyCode.RightControl then MAIN.Visible = not MAIN.Visible end
end))

getgenv().TDTMacroCleanup = function()
    for _, c in ipairs(CONNS) do pcall(function() c:Disconnect() end) end
    if OLD_NAMECALL then pcall(function() hookmetamethod(game, "__namecall", OLD_NAMECALL) end) end
    GUI:Destroy()
    getgenv().TDTMacroCleanup = nil
end
