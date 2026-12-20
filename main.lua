-- made by yua, yes im finna upload more
local replicatedStorage = game:GetService("ReplicatedStorage")
local httpService = game:GetService("HttpService")

local chess = replicatedStorage:WaitForChild("Chess", 15)
if not chess then
    error("ไม่พบโฟลเดอร์ Chess ใน ReplicatedStorage")
end

local engine = require(chess:WaitForChild("Engine"))
local bot = require(chess:WaitForChild("Bot"))

if type(loadstring) ~= "function" then
    error("โปรแกรมรันสคริปต์นี้ไม่รองรับ game:HttpGet")
end

local windUI
local loaded, loadError = pcall(function()
    windUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
end)

if not loaded or not windUI then
    error("โหลด WindUI ไม่สำเร็จ: " .. tostring(loadError))
end

local config_dir = "configs_yse"
local meta_file = "bestconfig.json"

local highlight_green = Color3.fromRGB(50, 205, 50)
local highlight_blue  = Color3.fromRGB(30, 144, 255)
local promotion_types = { q = 5, r = 4, b = 3, n = 2 }

local state = {
    autoPlay = false,
    model = "vortex bot",
    playDelay = 0.35,
    depth = 12,
    autoPlayChoice = "ดีที่สุดอันดับ 1",
    showBest = false,
    showSecond = false,
    autoloadConfig = false,
    currentConfig = "",
    autoRun = false,
    autoRunMode = "ไฟล์ Lua",
    autoRunPath = "",
    autoRunUrl = "",
    controller = nil,
    lastScan = 0,
    scanError = nil,
    workerRunning = false,
    destroyed = false,
    analysisBusy = false,
    analysisStartedAt = 0,
    analysisToken = 0,
    currentSession = nil,
    lastAutoFen = nil,
    lastFailFen = nil,
    best = nil,
    secondBest = nil
}

local ui = {}

local function notify(title, content, icon)
    windUI:Notify({ Title = title, Content = content, Icon = icon or "info", Duration = 3 })
end

local function ensureDir()
    if type(makefolder) == "function" and type(isfolder) == "function" then
        if not isfolder(config_dir) then
            makefolder(config_dir)
        end
    end
end

local function listConfigs()
    ensureDir()
    local list = {}
    if type(listfiles) == "function" then
        local files = listfiles(config_dir)
        if type(files) == "table" then
            for _, f in ipairs(files) do
                local name = string.match(f, "[^/\\]+$")
                if name then
                    name = string.match(name, "^(.+)%.json$")
                    if name and name ~= "" then
                        table.insert(list, name)
                    end
                end
            end
        end
    end
    table.sort(list)
    return list
end

local function saveConfig(name, data)
    ensureDir()
    if type(writefile) ~= "function" then return false end
    local path = config_dir .. "/" .. name .. ".json"
    writefile(path, httpService:JSONEncode(data))
    return true
end

local function loadConfig(name)
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
    local path = config_dir .. "/" .. name .. ".json"
    if not isfile(path) then return nil end
    local content = readfile(path)
    if type(content) ~= "string" then return nil end
    local okDec, data = pcall(function() return httpService:JSONDecode(content) end)
    if not okDec or type(data) ~= "table" then return nil end
    return data
end

local function deleteConfig(name)
    if type(delfile) == "function" then
        delfile(config_dir .. "/" .. name .. ".json")
    end
end

local function saveMeta()
    if type(writefile) ~= "function" then return end
    local meta = {
        autoloadConfig = state.autoloadConfig,
        currentConfig = state.currentConfig,
        autoRun = state.autoRun,
        autoRunMode = state.autoRunMode,
        autoRunPath = state.autoRunPath,
        autoRunUrl = state.autoRunUrl
    }
    writefile(meta_file, httpService:JSONEncode(meta))
end

local function loadMeta()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    if not isfile(meta_file) then return end
    local content = readfile(meta_file)
    if type(content) ~= "string" then return end
    local okDec, data = pcall(function() return httpService:JSONDecode(content) end)
    if not okDec or type(data) ~= "table" then return end
    if type(data.autoloadConfig) == "boolean" then state.autoloadConfig = data.autoloadConfig end
    if type(data.currentConfig) == "string" then state.currentConfig = data.currentConfig end
    if type(data.autoRun) == "boolean" then state.autoRun = data.autoRun end
    if type(data.autoRunMode) == "string" then state.autoRunMode = data.autoRunMode end
    if type(data.autoRunPath) == "string" then state.autoRunPath = data.autoRunPath end
    if type(data.autoRunUrl) == "string" then state.autoRunUrl = data.autoRunUrl end
end

