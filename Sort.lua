local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local areas = {
    bags = { key = "sortBags", api = "SortBags", delay = 0.2 },
    bank = { key = "sortBank", api = "SortBankBags", delay = 0.4 },
}

local function Report(state, message, manual)
    state.status = message
    if manual then ns.Say(message) end
end

local function Attempt(state, manual)
    if not state.open or (not manual and not ns.db[state.key]) then return end
    if state.key == "sortBags" and not ns.BackpackFrame() then return end
    if ns.InCombat() and (manual or not ns.db.sortCombat) then
        state.pending = true
        state.manual = state.manual or manual
        Report(state, "Sort queued until combat ends (window must stay open).", manual)
        return
    end
    state.pending, state.manual = nil, nil
    local cursorType = GetCursorInfo and GetCursorInfo()
    if not ns.Readable(cursorType) or cursorType ~= nil or (SpellIsTargeting and SpellIsTargeting()) then
        Report(state, "Sort skipped: finish item targeting or clear the cursor first.", manual)
        return
    end
    local fn = C_Container and C_Container[state.api]
    if type(fn) ~= "function" then
        Report(state, state.api .. " is unavailable.", manual)
        return
    end
    -- These APIs return no success flag. A non-throwing call does not prove a move.
    if pcall(fn) then
        Report(state, state.api .. " requested; item movement not confirmed.", manual)
    else
        Report(state, state.api .. " raised a Lua error.", manual)
    end
end

local function Changed(state, shown)
    if state.open == shown then return end
    state.open = shown
    state.pending, state.manual = nil, nil
    state.generation = (state.generation or 0) + 1
    if not shown or not ns.db[state.key] then return end
    local generation = state.generation
    local function Try()
        if state.generation == generation then Attempt(state, false) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(state.delay, Try) else Try() end
end

function ns.BackpackChanged(shown) Changed(areas.bags, shown) end
function ns.BankChanged(shown) Changed(areas.bank, shown) end

function ns.ResumeSorts()
    for _, state in pairs(areas) do
        if state.pending then
            local manual = state.manual
            state.pending, state.manual = nil, nil
            Attempt(state, manual)
        end
    end
end

function ns.ManualSort(area)
    local state = areas[area]
    if not state then ns.Say("Use /be sort bags or /be sort bank."); return end
    if not state.open then ns.Say("Open your " .. (area == "bags" and "backpack" or "bank") .. " first."); return end
    Attempt(state, true)
end

function ns.SortStatus()
    return areas.bags.status or "No bag sort yet.", areas.bank.status or "No bank sort yet."
end
