local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local badges = setmetatable({}, { __mode = "k" })
local markAtlases = { keep = "AdventureMapIcon-Lock", sell = "coin-gold" }
local salePreview
local previewDuration = 15

local function VisitVisibleSlots(visit)
    for _, frame in ipairs(ns.BagFrames()) do
        if frame:IsShown() and type(frame.EnumerateValidItems) == "function" then
            for _, button in frame:EnumerateValidItems() do
                if button:IsVisible() and type(button.GetBagID) == "function" then
                    visit(button)
                end
            end
        end
    end
end

local function SlotCoordinates(button)
    local bag, slot = button:GetBagID(), button:GetID()
    if ns.Readable(bag) and ns.Readable(slot) and type(bag) == "number" and type(slot) == "number" then
        return bag, slot
    end
end

local function SlotItemID(button)
    local bag, slot = SlotCoordinates(button)
    local getItemID = ns.GetContainerFunction("GetContainerItemID")
    if not bag or not getItemID then
        return
    end

    local id = getItemID(bag, slot)
    if ns.Readable(id) and type(id) == "number" then
        return id
    end
end

local function Paint(button)
    local mark = ns.db.marks[SlotItemID(button)]
    ns.SetSafeSlotGuard(button, mark == "keep")
    local badge = badges[button]
    if not mark then
        if badge then
            badge:Hide()
        end
        return
    end

    if not badge then
        badge = button:CreateTexture(nil, "OVERLAY", nil, 5)
        badge:SetSize(14, 14)
        badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
        badges[button] = badge
    end
    badge:SetAtlas(markAtlases[mark])
    badge:Show()
end

local function RefreshMarks()
    local visible = {}
    VisitVisibleSlots(function(button)
        visible[button] = true
        Paint(button)
    end)

    for button, badge in pairs(badges) do
        if not visible[button] then
            ns.SetSafeSlotGuard(button, false)
            badge:Hide()
        end
    end
end

function ns.RefreshMarks()
    ns.OutOfCombat("marks", RefreshMarks)
end

function ns.ScheduleMarks()
    if MerchantFrame and MerchantFrame:IsVisible() then
        -- Pooled native slots may now refer to different items. Refresh guards
        -- before returning to the input loop, not on the next timer tick.
        ns.RefreshMarks()
    else
        ns.RunSoon("marks", ns.RefreshMarks)
    end
end

local function HoveredButton()
    if type(GetMouseFoci) ~= "function" then
        return
    end

    local foci = GetMouseFoci()
    if not ns.Readable(foci) or type(foci) ~= "table" then
        return
    end

    -- Native buttons are pooled; resolve against current slots, not the last paint.
    local visible = {}
    VisitVisibleSlots(function(button)
        visible[button] = true
    end)
    for _, focus in ipairs(foci) do
        if ns.Readable(focus) then
            local button = ns.GetGuardedSlot(focus) or focus
            if visible[button] then
                return button
            end
        end
    end
end

function ns.CancelSale()
    salePreview = nil
end

function ns.MarkItem(mark, arg)
    local id
    if arg == "" then
        local button = HoveredButton()
        if button then
            id = SlotItemID(button)
        end
    else
        id = tonumber(arg:match("^%d+$") or arg:match("|Hitem:(%d+)"))
    end

    if not id or id < 1 or id >= math.huge then
        ns.Say("Hover a bag item, or supply an item ID or link.")
        return
    end

    if ns.db.marks[id] == mark then
        mark = nil
    end
    ns.db.marks[id] = mark
    ns.CancelSale()
    ns.RecheckBulkSale()
    ns.ScheduleMarks()
    ns.RefreshJunkButton()
    ns.SayAction("Item " .. id .. ": " .. (mark or "unmarked") .. ".")
end

local function MerchantReady()
    if ns.InCombat() then
        return false, "Leave combat before selling."
    end
    local tab = MerchantFrame and MerchantFrame.selectedTab
    if not (MerchantFrame and MerchantFrame:IsVisible() and ns.Readable(tab) and tab == 1) then
        return false, "Open the vendor's Merchant tab, not Buyback."
    end
    if not ns.HasIdleCursor() then
        return false, "Clear the cursor or cancel item targeting before selling."
    end
    if type(InRepairMode) ~= "function" then
        return false, "Cannot verify repair mode on this client."
    end
    local repairing = InRepairMode()
    if not ns.Readable(repairing) or repairing then
        return false, "Exit repair mode before selling."
    end
    return true