local function queueAutoRun()
    if not state.autoRun then return false, "ระบบรันอัตโนมัติปิดอยู่" end

    local queueFn = queue_on_teleport or queueonteleport
    if type(queueFn) ~= "function" and type(syn) == "table" then
        queueFn = syn.queue_on_teleport
    end
    if type(queueFn) ~= "function" then
        return false, "Executor นี้ไม่มีระบบ Queue เมื่อย้ายเซิร์ฟเวอร์"
    end

    local queuedCode
    if state.autoRunMode == "ลิงก์ Raw GitHub" then
        local url = tostring(state.autoRunUrl or "")
        if url == "" or not string.match(url, "^https?://") then
            return false, "กรุณาใส่ลิงก์ Raw GitHub ให้ถูกต้อง"
        end
        queuedCode = string.format([[local source = game:HttpGet(%q); assert(loadstring(source))()]], url)
    else
        local path = tostring(state.autoRunPath or "")
        if path == "" then
            return false, "กรุณาใส่ตำแหน่งไฟล์ Lua ใน Executor"
        end
        queuedCode = string.format([[local source = readfile(%q); assert(loadstring(source))()]], path)
    end

    local ok, err = pcall(queueFn, queuedCode)
    if not ok then return false, tostring(err) end
    return true, "ตั้งค่าคิวรันหลังย้ายเซิร์ฟเวอร์แล้ว"
end

local function applyConfigData(data)
    if type(data) ~= "table" then return end
    if type(data.autoPlay) == "boolean" then state.autoPlay = data.autoPlay end
    if type(data.model) == "string" then state.model = data.model:lower() end
    if type(data.autoPlayChoice) == "string" then
        local choice = data.autoPlayChoice:lower()
        if choice == "second best" then choice = "ดีที่สุดอันดับ 2" end
        if choice == "first best" then choice = "ดีที่สุดอันดับ 1" end
        state.autoPlayChoice = choice
    end
    if type(data.playDelay) == "number" then state.playDelay = math.clamp(data.playDelay, 0.1, 2) end
    if type(data.depth) == "number" then state.depth = math.clamp(math.floor(data.depth), 4, 24) end
    if type(data.showBest) == "boolean" then state.showBest = data.showBest end
    if type(data.showSecond) == "boolean" then state.showSecond = data.showSecond end
end

local function getCurrentConfigData()
    return {
        autoPlay = state.autoPlay,
        model = state.model,
        playDelay = state.playDelay,
        depth = state.depth,
        autoPlayChoice = state.autoPlayChoice,
        showBest = state.showBest,
        showSecond = state.showSecond
    }
end

local function setControl(component, value)
    if not component then return end
    component:Set(value)
    component:SetValue(value)
end

local function refreshDropdown(component, values, currentValue)
    if not component then return end
    component:Refresh(values, true)
    if currentValue ~= nil then
        component:Set(currentValue)
    end
end


local invalidateAnalysis, isController, getUpvalueValues, findController, getPosition, currentFen, isMyTurn, moveBlockReason, clearArrows, clearBestArrow, clearSecondArrow, isArrowIntact, drawArrow, analyzeVortexBot, analyzeChessApi, analyzePosition, sendUciMove, startWorker, runAnalysis, setAutoPlay

loadMeta()
if state.autoloadConfig and state.currentConfig ~= "" then
    local data = loadConfig(state.currentConfig)
    if data then applyConfigData(data) end
end
state.model = state.model:lower()
if state.model == "lichess" then state.model = "chess api" end
if state.autoPlayChoice == "first best" then state.autoPlayChoice = "ดีที่สุดอันดับ 1" end
if state.autoPlayChoice == "second best" then state.autoPlayChoice = "ดีที่สุดอันดับ 2" end

local Window = windUI:CreateWindow({
    Title = "mick_2009 × RoChess",
    Author = "จัดทำโดย mick_2009",
    Icon = "circle-star",
    Folder = "rochessyuaconfigthinglol",
    Size = UDim2.fromOffset(590, 500),
    MinSize = Vector2.new(500, 400),
    Theme = "Dark",
    Resizable = true,
    HideSearchBar = false,
    ScrollBarEnabled = true
})

pcall(function()
    Window:SetToggleKey(Enum.KeyCode.K)
end)

local VortexTab = Window:Tab({ Title = "หลัก", Icon = "cpu" })
local ClosetTab = Window:Tab({ Title = "การแสดงผล", Icon = "shirt" })
local SettingsTab = Window:Tab({ Title = "ตั้งค่า", Icon = "settings" })

