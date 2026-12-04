local addonName, ns = ...

local function Help()
    ns.Say("/be lock | unlock | reset - control the Move bags handle and saved position.")
    ns.Say("/be reagent on|off - open native reagent storage beside the combined backpack.")
    ns.Say("/be autosort bags|bank|combat on|off - combat allows an attempt, not a bypass.")
    ns.Say("/be sort bags|bank - request a Blizzard sort now (or after combat).")
    ns.Say("/be keep|sell|clear [item ID or link] - omit ID to use hovered item; applies to all copies.")
    ns.Say("/be vendor [confirm|cancel] - preview or confirm sale of one marked stack at a vendor.")
    ns.Say("Keep marks do not block Blizzard's own sales, auctions, mail, or deletion.")
    ns.Say("/be status - settings, last sort requests, and missing events or APIs.")
end

local function OnOff(value)
    if value then return "on" end
    return "off"
end

local function Status()
    local db = ns.db
    if GetBuildInfo then
        local version, build, _, interface = GetBuildInfo()
        if ns.Readable(version) and ns.Readable(build) and ns.Readable(interface) then
            ns.Say(("Client %s build %s, interface %s."):format(tostring(version), tostring(build), tostring(interface)))
        end
    end
    ns.Say(("Move %s (%d, %d); reagent %s; auto-sort bags %s, bank %s, combat %s."):format(
        db.locked and "locked" or "unlocked", db.offsetX, db.offsetY, OnOff(db.reagent),
        OnOff(db.sortBags), OnOff(db.sortBank), OnOff(db.sortCombat)))
    local bags, bank = ns.SortStatus()
    ns.Say("Bags: " .. bags .. " Bank: " .. bank)
    local api = C_Container
    ns.Say(("API types: anchors=%s, sort bags=%s, sort bank=%s, item ID=%s, OpenBag=%s."):format(
        type(UpdateContainerFrameAnchors), type(api and api.SortBags), type(api and api.SortBankBags),
        type(api and api.GetContainerItemID), type(OpenBag)))
    for event, registered in pairs(ns.eventAvailable) do
        if not registered then ns.Say("Event unavailable: " .. event) end
    end
end

local function Lock(locked)
    ns.EndBagDrag()
    ns.db.locked = locked
    ns.RefreshBagLayout()
    ns.Say(locked and "Bag position locked." or "Drag the Move bags handle above your backpack.")
end

local sortOptions = { bags = "sortBags", bank = "sortBank", combat = "sortCombat" }
local commands = {
    help = Help,
    status = Status,
    lock = function() Lock(true) end,
    unlock = function() Lock(false) end,
    reset = function()
        ns.EndBagDrag()
        ns.db.offsetX, ns.db.offsetY = 0, 0
        ns.RefreshBagLayout()
        ns.Say("Bag position reset. Layout changes wait until combat ends.")
    end,
    reagent = function(arg)
        arg = arg:lower()
        if arg ~= "on" and arg ~= "off" then ns.Say("Use /be reagent on or off."); return end
        ns.db.reagent = arg == "on"
        ns.ScheduleReagent()
        ns.Say("Native reagent companion: " .. arg .. ".")
    end,
    autosort = function(arg)
        local area, option = arg:lower():match("^(%S+)%s+(%S+)$")
        local key = sortOptions[area]
        if not key or (option ~= "on" and option ~= "off") then
            ns.Say("Use /be autosort bags|bank|combat on|off.")
            return
        end
        ns.db[key] = option == "on"
        ns.Say("Auto-sort " .. area .. ": " .. option .. ".")
    end,
    sort = function(arg) ns.ManualSort(arg:lower()) end,
    keep = function(arg) ns.MarkItem("keep", arg) end,
    sell = function(arg) ns.MarkItem("sell", arg) end,
    clear = function(arg) ns.MarkItem(nil, arg) end,
    vendor = function(arg)
        arg = arg:lower()
        if arg == "confirm" then ns.ConfirmSale()
        elseif arg == "cancel" then ns.CancelSale(); ns.Say("Sale preview cleared.")
        elseif arg == "" then ns.PreviewSale()
        else ns.Say("Use /be vendor, /be vendor confirm, or /be vendor cancel.") end
    end,
}

function ns.RegisterCommands()
    SLASH_BACKPACKESSENTIALS1 = "/be"
    SLASH_BACKPACKESSENTIALS2 = "/backpackessentials"
    SlashCmdList.BACKPACKESSENTIALS = function(text)
        local command, arg = text:match("^%s*(%S+)%s*(.-)%s*$")
        local action = command and commands[command:lower()]
        if action then action(arg) else Help() end
    end
end

function BackpackEssentials_OpenCompartment()
    if ns.db then Help() end
end
