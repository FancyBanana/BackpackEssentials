local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local defaults = {
    offsetX = 0,
    offsetY = 0,
    locked = false,
    reagent = true,
    sortBags = true,
    sortBank = true,
    sortCombat = false,
    actionMessages = true,
}

-- Setup installs native hooks before queued layout and paint work runs.
local combatOrder = { "setup", "layout", "reagent", "marks" }
local afterCombat = {}
local nextFrame = {}

function ns.GetDefault(key)
    return defaults[key]
end

function ns.Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

function ns.Say(message)
    if ns.Readable(message) and type(message) == "string" then
        print("|cff72d8ffBackpack Essentials:|r " .. message)
    end
end

function ns.SayAction(message)
    if ns.db.actionMessages then
        ns.Say(message)
    end
end

function ns.InCombat()
    return InCombatLockdown ~= nil and InCombatLockdown()
end

function ns.GetContainerFunction(name)
    local fn = C_Container and C_Container[name]
    if type(fn) == "function" then
        return fn
    end
end

function ns.HasIdleCursor()
    if type(GetCursorInfo) ~= "function" or type(SpellIsTargeting) ~= "function" then
        return false
    end

    local cursor = GetCursorInfo()
    local targeting = SpellIsTargeting()
    return ns.Readable(cursor) and ns.Readable(targeting) and cursor == nil and not targeting
end

-- Only use for idempotent UI work. Never defer an item use or sale.
function ns.OutOfCombat(key, action)
    if ns.InCombat() then
        afterCombat[key] = action
        return
    end

    afterCombat[key] = nil
    action()
end

function ns.After(delay, action)
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(delay, action)
    else
        action()
    end
end

-- Coalesce bursts of native events and hooks without polling.
function ns.RunSoon(key, action)
    if nextFrame[key] then
        return
    end

    nextFrame[key] = true
    ns.After(0, function()
        nextFrame[key] = nil
        action()
    end)
end

local function CopySettings(old)
    if type(old) ~= "table" then
        old = {}
    end

    local db = { marks = {} }
    for key, default in pairs(defaults) do
        local value = old[key]
        if type(value) ~= type(default) then
            value = default
        elseif type(value) == "number" and (value ~= value or math.abs(value) > 10000) then
            value = default
        end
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

local function InitializeBags()
    ns.AddBindingRows()
    ns.InitBags()
end

local handlers = {
    PLAYER_LOGIN = InitializeBags,
    PLAYER_ENTERING_WORLD = InitializeBags,
}

function handlers.ADDON_LOADED(_, loadedName, containsBindings)
    if ns.db then
        if ns.Readable(containsBindings) and containsBindings then
            ns.AddBindingRows()
        end
        return
    end
    if not ns.Readable(loadedName) or loadedName ~= addonName then
        return
    end

    BackpackEssentialsDB = CopySettings(BackpackEssentialsDB)
    ns.db = BackpackEssentialsDB
    ns.InstallProtection()
    ns.RegisterSettings()
    ns.RegisterCommands()
end

function handlers.PLAYER_REGEN_DISABLED()
    ns.EndBagDrag()
    ns.CancelSale()
    ns.CancelExtraJunk()
end

function handlers.PLAYER_REGEN_ENABLED()
    local pending = afterCombat
    afterCombat = {}
    for _, key in ipairs(combatOrder) do
        local action = pending[key]
        if action then
            local ok, err = pcall(ns.OutOfCombat, key, action)
            if not ok then
                ns.Say("Deferred " .. key .. " failed.")
                ns.Say(err)
            end
        end
    end
    ns.AddBindingRows()
    ns.RecheckBulkSale()
    ns.RefreshJunkButton()
    ns.ResumeSorts()
end

function handlers.BANKFRAME_OPENED()
    ns.BankChanged(true)
end

function handlers.BANKFRAME_CLOSED()
    ns.BankChanged(false)
end

function handlers.BAG_UPDATE()
    ns.RecheckBulkSale()
end

function handlers.BAG_UPDATE_DELAYED()
    ns.ScheduleMarks()
    ns.RefreshJunkButton()
end

function handlers.BAG_SLOT_FLAGS_UPDATED()
    ns.RecheckBulkSale()
    ns.RefreshJunkButton()
end

function handlers.ITEM_LOCK_CHANGED()
    if MerchantFrame and MerchantFrame:IsVisible() then
        ns.RunSoon("junkButton", ns.RefreshJunkButton)
    end
end

function handlers.ITEM_DATA_LOAD_RESULT(_, id, success)
    if ns.Readable(id) and type(id) == "number" and ns.Readable(success) and success
        and ns.db.marks[id] == "sell" then
        handlers.ITEM_LOCK_CHANGED()
    end
end

function handlers.PLAYER_EQUIPMENT_CHANGED()
    ns.ScheduleReagent()
    handlers.ITEM_LOCK_CHANGED()
end

function handlers.MERCHANT_SHOW()
    ns.InstallProtection()
    ns.RefreshMarks()
    ns.ReturnSafeCursorAtVendor()
    ns.RefreshJunkButton()
end

handlers.MERCHANT_UPDATE = handlers.MERCHANT_SHOW

function handlers.CURSOR_CHANGED()
    ns.ReturnSafeCursorAtVendor()
    ns.RefreshJunkButton()
end

function handlers.MERCHANT_CLOSED()
    ns.CancelSale()
    ns.CancelBulkSale()
    ns.RefreshMarks()
end

function handlers.UI_SCALE_CHANGED()
    ns.RefreshBagLayout()
end

function handlers.DISPLAY_SIZE_CHANGED()
    ns.RefreshBagLayout()
end

local events = CreateFrame("Frame")
ns.eventAvailable = {}
for event in pairs(handlers) do
    ns.eventAvailable[event] = pcall(events.RegisterEvent, events, event)
end

events:SetScript("OnEvent", function(self, event, ...)
    if ns.db or event == "ADDON_LOADED" then
        handlers[event](self, ...)
    end
end)