end

local function EquippedBagLimit()
    local limit = Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots
    if type(limit) ~= "number" then
        return
    end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    return reagent == limit + 1 and reagent or limit
end

local function HasRefund(getPurchase, bag, slot)
    local purchase = getPurchase(bag, slot, false)
    if not ns.Readable(purchase) then
        return true
    end
    if purchase == nil then
        return false
    end

    -- Match Blizzard's extended-price check: a purchase record alone is not a refund.
    local seconds, items, money, currencies = purchase.refundSeconds, purchase.itemCount, purchase.money, purchase.currencyCount
    if not (ns.Readable(seconds) and ns.Readable(items) and ns.Readable(money) and ns.Readable(currencies)) then
        return true
    end
    return seconds ~= nil and not (items == 0 and money == 0 and currencies == 0)
end

local function ReadSaleItem(bag, slot)
    local getInfo = ns.GetContainerFunction("GetContainerItemInfo")
    local getQuest = ns.GetContainerFunction("GetContainerItemQuestInfo")
    local getPurchase = ns.GetContainerFunction("GetContainerItemPurchaseInfo")
    if not (getInfo and getQuest and getPurchase) then
        return nil, "Missing item eligibility APIs."
    end
    local limit = EquippedBagLimit()
    if not limit or bag < 0 or bag > limit then
        return nil, "Move the stack to an equipped bag."
    end

    local info = getInfo(bag, slot)
    if not ns.Readable(info) or not info then
        return nil, "Slot information is unavailable."
    end

    local id, count, link = info.itemID, info.stackCount, info.hyperlink
    if not (ns.Readable(id) and ns.Readable(count) and ns.Readable(link) and ns.Readable(info.isLocked)
        and ns.Readable(info.hasNoValue)) then
        return nil, "Item details are unreadable."
    end
    if type(id) ~= "number" or ns.db.marks[id] ~= "sell" then
        return nil, "That item is not Trash-marked."
    end
    if type(count) ~= "number" or count < 1 or type(link) ~= "string" then
        return nil, "Stack details are unavailable."
    end
    if info.isLocked ~= false or info.hasNoValue ~= false then
        return nil, "The item is locked or has no vendor value."
    end

    local quest = getQuest(bag, slot)
    if not ns.Readable(quest) or not quest or not ns.Readable(quest.isQuestItem)
        or not ns.Readable(quest.questID) or quest.isQuestItem or quest.questID then
        return nil, "The item is quest-related or its quest status is unreadable."
    end
    if HasRefund(getPurchase, bag, slot) then
        return nil, "The item may have a vendor refund."
    end

    return count, link
end

local function SnapshotSale(bag, slot)
    if not (C_Item and type(C_Item.GetItemGUID) == "function" and ItemLocation
        and type(ItemLocation.CreateFromBagAndSlot) == "function") then
        return nil, "Missing item identity APIs."
    end

    local count, link = ReadSaleItem(bag, slot)
    if not count then
        return nil, link
    end

    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    local guid = C_Item.GetItemGUID(location)
    if not ns.Readable(guid) or type(guid) ~= "string" or guid == "" then
        return nil, "The stack's identity is unavailable."
    end
    return { bag = bag, slot = slot, guid = guid, count = count, link = link }
end

local function SnapshotButton(button)
    local bag, slot = SlotCoordinates(button)
    if bag then
        return SnapshotSale(bag, slot)
    end
end

function ns.PreviewSale()
    ns.CancelSale()
    local ready, reason = MerchantReady()
    if not ready then
        ns.Say(reason)
        return
    end
    if not ns.GetContainerFunction("UseContainerItem") or type(GetTime) ~= "function" then
        ns.Say("Vendor preview unavailable on this client.")
        return
    end

    local button = HoveredButton()
    local blockedReason
    if button and ns.db.marks[SlotItemID(button)] == "sell" then
        salePreview, blockedReason = SnapshotButton(button)
    else
        VisitVisibleSlots(function(candidate)
            if not salePreview and ns.db.marks[SlotItemID(candidate)] == "sell" then
                local snapshot, why = SnapshotButton(candidate)
                salePreview = snapshot
                blockedReason = blockedReason or why
            end
        end)
    end

    if not salePreview then
        ns.Say(blockedReason or "No Trash-marked stack found. Open your bags and mark an item first.")
        return
    end

    salePreview.expires = GetTime() + previewDuration
    ns.Say(("Sell %d x %s? Type /be vendor confirm within %d seconds."):format(
        salePreview.count, salePreview.link, previewDuration))