local VortexSection = VortexTab:Section({ Title = "ระบบวิเคราะห์หมากรุก", Box = true, Opened = true })
local ClosetSection = ClosetTab:Section({ Title = "การแสดงผล", Box = true, Opened = true })
local ConfigsSection = SettingsTab:Section({ Title = "จัดการการตั้งค่า", Box = true, Opened = true })
local AutoSection = SettingsTab:Section({ Title = "โหลดการตั้งค่าอัตโนมัติ", Box = true, Opened = true })
local AutoRunSection = SettingsTab:Section({ Title = "รันสคริปต์อัตโนมัติหลังย้ายเซิร์ฟเวอร์", Box = true, Opened = true })

ui.autoPlayToggle = VortexSection:Toggle({
    Title = "เดินหมากอัตโนมัติ",
    Desc = "ให้บอทเลือกและเดินหมากให้อัตโนมัติ",
    Value = state.autoPlay,
    Callback = function(value)
        setAutoPlay(value)
    end
})


setAutoPlay = function(value)
    if state.autoPlay == value then return end
    state.autoPlay = value
    if value then
        state.lastAutoFen = nil
        startWorker()
        notify("เดินหมากอัตโนมัติ", "เปิดใช้งานแล้ว", "play")
    else
        notify("เดินหมากอัตโนมัติ", "ปิดใช้งานแล้ว", "circle-stop")
    end
end

ui.autoPlayKeybind = VortexSection:Keybind({
    Title = "ปุ่มลัดเดินหมากอัตโนมัติ",
    Desc = "กดปุ่ม J เพื่อเปิดหรือปิดการเดินหมากอัตโนมัติ",
    Value = Enum.KeyCode.J,
    Callback = function()
        local newValue = not state.autoPlay
        -- :Set first in its own pcall so the toggle visually flips AND fires its
        -- callback (which calls setAutoPlay). Separate pcall from :SetValue so
        -- if one method is missing on this WindUI fork the other still runs.
        pcall(function() ui.autoPlayToggle:Set(newValue) end)
        pcall(function() ui.autoPlayToggle:SetValue(newValue) end)
        -- if :Set didn't fire the callback (or errored), state.autoPlay is still
        -- the old value â€” fall back to calling setAutoPlay directly.
        if state.autoPlay ~= newValue then
            setAutoPlay(newValue)
        end
    end
})

ui.modelDropdown = VortexSection:Dropdown({
    Title = "เลือกเอนจินวิเคราะห์",
    Desc = "เลือกตัวช่วยวิเคราะห์ตำแหน่งหมาก",
    Values = { "vortex bot", "chess api" },
    Value = state.model,
    Callback = function(value)
        state.model = value
        invalidateAnalysis(true)
        clearArrows()
        notify("เปลี่ยนเอนจินแล้ว", "กำลังใช้ " .. value, "cpu")
    end
})

ui.moveDelaySlider = VortexSection:Slider({
    Title = "ระยะเวลารอก่อนเดิน",
    Desc = "กำหนดเวลาหน่วงก่อนระบบเดินหมากอัตโนมัติ",
    Step = 0.05,
    Value = { Min = 0.1, Max = 2, Default = state.playDelay },
    Callback = function(value)
        state.playDelay = math.clamp(tonumber(value) or 0.35, 0.1, 2)
    end
})

ui.depthSlider = VortexSection:Slider({
    Title = "ระดับความลึกในการคิด",
    Desc = "ค่ายิ่งสูงจะวิเคราะห์ได้ละเอียดขึ้น แต่อาจใช้เวลานานขึ้น",
    Step = 1,
    Value = { Min = 4, Max = 24, Default = state.depth },
    Callback = function(value)
        state.depth = math.clamp(math.floor(tonumber(value) or 12), 4, 24)
        invalidateAnalysis(true)
        clearArrows()
    end
})

ui.autoPlayDropdown = VortexSection:Dropdown({
    Title = "รูปแบบการเดินอัตโนมัติ",
    Desc = "เลือกว่าจะให้ระบบใช้หมากที่ดีที่สุดลำดับใด",
    Values = { "ดีที่สุดอันดับ 1", "ดีที่สุดอันดับ 2" },
    Value = state.autoPlayChoice,
    Callback = function(value)
        state.autoPlayChoice = value
        state.lastAutoFen = nil
        notify("รูปแบบการเดินอัตโนมัติ", value, "move")
    end
})

ui.showBestToggle = ClosetSection:Toggle({
    Title = "แสดงตาที่ดีที่สุด",
    Desc = "แสดงลูกศรสีเขียวเพื่อบอกตาที่ดีที่สุด",
    Value = state.showBest,
    Callback = function(value)
        state.showBest = value
        local app = state.controller
        if not value then
            clearBestArrow(app)
        end
        if value and not state.workerRunning then
            startWorker()
        end
    end
})

