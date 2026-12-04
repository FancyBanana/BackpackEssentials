local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local areas = {
    bags = { key = "sortBags", api = "SortBags", label = "backpack", delay = 0.2 },
    bank = { key = "sortBank", api = "SortBank", label = "bank", delay = 0.4 },
}

local function Report(state, message, manual, routine)
    state.status = message
    if manual then
        if routine then
            ns.SayAction(message)
        else
            ns.Say(message)
        end
    end
end

local function CheckBagLocks()
    local getSlots = ns.GetContainerFunction("GetContainerNumSlots")
    local getItem = ns.GetContainerFunction("GetContainerItemInfo")
    local bagIndex = Enum and Enum.BagIndex
    local first = bagIndex and bagIndex.Backpack
    local last = bagIndex and (bagIndex.ReagentBag or bagIndex.Bag_4)
    if not getSlots or not getItem or type(first) ~= "number" or type(last) ~= "number" then
        return "Sort skipped: bag lock status is unavailable."
    end

    for bag = first, last do
        local slots = getSlots(bag)
        if not ns.Readable(slots) or type(slots) ~= "number" then
            return "Sort skipped: bag lock status is unavailable."
        end
        for slot = 1, slots do
            local item = getItem(bag, slot)
            if not ns.Readable(item) then
                return "Sort skipped: bag lock status is unavailable."
            end
            if item then
                local locked = item.isLocked
                if not ns.Readable(locked) or type(locked) ~= "boolean" then
                    return "Sort skipped: bag lock status is unavailable."
                end
                if locked then
                    return "Sort skipped: a bag item is locked."
                end
            end
        end
    end
end

local function ActiveBankType()
    if BankFrame and BankFrame:IsVisible() and type(BankFrame.GetActiveBankType) == "function" then
        local bankType = BankFrame:GetActiveBankType()
        if ns.Readable(bankType) and type(bankType) == "number" then
            return bankType
        end
    end
end

local function CanSortBank(bankType)
    if not (C_Bank and type(C_Bank.FetchNumPurchasedBankTabs) == "function" and type(GetCVarBool) == "function") then
        return "Sort skipped: active bank capabilities are unavailable."
    end
    local tabs = C_Bank.FetchNumPurchasedBankTabs(bankType)
    if not ns.Readable(tabs) or type(tabs) ~= "number" or tabs <= 0 then
        return "Sort skipped: no usable tabs in the active bank."
    end
    if GetCVarBool("bankConfirmTabCleanUp") ~= false then
        return "Sort skipped: bank cleanup confirmation is enabled. Use Blizzard's bank sort button."
    end
end

local function Attempt(state, manual, queuedBankType)
    if not state.open or (not manual and not ns.db[state.key]) then
        return
    end
    if state == areas.bags and not ns.BackpackFrame() then
        return
    end

    local bankType
    if state == areas.bank then
        bankType = ActiveBankType()
        if not bankType or (queuedBankType ~= nil and queuedBankType ~= bankType) then
            Report(state, "Sort skipped: active bank changed or is unavailable.", manual)
            return
        end
    end

    if ns.InCombat() and (manual or not ns.db.sortCombat) then
        state.pending = true
        state.manual = state.manual or manual
        state.pendingBankType = bankType
        Report(state, "Sort queued until combat ends (window must stay open).", manual, true)
        return
    end
    state.pending, state.manual, state.pendingBankType = nil, nil, nil

    if not ns.HasIdleCursor() then
        Report(state, "Sort skipped: finish item targeting or clear the cursor first.", manual)
        return
    end

    local sort = ns.GetContainerFunction(state.api)
    if not sort then
        Report(state, state.api .. " is unavailable.", manual)
        return
    end

    local reason
    if state == areas.bags then
        reason = CheckBagLocks()
    else
        reason = CanSortBank(bankType)
    end
    if reason then
        Report(state, reason, manual)
        return
    end

    -- These APIs return no success flag. A non-throwing call does not prove a move.
    local ok
    if bankType then
        ok = pcall(sort, bankType)
    else
        ok = pcall(sort)
    end
    if ok then
        Report(state, state.api .. " requested; item movement not confirmed.", manual, true)
    else
        Report(state, state.api .. " raised a Lua error.", manual)
    end
end

local function SetOpen(state, isOpen)
    if state.open == isOpen then
        return
    end

    state.open = isOpen
    state.pending, state.manual, state.pendingBankType = nil, nil, nil
    state.generation = (state.generation or 0) + 1
    if not isOpen or not ns.db[state.key] then
        return
    end

    local generation = state.generation
    ns.After(state.delay, function()
        if state.generation == generation then
            Attempt(state, false)
        end
    end)
end

function ns.BackpackChanged(isOpen)
    SetOpen(areas.bags, isOpen)
end

function ns.BankChanged(isOpen)
    SetOpen(areas.bank, isOpen)
end

function ns.ResumeSorts()
    for _, state in pairs(areas) do
        if state.pending then
            local manual, bankType = state.manual, state.pendingBankType
            state.pending, state.manual, state.pendingBankType = nil, nil, nil
            Attempt(state, manual, bankType)
        end
    end
end

function ns.ManualSort(area)
    local state = areas[area]
    if not state then
        ns.Say("Use /be sort bags or /be sort bank.")
        return
    end
    if not state.open then
        ns.Say("Open your " .. state.label .. " first.")
        return
    end

    -- A manual request replaces any auto-sort timer for this opening.
    state.generation = (state.generation or 0) + 1
    Attempt(state, true)
end

function ns.SortStatus()
    return areas.bags.status or "No bag sort yet.", areas.bank.status or "No bank sort yet."
end