end

-- Only explicit, single-stack sales. Never invoke this from a timer or event.
function ns.ConfirmSale()
    local preview = salePreview
    ns.CancelSale()
    if not preview or GetTime() > preview.expires then
        ns.Say("No active preview. Use /be vendor first.")
        return
    end

    local ready, reason = MerchantReady()
    if not ready then
        ns.Say("Sale canceled: " .. reason)
        return
    end
    local useItem = ns.GetContainerFunction("UseContainerItem")
    if not useItem then
        ns.Say("Sale canceled: item sale API unavailable.")
        return
    end
    local current, blockedReason = SnapshotSale(preview.bag, preview.slot)
    if not current then
        ns.Say("Sale canceled: " .. (blockedReason or "stack unavailable."))
        return
    end
    if current.guid ~= preview.guid or current.count ~= preview.count or current.link ~= preview.link then
        ns.Say("Sale canceled: stack changed.")
        return
    end

    if pcall(useItem, current.bag, current.slot) then
        ns.SayAction("Vendor sale requested. Check that the stack left your bags or appeared in Buyback.")
    else
        ns.Say("Vendor sale raised a Lua error. Use Blizzard's merchant controls.")
    end
end

local junkIntegration, extendedButton
local junkUnavailable = "Native confirmation hook unavailable."
local requestedQuality = {}

local function BetterBackpackLoaded()
    return C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" and C_AddOns.IsAddOnLoaded("BetterBackpack")
end

local function AllowsBulkSale(bag)
    if bag == 0 then
        local disabled = ns.GetContainerFunction("GetBackpackSellJunkDisabled")
        local value = disabled and disabled()
        return ns.Readable(value) and value == false
    end
    local getFlag = ns.GetContainerFunction("GetBagSlotFlag")
    local flag = Enum and Enum.BagSlotFlags and Enum.BagSlotFlags.ExcludeJunkSell
    local value = getFlag and flag and getFlag(bag, flag)
    return ns.Readable(value) and value == false
end