ui.showSecondToggle = ClosetSection:Toggle({
    Title = "แสดงตาที่ดีที่สุดอันดับ 2",
    Desc = "แสดงลูกศรสีน้ำเงินเพื่อบอกตาที่ดีที่สุดอันดับ 2",
    Value = state.showSecond,
    Callback = function(value)
        state.showSecond = value
        local app = state.controller
        if not value then
            clearSecondArrow(app)
        end
        if value and not state.workerRunning then
            startWorker()
        end
    end
})

local configNameInput = ""
ui.chooseConfigDropdown = nil

ConfigsSection:Input({
    Title = "ตั้งชื่อชุดการตั้งค่า",
    Desc = "ใส่ชื่อสำหรับชุดการตั้งค่าใหม่",
    Value = "",
    InputIcon = "pen",
    Type = "Input",
    Placeholder = "เช่น config-1",
    Callback = function(value)
        configNameInput = tostring(value or "")
    end
})

ConfigsSection:Button({
    Title = "สร้างชุดการตั้งค่า",
    Icon = "file-plus",
    Callback = function()
        local name = configNameInput
        if name == "" then
            notify("ยังไม่ได้ตั้งชื่อ", "กรุณาใส่ชื่อชุดการตั้งค่าก่อน", "circle-alert")
            return
        end
        if saveConfig(name, getCurrentConfigData()) then
            state.currentConfig = name
            saveMeta()
            notify("สร้างชุดการตั้งค่าแล้ว", name, "check")
            refreshDropdown(ui.chooseConfigDropdown, listConfigs(), name)
        else
            notify("เกิดข้อผิดพลาด", "สร้างชุดการตั้งค่าไม่สำเร็จ", "circle-alert")
        end
    end
})

ui.chooseConfigDropdown = ConfigsSection:Dropdown({
    Title = "เลือกชุดการตั้งค่า",
    Desc = "เลือกชุดการตั้งค่าที่ต้องการใช้งาน",
    Values = listConfigs(),
    Value = state.currentConfig,
    Callback = function(value)
        state.currentConfig = value
        local data = loadConfig(value)
        if data then
            applyConfigData(data)
            setControl(ui.autoPlayToggle, state.autoPlay)
            setControl(ui.modelDropdown, state.model)
            setControl(ui.moveDelaySlider, state.playDelay)
            setControl(ui.depthSlider, state.depth)
            setControl(ui.autoPlayDropdown, state.autoPlayChoice)
            setControl(ui.showBestToggle, state.showBest)
            setControl(ui.showSecondToggle, state.showSecond)
            invalidateAnalysis(true)
            clearArrows()
            saveMeta()
            if state.autoPlay or state.showBest or state.showSecond then
                startWorker()
            end
            notify("โหลดชุดการตั้งค่าแล้ว", value, "check")
        end
    end
})

ConfigsSection:Button({
    Title = "บันทึกทับชุดการตั้งค่า",
    Icon = "save",
    Callback = function()
        if state.currentConfig == "" then
            notify("ยังไม่ได้เลือกชุดการตั้งค่า", "กรุณาเลือกชุดการตั้งค่าก่อน", "circle-alert")
            return
        end
        if saveConfig(state.currentConfig, getCurrentConfigData()) then
            notify("บันทึกแล้ว", state.currentConfig, "check")
        else
            notify("บันทึกไม่สำเร็จ", "เกิดข้อผิดพลาดขณะบันทึกชุดการตั้งค่า", "circle-alert")
        end
    end
})

ConfigsSection:Button({
    Title = "ลบชุดการตั้งค่า",
    Icon = "trash",
    Callback = function()
        if state.currentConfig == "" then
            notify("ยังไม่ได้เลือกชุดการตั้งค่า", "กรุณาเลือกชุดการตั้งค่าที่ต้องการลบ", "circle-alert")
            return
        end
        deleteConfig(state.currentConfig)
        local deleted = state.currentConfig
        state.currentConfig = ""
        saveMeta()
        refreshDropdown(ui.chooseConfigDropdown, listConfigs(), "")
        notify("ลบชุดการตั้งค่าแล้ว", deleted, "check")
    end
})

ui.autoRunModeDropdown = AutoRunSection:Dropdown({
    Title = "รูปแบบการโหลดสคริปต์",
    Desc = "เลือกว่าจะโหลดจากไฟล์ในเครื่องหรือจาก Raw GitHub",
    Values = { "ไฟล์ Lua", "ลิงก์ Raw GitHub" },
    Value = state.autoRunMode,
    Callback = function(value)
        state.autoRunMode = value
        saveMeta()
        if state.autoRun then
            local ok, message = queueAutoRun()
            notify("รันอัตโนมัติ", message, ok and "check" or "circle-alert")
        end
    end
})

