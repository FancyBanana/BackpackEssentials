local addonName, ns = ...

local defaults = {
    offsetX = 0, offsetY = 0, locked = false,
    reagent = true, sortBags = true, sortBank = true, sortCombat = false,
}
local queue = {}

function ns.Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

function ns.Say(message)
    if ns.Readable(message) and type(message) == "string" then
        print("|cff72d8ffBackpack Essentials:|r " .. message)
    end
end

function ns.InCombat()
    return InCombatLockdown and InCombatLockdown()
end

-- Use one keyed queue for any layout work that can touch native bag frames.
-- Never put purchases, sales, or crate/item use in this queue.
function ns.OutOfCombat(key, action)
    if ns.InCombat() then
        queue[key] = action
        return false
    end
    queue[key] = nil
    action()
    return true
end

local function CopySettings(old)
    old = type(old) == "table" and old or {}
    local db = { marks = {} }
    for key, default in pairs(defaults) do
        local value = old[key]
        if type(value) ~= type(default) then value = default end
        if type(value) == "number" and (value ~= value or math.abs(value) > 10000) then value = default end
        db[key] = value
    end
    if type(old.marks) == "table" then
        for id, mark in pairs(old.marks) do
            if type(id) == "number" and id > 0 and id < math.huge and id == math.floor(id)
                and (mark == "keep" or mark == "sell") then
                db.marks[id] = mark
            end
        end
    end
    return db
end

local handlers = {}

function handlers.ADDON_LOADED(frame, loadedName)
    if loadedName ~= addonName then return end
    BackpackEssentialsDB = CopySettings(BackpackEssentialsDB)
    ns.db = BackpackEssentialsDB
    frame:UnregisterEvent("ADDON_LOADED")
    ns.RegisterCommands()
end

function handlers.PLAYER_LOGIN()
    ns.InitBags()
    ns.BagsChanged()
end

function handlers.PLAYER_ENTERING_WORLD()
    ns.InitBags()
    ns.BagsChanged()
end

function handlers.PLAYER_REGEN_DISABLED()
    ns.EndBagDrag()
    ns.CancelSale()
end

function handlers.PLAYER_REGEN_ENABLED()
    local pending = queue
    queue = {}
    for key, action in pairs(pending) do ns.OutOfCombat(key, action) end
    ns.ResumeSorts()
end

function handlers.BANKFRAME_OPENED() ns.BankChanged(true) end
function handlers.BANKFRAME_CLOSED() ns.BankChanged(false) end
function handlers.BAG_UPDATE_DELAYED() ns.ScheduleMarks() end
function handlers.PLAYER_EQUIPMENT_CHANGED() ns.ScheduleReagent() end
function handlers.MERCHANT_CLOSED() ns.CancelSale() end
function handlers.UI_SCALE_CHANGED() ns.RefreshBagLayout() end
function handlers.DISPLAY_SIZE_CHANGED() ns.RefreshBagLayout() end

local events = CreateFrame("Frame")
ns.eventAvailable = {}
for event in pairs(handlers) do
    ns.eventAvailable[event] = pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" or ns.db then handlers[event](self, ...) end
end)
