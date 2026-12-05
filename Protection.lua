local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local deletePopups = {
    DELETE_ITEM = true,
    DELETE_QUEST_ITEM = true,
    DELETE_GOOD_ITEM = true,
    DELETE_GOOD_ITEM_GAMEPAD = true,
    DELETE_GOOD_QUEST_ITEM = true,
    DELETE_GOOD_QUEST_ITEM_GAMEPAD = true,
}
local slotGuards = setmetatable({}, { __mode = "k" })
local guardedSlots = setmetatable({}, { __mode = "kv" })
local bulkPrompt, extraJunk, returningCursor, popupHookInstalled, merchantHookInstalled

local function IsSafe(id)
    return ns.Readable(id) and type(id) == "number" and ns.db.marks[id] == "keep"
end

local function CursorItemID()
    if type(GetCursorInfo) == "function" then
        local kind, id = GetCursorInfo()
        if ns.Readable(kind) and kind == "item" then
            return id
        end
    end
end

local function MerchantSellTab()
    local tab = MerchantFrame and MerchantFrame.selectedTab
    return MerchantFrame and MerchantFrame:IsVisible() and ns.Readable(tab) and tab == 1
end

function ns.ReturnSafeCursorAtVendor()
    if returningCursor or ns.InCombat() or not MerchantSellTab() or type(ClearCursor) ~= "function" then
        return
    end
    local id = CursorItemID()
    if IsSafe(id) then
        returningCursor = true
        ClearCursor()
        returningCursor = nil
        local current = CursorItemID()
        if ns.Readable(current) and current ~= id then
            ns.Say("Safe item returned from the cursor. Toggle Safe off to sell it.")
        else
            ns.Say("Safe item may still be on the cursor. Do not drop it on the vendor.")
        end
    end
end

local function HasPotentialSafeJunk()
    local hasSafe = false
    for _, mark in pairs(ns.db.marks) do
        if mark == "keep" then
            hasSafe = true
            break
        end
    end
    if not hasSafe then
        return false
    end

    local getSlots = ns.GetContainerFunction("GetContainerNumSlots")
    local getInfo = ns.GetContainerFunction("GetContainerItemInfo")
    local bags = Enum and Enum.BagIndex
    local poor = Enum and Enum.ItemQuality and Enum.ItemQuality.Poor
    if not (getSlots and getInfo and bags and bags.Backpack and (bags.ReagentBag or bags.Bag_4)) then
        return true
    end

    for bag = bags.Backpack, bags.ReagentBag or bags.Bag_4 do
        local slots = getSlots(bag)
        if not ns.Readable(slots) or type(slots) ~= "number" then
            return true
        end
        for slot = 1, slots do
            local info = getInfo(bag, slot)
            if not ns.Readable(info) then
                return true
            end
            if info then
                local id, quality = info.itemID, info.quality
                if not ns.Readable(id) or (IsSafe(id)
                    and (not ns.Readable(quality) or quality == nil or poor == nil or quality == poor)) then
                    return true
                end
            end
        end
    end
    return false
end

local function MatchingPopup(which, data)
    local dialog = StaticPopup_FindVisible(which, data)
    if dialog and ns.Readable(dialog.data) and dialog.data == data then
        return dialog
    end
end

function ns.CancelBulkSale()
    bulkPrompt, extraJunk = nil, nil
end

function ns.CancelExtraJunk()
    extraJunk = nil
end

function ns.RecheckBulkSale()
    local data = bulkPrompt
    if not data then
        return
    end
    local which = "GENERIC_CONFIRMATION"
    if not MatchingPopup(which, data) then
        ns.CancelBulkSale()
    elseif HasPotentialSafeJunk() then
        ns.CancelExtraJunk()
        if not ns.InCombat() then
            StaticPopup_Hide(which, data)
            if not MatchingPopup(which, data) then
                ns.CancelBulkSale()
                ns.Say("Sell All Junk canceled: a Safe item may be included.")
                return
            end
        end
        ns.Say("Sell All Junk may sell a Safe item. Cancel the sale.")
    else
        return true
    end
end