local autoRunPathInput = state.autoRunPath
AutoRunSection:Input({
    Title = "ตำแหน่งไฟล์ Lua",
    Desc = "ใส่ path ของไฟล์ที่บันทึกไว้ใน Executor เช่น scripts/rochess.lua",
    Value = autoRunPathInput,
    Placeholder = "scripts/rochess.lua",
    Callback = function(value)
        state.autoRunPath = tostring(value or "")
        saveMeta()
    end
})

local autoRunUrlInput = state.autoRunUrl
AutoRunSection:Input({
    Title = "ลิงก์ Raw GitHub",
    Desc = "ใส่ลิงก์ Raw ของสคริปต์เวอร์ชันที่ต้องการแจก",
    Value = autoRunUrlInput,
    Placeholder = "https://raw.githubusercontent.com/.../rochess.lua",
    Callback = function(value)
        state.autoRunUrl = tostring(value or "")
        saveMeta()
    end
})

ui.autoRunToggle = AutoRunSection:Toggle({
    Title = "รันอัตโนมัติหลังย้ายเซิร์ฟเวอร์",
    Desc = "ให้ Executor เข้าคิวโหลด RoChess อีกครั้งเมื่อเกมย้ายเซิร์ฟเวอร์ (ต้องรองรับ Queue on Teleport)",
    Value = state.autoRun,
    Callback = function(value)
        state.autoRun = value
        saveMeta()
        if value then
            local ok, message = queueAutoRun()
            notify("รันอัตโนมัติ", message, ok and "check" or "circle-alert")
            if not ok then
                state.autoRun = false
                saveMeta()
                pcall(function() ui.autoRunToggle:Set(false) end)
                pcall(function() ui.autoRunToggle:SetValue(false) end)
            end
        else
            notify("รันอัตโนมัติ", "ปิดใช้งานแล้ว", "circle-stop")
        end
    end
})

AutoRunSection:Button({
    Title = "อัปเดตคิวรันอัตโนมัติ",
    Icon = "refresh-cw",
    Callback = function()
        local ok, message = queueAutoRun()
        notify("รันอัตโนมัติ", message, ok and "check" or "circle-alert")
    end
})

ui.autoloadConfigToggle = AutoSection:Toggle({
    Title = "โหลดชุดการตั้งค่าอัตโนมัติ",
    Desc = "โหลดชุดการตั้งค่าล่าสุดโดยอัตโนมัติเมื่อเปิดใช้งานสคริปต์",
    Value = state.autoloadConfig,
    Callback = function(value)
        state.autoloadConfig = value
        saveMeta()
        notify("โหลดการตั้งค่าอัตโนมัติ", value and "เปิดใช้งาน" or "ปิดใช้งาน", value and "check" or "x")
    end
})

notify("พร้อมใช้งาน", "mick_2009 × RoChess เริ่มทำงานแล้ว", "check")

if state.autoRun then
    local queued, queueMessage = queueAutoRun()
    if not queued then notify("รันอัตโนมัติ", queueMessage, "circle-alert") end
end

invalidateAnalysis = function(clearSecondBest)
    state.best = nil
    if clearSecondBest then
        state.secondBest = nil
    end
    state.lastAutoFen = nil
    state.lastFailFen = nil
end

isController = function(value)
    if type(value) ~= "table" then return false end
    local board = value.board
    if type(board) ~= "table" then return false end
    if type(value.render) ~= "function"
        or type(value.onBoardMove) ~= "function"
        or type(value.setSession) ~= "function" then
        return false
    end
    return type(board.setTint) == "function" and type(board.setArrow) == "function"
end

getUpvalueValues = function(fn)
    local values = {}
    if type(debug) == "table" and type(debug.getupvalues) == "function" then
        local ok, result = pcall(function() return debug.getupvalues(fn) end)
        if ok and type(result) == "table" then
            for _, v in pairs(result) do table.insert(values, v) end
        end
    end
    if #values == 0 and type(debug) == "table" and type(debug.getupvalue) == "function" then
        for i = 1, 60 do
            local ok, name, val = pcall(function() return debug.getupvalue(fn, i) end)
            if not ok or name == nil then break end
            table.insert(values, val ~= nil and val or name)
        end
    end
    return values
end

findController = function(force)
    if state.controller and isController(state.controller) then
        return state.controller
    end
    if not force and os.clock() - state.lastScan < 1 then
        return nil
    end
    state.lastScan = os.clock()
    state.controller = nil
    state.scanError = nil

    if type(getgc) ~= "function" then
        state.scanError = "executor doesnt expose getgc"
        return nil
    end

    local objects = getgc(true)
    if type(objects) ~= "table" then
        objects = getgc()
    end
    if type(objects) ~= "table" then
        return nil
    end

    for _, obj in pairs(objects) do
        if isController(obj) then
            state.controller = obj
            return obj
        end
    end

    for _, obj in pairs(objects) do
        if type(obj) == "function" then
            for _, upv in ipairs(getUpvalueValues(obj)) do
                if isController(upv) then
                    state.controller = upv
                    return upv
                end
            end
        end
    end

    return nil
