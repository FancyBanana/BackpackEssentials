local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local function Help()
    ns.Say("/be settings - open Backpack Essentials settings. /be binds - open Blizzard Keybindings.")
    ns.Say("/be messages on|off - show or hide routine action feedback in chat.")
    ns.Say("/be lock | unlock | reset - control the Move bags handle and saved position.")
    ns.Say("/be reagent on|off - open native reagent storage beside the combined backpack.")
    ns.Say("/be autosort bags|bank|combat on|off - combat allows an attempt, not a bypass.")
    ns.Say("/be sort bags|bank - request a Blizzard sort now (or after combat).")
    ns.Say("/be keep|sell [item ID or link] - toggle the mark for all copies; omit ID to use hovered item.")
    ns.Say("/be clear [item ID or link] - remove the mark directly.")
    ns.Say("/be vendor [confirm|cancel] - preview or confirm sale of one Trash-marked stack.")
    ns.Say("Sell All Junk also sells eligible Trash-marked stacks when supported by the client.")
    ns.Say("Safe guards mouse clicks on bag slots at vendors and recognized delete prompts out of combat. Gamepad selling and other paths can bypass it.")
    ns.Say("/be status - settings, last sort requests, and missing events or APIs.")
end

local function OnOff(value)
    return value and "on" or "off"
end

local function Availability(fn)
    return type(fn) == "function" and "available" or "missing"
end

local function Status()
    local db = ns.db
    if type(GetBuildInfo) == "function" then
        local version, build, _, interface = GetBuildInfo()
        if ns.Readable(version) and ns.Readable(build) and ns.Readable(interface) then
            ns.Say(("Client %s build %s, interface %s."):format(tostring(version), tostring(build), tostring(interface)))
        end
    end

    ns.Say(("Move %s (%d, %d); reagent %s; auto-sort bags %s, bank %s, combat %s."):format(
        db.locked and "locked" or "unlocked", db.offsetX, db.offsetY, OnOff(db.reagent),
        OnOff(db.sortBags), OnOff(db.sortBank), OnOff(db.sortCombat)))

    ns.Say("Action messages: " .. OnOff(db.actionMessages) .. ".")
    local bags, bank = ns.SortStatus()
    ns.Say("Bags: " .. bags .. " Bank: " .. bank)
    ns.Say(ns.JunkStatus())
    ns.Say(("API availability: anchors=%s, sort bags=%s, sort bank=%s, item ID=%s, OpenBag=%s."):format(
        Availability(UpdateContainerFrameAnchors), Availability(ns.GetContainerFunction("SortBags")),
        Availability(ns.GetContainerFunction("SortBank")), Availability(ns.GetContainerFunction("GetContainerItemID")),
        Availability(OpenBag)))

    for event, registered in pairs(ns.eventAvailable) do
        if not registered then
            ns.Say("Event unavailable: " .. event)
        end
    end
end

local function SetLocked(locked)
    ns.SetOption("locked", locked)
    ns.SayAction(locked and "Bag position locked." or "Drag the Move bags handle above your backpack.")
end

local function ResetPosition()
    ns.EndBagDrag()
    ns.db.offsetX, ns.db.offsetY = 0, 0
    ns.RefreshBagLayout()
    ns.SayAction("Bag position reset. Layout changes wait until combat ends.")
end

local function SetReagent(arg)
    local option = arg:lower()
    if option ~= "on" and option ~= "off" then
        ns.Say("Use /be reagent on or off.")
        return
    end

    ns.SetOption("reagent", option == "on")
    ns.SayAction("Native reagent companion: " .. option .. ".")
end

local function SetMessages(arg)
    local option = arg:lower()
    if option ~= "on" and option ~= "off" then
        ns.Say("Use /be messages on or off.")
        return
    end

    ns.SetOption("actionMessages", option == "on")
    ns.Say("Action messages: " .. option .. ".")
end

local sortOptions = { bags = "sortBags", bank = "sortBank", combat = "sortCombat" }

local function SetAutoSort(arg)
    local area, option = arg:lower():match("^(%S+)%s+(%S+)$")
    local key = sortOptions[area]
    if not key or (option ~= "on" and option ~= "off") then
        ns.Say("Use /be autosort bags|bank|combat on|off.")
        return
    end

    ns.SetOption(key, option == "on")
    ns.SayAction("Auto-sort " .. area .. ": " .. option .. ".")
end

local vendorCommands = {
    [""] = ns.PreviewSale,
    confirm = ns.ConfirmSale,
    cancel = function()
        ns.CancelSale()
        ns.SayAction("Sale preview cleared.")
    end,
}

local function Vendor(arg)
    local action = vendorCommands[arg:lower()]
    if action then
        action()
    else
        ns.Say("Use /be vendor, /be vendor confirm, or /be vendor cancel.")
    end
end

local commands = {
    help = Help,
    settings = ns.OpenSettings,
    binds = ns.OpenKeybindings,
    status = Status,
    reset = ResetPosition,
    messages = SetMessages,
    reagent = SetReagent,
    autosort = SetAutoSort,
    vendor = Vendor,
    lock = function()
        SetLocked(true)
    end,
    unlock = function()
        SetLocked(false)
    end,
    sort = function(arg)
        ns.ManualSort(arg:lower())
    end,
    keep = function(arg)
        ns.MarkItem("keep", arg)
    end,
    sell = function(arg)
        ns.MarkItem("sell", arg)
    end,
    clear = function(arg)
        ns.MarkItem(nil, arg)
    end,
}

local function Dispatch(text)
    local command, arg = text:match("^%s*(%S+)%s*(.-)%s*$")
    local action = command and commands[command:lower()]
    if action then
        action(arg)
    else
        Help()
    end
end

function ns.RegisterCommands()
    SLASH_BACKPACKESSENTIALS1 = "/be"
    SLASH_BACKPACKESSENTIALS2 = "/backpackessentials"
    SlashCmdList.BACKPACKESSENTIALS = Dispatch
end

function BackpackEssentials_OpenCompartment()
    if ns.db then
        ns.OpenSettings()
    end
end