local function SnapshotExtraJunk(bag, slot, getInfo)
    local info = getInfo(bag, slot)
    if not (ns.Readable(info) and info) then
        return
    end
    local id = info.itemID
    if not (ns.Readable(id) and type(id) == "number" and ns.db.marks[id] == "sell") then
        return
    end
    if not AllowsBulkSale(bag) then
        return nil, "An equipped bag is excluded from junk sales or its flag is unavailable."
    end
    local poor = Enum and Enum.ItemQuality and Enum.ItemQuality.Poor
    if poor == nil then
        return nil, "Item-quality constants unavailable."
    end
    local quality = info.quality
    if ns.Readable(quality) and quality == nil and C_Item and type(C_Item.GetItemQualityByID) == "function" then
        quality = C_Item.GetItemQualityByID(id)
    end
    if not (ns.Readable(quality) and type(quality) == "number") then
        if not requestedQuality[id] and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
            requestedQuality[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil, "A Trash stack's quality is unavailable."
    end
    if quality <= poor then
        return nil, "Gray Trash is handled by Blizzard, not the addon."
    end
    return SnapshotSale(bag, slot)
end

function ns.CollectExtraJunk(firstOnly)
    local items = {}
    if BetterBackpackLoaded() then
        return items, "BetterBackpack is loaded; disable it, then reload to use this integration."
    end
    if not junkIntegration then
        return items, junkUnavailable
    end
    local ready, reason = MerchantReady()
    if not ready then
        return items, reason
    end
    local blockedReason
    local limit = EquippedBagLimit()
    local getSlots = ns.GetContainerFunction("GetContainerNumSlots")
    local getInfo = ns.GetContainerFunction("GetContainerItemInfo")
    if not (type(limit) == "number" and getSlots and getInfo and ns.GetContainerFunction("UseContainerItem")) then
        return items, "Bag or item-sale API unavailable."
    end
    for bag = 0, limit do
        local slots = getSlots(bag)
        if ns.Readable(slots) and type(slots) == "number" then
            for slot = 1, slots do
                local item, why = SnapshotExtraJunk(bag, slot, getInfo)
                blockedReason = blockedReason or why
                if item then
                    items[#items + 1] = item
                    if firstOnly then
                        return items
                    end
                end
            end
        end
    end
    return items, blockedReason or "No Trash-marked stacks found in equipped bags."
end

function ns.JunkStatus()
    local items, reason = ns.CollectExtraJunk()
    local button = MerchantSellAllJunkButton
    local count = C_MerchantFrame and type(C_MerchantFrame.GetNumJunkItems) == "function"
        and C_MerchantFrame.GetNumJunkItems()
    local enabled = button and type(button.IsEnabled) == "function" and button:IsEnabled()
    local native = ns.Readable(count) and type(count) == "number" and tostring(count) or "unknown"
    local state = ns.Readable(enabled) and type(enabled) == "boolean" and (enabled and "enabled" or "disabled") or "unknown"
    local detail = #items == 0 and (" " .. reason) or ""
    return ("Sell All Junk: %s; %s native junk, %d extra eligible stacks.%s"):format(state, native, #items, detail)
end

function ns.SellConfirmedExtraJunk(items)
    local useItem = ns.GetContainerFunction("UseContainerItem")
    local getInfo = ns.GetContainerFunction("GetContainerItemInfo")
    if not (items and #items > 0 and useItem and getInfo) or BetterBackpackLoaded() then
        return
    end
    local requested = 0
    for _, item in ipairs(items) do
        if not MerchantReady() or StaticPopup_FindVisible("CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL") then
            break
        end
        local current = SnapshotExtraJunk(item.bag, item.slot, getInfo)
        if current and current.guid == item.guid and current.count == item.count and current.link == item.link then
            local ok = pcall(useItem, current.bag, current.slot)
            if not ok then
                ns.Say("Trash sale stopped: vendor action raised a Lua error.")
                return
            end
            requested = requested + 1
        end
    end
    if requested < #items then
        ns.Say(("Trash sale requested for %d of %d stacks. Changed or ineligible stacks were skipped."):format(requested, #items))
    else
        ns.SayAction(("Vendor sale requested for %d Trash-marked stacks."):format(requested))
    end
end

function ns.RefreshJunkButton()
    if not junkIntegration or ns.InCombat() or BetterBackpackLoaded() then
        return
    end
    local tab = MerchantFrame and MerchantFrame.selectedTab
    local button = MerchantSellAllJunkButton
    if not (button and MerchantFrame and MerchantFrame:IsVisible() and ns.Readable(tab) and tab == 1) then
        extendedButton = nil
        return
    end

    local hasExtra = #ns.CollectExtraJunk(true) > 0
    if not hasExtra and not extendedButton then
        return
    end
    local shown, enabled = true, true
    if not hasExtra then
        local nativeShown = C_MerchantFrame.IsSellAllJunkEnabled()
        local count = C_MerchantFrame.GetNumJunkItems()
        if not (ns.Readable(nativeShown) and type(nativeShown) == "boolean" and ns.Readable(count) and type(count) == "number") then
            return
        end
        shown, enabled = nativeShown, count > 0
    end
    button:SetShown(shown)
    button:SetEnabled(enabled)
    button.Icon:SetDesaturated(not enabled)
    extendedButton = hasExtra
end

function ns.InstallJunkIntegration(onConfirmed)
    if junkIntegration then
        return
    end
    local button = MerchantSellAllJunkButton
    junkUnavailable = "Native merchant button or confirmation API unavailable."
    if not (type(MerchantFrame_OnSellAllJunkButtonConfirmed) == "function"
        and EventRegistry and type(EventRegistry.RegisterCallback) == "function"
        and C_MerchantFrame and type(C_MerchantFrame.GetNumJunkItems) == "function"
        and type(C_MerchantFrame.IsSellAllJunkEnabled) == "function"
        and button and type(button.SetShown) == "function" and type(button.SetEnabled) == "function"
        and button.Icon and type(button.Icon.SetDesaturated) == "function") then
        return
    end
    EventRegistry:RegisterCallback("MerchantFrame.SellAllJunkButtonConfirmed", onConfirmed, ns)
    junkIntegration = true
end