end

getPosition = function(app)
    if not app then
        return nil, nil
    end
    local session = app.session
    if type(session) ~= "table" then
        return nil, nil
    end
    if type(session.engine) ~= "table" or type(session.engine.getFen) ~= "function" then
        return session, nil
    end
    local fen = session.engine:getFen()
    if type(fen) ~= "string" or fen == "" then
        return session, nil
    end
    return session, fen, nil
end

currentFen = function(session)
    if not session or type(session.engine) ~= "table" then return nil end
    local fen = session.engine:getFen()
    if type(fen) == "string" then return fen end
    return nil
end

isMyTurn = function(session)
    if not session then return false end
    if type(session.isMyTurn) == "function" then
        local r = session:isMyTurn()
        if type(r) == "boolean" then return r end
    end
    local fen = currentFen(session)
    local side = fen and string.match(fen, "^[^ ]+%s+([wb])")
    local sideValue = side == "w" and 1 or side == "b" and -1 or nil
    return sideValue ~= nil and session.myColor ~= nil and sideValue == session.myColor
end

moveBlockReason = function(session)
    if not session then return true end
    if session.over then return true end
    if type(session.ucis) == "table"
        and type(session.viewPly) == "number"
        and session.viewPly < #session.ucis then
        return true
    end
    if not isMyTurn(session) then return true end
    return false
end

clearArrows = function(app)
    app = app or state.controller
    if not app or not app.board then return end
    app.board:setTint("best_arrow", nil)
    app.board:setArrow("best_arrow", nil)
    app.board:setTint("second_best_arrow", nil)
    app.board:setArrow("second_best_arrow", nil)
end

clearBestArrow = function(app)
    app = app or state.controller
    if not app or not app.board then return end
    app.board:setTint("best_arrow", nil)
    app.board:setArrow("best_arrow", nil)
end

clearSecondArrow = function(app)
    app = app or state.controller
    if not app or not app.board then return end
    app.board:setTint("second_best_arrow", nil)
    app.board:setArrow("second_best_arrow", nil)
end

isArrowIntact = function(app, name, fromIndex, toIndex, color)
    local board = app and app.board
    if not board then return false end
    local arrows = board.arrows
    if type(arrows) ~= "table" then return false end
    local existing = arrows[name]
    if type(existing) ~= "table" then return false end
    if existing.from ~= fromIndex or existing.to ~= toIndex or existing.color ~= color then
        return false
    end
    local parts = existing.parts
    if type(parts) ~= "table" or #parts == 0 or parts[1] == nil then return false end
    local p1 = parts[1]
    if typeof(p1) == "Instance" and p1.Parent == nil then return false end
    return true
end

drawArrow = function(app, name, uci, color)
    if not app or not app.board then return false end
    if type(uci) ~= "string" or #uci < 4 then return false end
    local fromIndex = engine.algToIndex64(string.sub(uci, 1, 2))
    local toIndex = engine.algToIndex64(string.sub(uci, 3, 4))
    if type(fromIndex) ~= "number" or type(toIndex) ~= "number" then return false end

    if isArrowIntact(app, name, fromIndex, toIndex, color) then
        return true
    end

    app.board:setTint(name, fromIndex, color, 0.35)
    app.board:setArrow(name, fromIndex, toIndex, color, 0.6)
    return true
end

analyzeVortexBot = function(fen, depth, token)
    if not (type(bot.buildEngine) == "function" and type(bot.Search) == "table"
        and type(bot.Search.new) == "function") then
        return nil
    end

    local okPos, position = pcall(function() return bot.buildEngine(fen, {}) end)
    if not okPos or type(position) ~= "table"
        or type(position.legalMoves) ~= "function"
        or type(position.moveToUci) ~= "function" then
        return nil
    end

    local okSearch, search = pcall(function() return bot.Search.new(position) end)
    if not okSearch or type(search) ~= "table" or type(search.rootScores) ~= "function" then
        return nil
    end

    local deadline = os.clock() + 0.5
    search.deadline = deadline
    search.soft = deadline
    search.slice = 0.004
    search.sliceStart = os.clock()
    search.cancelled = function() return state.destroyed or token ~= state.analysisToken end
    search.multiPV = 2

    local scores
    local multiScores
    local completedDepth = 0
    local multiDepth = 0
    local maxDepth = math.clamp(math.floor(depth), 2, 18)
    for d = 1, maxDepth do
        if state.destroyed or token ~= state.analysisToken or os.clock() >= deadline then
            break
        end
        local okS, s = pcall(function() return search:rootScores(d) end)
        if not okS or type(s) ~= "table" or #s == 0 then break end
        scores = s
        completedDepth = d
        if #s >= 2 then
            multiScores = s
            multiDepth = d
        end
        if search.stop then break end
    end

    if type(multiScores) == "table" and #multiScores >= 2 then
        scores = multiScores
        completedDepth = multiDepth
    end

    if type(scores) ~= "table" or #scores == 0 then
        return nil
    end

    table.sort(scores, function(a, b)
        local sa = tonumber(a and a.score) or 0
        local sb = tonumber(b and b.score) or 0
        if sa == sb then return (a and a.move or 0) < (b and b.move or 0) end
        return sa > sb
    end)

    local moves = {}
    local seen = {}
    for i = 1, #scores do
        if #moves >= 2 then break end
        local uci = position:moveToUci(scores[i].move)
        if type(uci) == "string" and uci ~= "" and not seen[uci] then
            seen[uci] = true
            table.insert(moves, {
                uci = uci,
                score = tonumber(scores[i].score) or 0,
                depth = completedDepth,
                source = "vortex bot"
            })
        end
    end

    if #moves == 0 then
        return moves
    end
    return moves