local function CheckPopup(which, _, _, data)
    if not (ns.db and ns.Readable(which) and ns.Readable(data))
        or (not deletePopups[which] and which ~= "GENERIC_CONFIRMATION")
        or not MatchingPopup(which, data) then
        return
    end

    if which == "GENERIC_CONFIRMATION" and type(data) == "table" then
        local callback = data.callback
        if MerchantFrame_OnSellAllJunkButtonConfirmed and ns.Readable(callback)
            and callback == MerchantFrame_OnSellAllJunkButtonConfirmed then
            bulkPrompt, extraJunk = data, nil
            if ns.RecheckBulkSale() then
                local items = ns.CollectExtraJunk()
                if #items > 0 then
                    local message = ("Backpack Essentials: additional Trash-marked stacks to sell: %d."):format(#items)
                    local dialog = MatchingPopup(which, data)
                    if dialog and type(dialog.SetFormattedText) == "function" and ns.Readable(data.text)
                        and type(data.text) == "string" and ns.Readable(data.text_arg1) and ns.Readable(data.text_arg2)
                        and data.text_arg1 == nil and data.text_arg2 == nil then
                        dialog:SetFormattedText("%s\n\n%s", data.text, message)
                        extraJunk = items
                    elseif ns.db.actionMessages then
                        ns.Say(message)
                        extraJunk = items
                    end
                end
            end
        end
        return
    end
    if not deletePopups[which] then
        return
    end

    local guid
    if type(data) == "table" then
        guid = data.itemGUID
    end
    if not ns.Readable(guid) then
        return
    end

    local id
    if guid ~= nil then
        if type(guid) == "string" and C_Item and type(C_Item.GetItemIDByGUID) == "function" then
            id = C_Item.GetItemIDByGUID(guid)
        end
    else
        id = CursorItemID()
    end
    if not IsSafe(id) then
        return
    end
    if ns.InCombat() then
        ns.Say("This item is marked Safe. Cancel the deletion prompt.")
        return
    end

    StaticPopup_Hide(which, data)
    if MatchingPopup(which, data) then
        ns.Say("This item is marked Safe. Cancel the deletion prompt.")
        return
    end
    if guid == nil and type(ClearCursor) == "function" then
        local cursorID = CursorItemID()
        if ns.Readable(cursorID) and cursorID == id then
            ClearCursor()
        end
    end
    ns.Say("Deletion canceled: item is marked Safe.")
end

local function OnNativeJunkConfirmed()
    local items = bulkPrompt and MatchingPopup("GENERIC_CONFIRMATION", bulkPrompt) and extraJunk
    ns.CancelBulkSale()
    ns.SellConfirmedExtraJunk(items)
end

function ns.InstallProtection()
    if type(hooksecurefunc) ~= "function" then
        return
    end
    if not popupHookInstalled and type(StaticPopup_Show) == "function" and type(StaticPopup_Hide) == "function"
        and type(StaticPopup_FindVisible) == "function" then
        hooksecurefunc("StaticPopup_Show", CheckPopup)
        popupHookInstalled = true
    end
    if not merchantHookInstalled and type(MerchantFrame_Update) == "function" then
        hooksecurefunc("MerchantFrame_Update", function()
            ns.InstallProtection()
            ns.RefreshMarks()
            ns.ReturnSafeCursorAtVendor()
            ns.RefreshJunkButton()
        end)
        merchantHookInstalled = true
    end
    if popupHookInstalled then
        ns.InstallJunkIntegration(OnNativeJunkConfirmed)
    end
end

function ns.GetGuardedSlot(frame)
    return guardedSlots[frame]
end

-- At the vendor, consume pickup and sale clicks on Safe slots using our own
-- button. Don't replace Blizzard scripts or redirect clicks into item APIs.
function ns.SetSafeSlotGuard(slot, safe)
    local guard = slotGuards[slot]
    if not (safe and MerchantSellTab()) then
        if guard then
            guard:Hide()
        end
        return
    end

    if not guard then
        guard = CreateFrame("Button", nil, slot)
        guard:SetAllPoints(slot)
        guard:EnableMouse(true)
        if type(guard.SetMouseMotionEnabled) == "function" then
            guard:SetMouseMotionEnabled(false)
        end
        guard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        guard:SetScript("OnClick", function()
            ns.Say("Vendor click blocked: item is marked Safe. Toggle Safe off to sell it.")
        end)
        slotGuards[slot] = guard
        guardedSlots[guard] = slot
    end
    guard:SetFrameLevel(slot:GetFrameLevel() + 1)
    guard:Show()
end