end

analyzeChessApi = function(fen, token)
    local requestFn = request or http_request or (typeof(syn) == "table" and syn.request) or (typeof(http) == "table" and http.request)
    if type(requestFn) ~= "function" then
        return nil
    end

    local body = httpService:JSONEncode({
        fen = fen,
        depth = math.clamp(math.floor(state.depth), 1, 18),
        maxThinkingTime = 100,
        variants = 2
    })

    local response
    for attempt = 1, 3 do
        if state.destroyed or token ~= state.analysisToken then return nil end
        local ok, resp = pcall(function() return requestFn({
            Url = "https://chess-api.com/v1",
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = body,
            Timeout = 5
        }) end)
        if ok and type(resp) == "table" and resp.StatusCode == 200 then
            response = resp
            break
        end
        if attempt < 3 then
            task.wait(0.5)
        end
    end

    if not response then return nil end

    local okDec, data = pcall(function() return httpService:JSONDecode(response.Body) end)
    if not okDec or type(data) ~= "table" then
        return nil
    end

    if type(data.move) ~= "string"
        or not string.match(data.move, "^[a-h][1-8][a-h][1-8][qrbn]?$") then
        return nil
    end

    local moves = {
        {
            uci = data.move,
            score = tonumber(data.score) or 0,
            depth = tonumber(data.depth) or 0,
            source = "chess api"
        }
    }

    if type(data.moveAlternatives) == "string" then
        for alt in string.gmatch(data.moveAlternatives, "[^,]+") do
            alt = string.gsub(alt, "^%s+", "")
            alt = string.gsub(alt, "%s+$", "")
            if alt ~= data.move and string.match(alt, "^[a-h][1-8][a-h][1-8][qrbn]?$") then
                table.insert(moves, { uci = alt, score = 0, depth = 0, source = "chess api" })
                if #moves >= 2 then break end
            end
        end
    end

    return moves
end

analyzePosition = function(fen, token)
    local useChessApiFirst = state.model == "chess api"
    local first, firstErr = useChessApiFirst and analyzeChessApi(fen, token)
        or analyzeVortexBot(fen, state.depth, token)
    if first and #first >= 1 then return first end

    local second, secondErr = useChessApiFirst
        and analyzeVortexBot(fen, state.depth, token)
        or analyzeChessApi(fen, token)
    if second and #second >= 1 then return second end

    return nil, secondErr or firstErr
end

sendUciMove = function(app, session, fen, uci)
    if state.destroyed then return false end
    if not app or app.session ~= session then return false end
    if currentFen(session) ~= fen then return false end

    if moveBlockReason(session) then return false end

    if type(uci) ~= "string" or not string.match(uci, "^[a-h][1-8][a-h][1-8][qrbn]?$") then
        return false
    end

    local fromIndex = engine.algToIndex64(string.sub(uci, 1, 2))
    local toIndex = engine.algToIndex64(string.sub(uci, 3, 4))
    local promoLetter = string.sub(uci, 5, 5)
    local promoType = promotion_types[promoLetter]

    if type(fromIndex) ~= "number" or type(toIndex) ~= "number" then
        return false
    end

    local moveHandler = app.onBoardMove
    if type(moveHandler) ~= "function" then
        return false
    end

    local ok, response = pcall(function() return moveHandler(fromIndex, toIndex, promoType, false) end)
    if not ok then
        return false
    end
    if response == false then
        return false
    end
    return true
end

runAnalysis = function(app, session, fen, isForAutoplay)
    if state.destroyed then return false end
    if state.analysisBusy then
        return false
    end

    state.analysisBusy = true
    state.analysisStartedAt = os.clock()
    state.analysisToken += 1
    local token = state.analysisToken

    task.spawn(function()
        local ok, moves = pcall(function() return analyzePosition(fen, token) end)

        if token ~= state.analysisToken or state.destroyed then
            state.analysisBusy = false
            return
        end

        state.analysisBusy = false

        if not ok then
            state.lastFailFen = fen
            state.lastAutoFen = fen
            return
        end

        local drawOk, drawErr = pcall(function()
            if not moves or #moves == 0 then
                state.best = nil
                state.secondBest = nil
                state.lastFailFen = fen
                state.lastAutoFen = fen
                clearArrows(app)
                return
            end

            if not app or app.session ~= session or currentFen(session) ~= fen then
                return
            end

            state.lastFailFen = nil
            state.best = { session = session, fen = fen, uci = moves[1].uci }
            if moves[2] then
                state.secondBest = { session = session, fen = fen, uci = moves[2].uci }
            else
                state.secondBest = nil
                clearSecondArrow(app)
            end

            local myTurn = isMyTurn(session)

            if isForAutoplay and state.autoPlay and myTurn then
                if state.showBest then
                    drawArrow(app, "best_arrow", state.best.uci, highlight_green)
                end
                if state.showSecond and state.secondBest then
                    drawArrow(app, "second_best_arrow", state.secondBest.uci, highlight_blue)
                end

                task.wait(state.playDelay)
                if state.destroyed or token ~= state.analysisToken then return end
                if not state.autoPlay then return end
                if not app or app.session ~= session or currentFen(session) ~= fen then return end

                local chosen
                if state.autoPlayChoice == "ดีที่สุดอันดับ 2" and state.secondBest then
                    chosen = state.secondBest.uci
                else
                    chosen = state.best.uci
                end

                sendUciMove(app, session, fen, chosen)
                state.lastAutoFen = fen
            elseif myTurn then
                if state.showBest then
                    drawArrow(app, "best_arrow", state.best.uci, highlight_green)
                end
                if state.showSecond and state.secondBest then
                    drawArrow(app, "second_best_arrow", state.secondBest.uci, highlight_blue)
                end
                state.lastAutoFen = fen
            end
        end)

        if not drawOk then
        end
    end)

    return true
end

startWorker = function()
    if state.workerRunning or state.destroyed then return end
    state.workerRunning = true

    task.spawn(function()
        while not state.destroyed and (state.autoPlay or state.showBest or state.showSecond) do
            local ok, err = pcall(function()
                if state.analysisBusy and os.clock() - state.analysisStartedAt > 20 then
                    state.analysisBusy = false
                    state.analysisToken += 1
                end

                local app = findController(false)
                if app then
                    local session, fen = getPosition(app)
                    if session then
                        if state.currentSession ~= session then
                            state.currentSession = session
                            state.lastAutoFen = nil
                            state.lastFailFen = nil
                            state.best = nil
                            state.secondBest = nil
                            clearArrows(app)
                        end

                        if state.showBest then
                            if state.best and state.best.session == session and state.best.fen == fen then
                                drawArrow(app, "best_arrow", state.best.uci, highlight_green)
                            else
                                clearBestArrow(app)
                            end
                        end

                        if state.showSecond then
                            if state.secondBest and state.secondBest.session == session and state.secondBest.fen == fen then
                                drawArrow(app, "second_best_arrow", state.secondBest.uci, highlight_blue)
                            else
                                clearSecondArrow(app)
                            end
                        end

                        if fen then
                            local myTurn = isMyTurn(session)
                            local hasCached = state.best
                                and state.best.session == session
                                and state.best.fen == fen

                            local canPlay = state.autoPlay and myTurn
                                and not moveBlockReason(session)
                            local needsPlay = canPlay and state.lastAutoFen ~= fen
                                and state.lastFailFen ~= fen
                            local canShowArrow = (state.showBest or state.showSecond)
                                and myTurn and not state.autoPlay
                            local needsAnalyzeForArrow = canShowArrow and not hasCached
                                and state.lastFailFen ~= fen

                            if not state.analysisBusy and (needsPlay or needsAnalyzeForArrow) then
                                if needsPlay then
                                    state.lastAutoFen = fen
                                    runAnalysis(app, session, fen, true)
                                else
                                    runAnalysis(app, session, fen, false)
                                end
                            end
                        end
                    end
                end
            end)

            if not ok then
            end
            task.wait(0.05)
        end

        state.workerRunning = false
        if not state.destroyed and (state.autoPlay or state.showBest or state.showSecond) then
            startWorker()
        end
    end)
end

if state.autoPlay or state.showBest or state.showSecond then
    startWorker()
end

print("mick_2009 × RoChess | พร้อมใช้งาน")