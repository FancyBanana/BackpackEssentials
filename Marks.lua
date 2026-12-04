local addonName, ns = ...

local badges = setmetatable({}, { __mode = "k" })
local eligible = setmetatable({}, { __mode = "k" })
local marksQueued, sale

local function NativeSlots(visit)
    for _, frame in ipairs(ns.BagFrames()) do
        if frame:IsShown() and frame.EnumerateValidItems then
            for _, button in frame:EnumerateValidItems() do
                if button:IsVisible() and button.GetBagID then visit(button) end
            end
        end
    end
end

local function Coordinates(button)
    local bag, slot = button:GetBagID(), button:GetID()
    if ns.Readable(bag) and ns.Readable(slot) and type(bag) == "number" and type(slot) == "number" then
        return bag, slot
    end
end

local function ItemID(button)
    local bag, slot = Coordinates(button)
    if not bag or not (C_Container and C_Container.GetContainerItemID) then return end
    local id = C_Container.GetContainerItemID(bag, slot)
    if ns.Readable(id) and type(id) == "number" then return id end
end

local function Paint(button)
    eligible[button] = true
    local mark = ns.db.marks[ItemID(button)]
    local badge = badges[button]
    if not mark then
        if badge then badge:Hide() end
        return
    end
    if not badge then
        badge = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
        badge:SetShadowOffset(1, -1)
        badges[button] = badge
    end
    badge:SetText(mark == "keep" and "|cff79ff96K|r" or "|ffffb85aS|r")
    badge:Show()
end

local function RefreshMarks()
    eligible = setmetatable({}, { __mode = "k" })
    NativeSlots(Paint)
    for button, badge in pairs(badges) do
        if not eligible[button] then badge:Hide() end
    end
end

function ns.ScheduleMarks()
    if marksQueued then return end
    local function Refresh()
        marksQueued = false
        ns.OutOfCombat("marks", RefreshMarks)
    end
    if C_Timer and C_Timer.After then
        marksQueued = true
        C_Timer.After(0, Refresh)
    else
        Refresh()
    end
end

local function HoveredButton()
    if not GetMouseFoci then return end
    local foci = GetMouseFoci()
    if type(foci) ~= "table" then return end
    for _, focus in ipairs(foci) do
        if eligible[focus] and focus:IsVisible() then return focus end
    end
end

function ns.MarkItem(mark, arg)
    local id
    if arg == "" then
        local button = HoveredButton()
        if button then id = ItemID(button) end
    else
        id = tonumber(arg:match("^%d+$") or arg:match("|Hitem:(%d+)"))
    end
    if not id or id < 1 or id >= math.huge then
        ns.Say("Hover a bag item, or supply an item ID or link.")
        return
    end
    ns.db.marks[id] = mark
    ns.CancelSale()
    ns.ScheduleMarks()
    ns.Say("Item " .. id .. ": " .. (mark or "unmarked") .. ".")
end

function ns.CancelSale() sale = nil end

local function MerchantReady()
    if ns.InCombat() or not (MerchantFrame and MerchantFrame:IsVisible() and GetCursorInfo) then return false end
    local tab, cursor = MerchantFrame.selectedTab, GetCursorInfo()
    return ns.Readable(tab) and ns.Readable(cursor) and tab == 1 and cursor == nil
        and not (SpellIsTargeting and SpellIsTargeting())
end

local function BagAllowsSale(bag, container)
    if bag == 0 then
        return container.GetBackpackSellJunkDisabled and container.GetBackpackSellJunkDisabled() == false
    end
    local limit = Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots
    if not limit or bag < 1 or bag > limit then return false end
    local flag = Enum and Enum.BagSlotFlags and Enum.BagSlotFlags.ExcludeJunkSell
    return flag and container.GetBagSlotFlag and container.GetBagSlotFlag(bag, flag) == false
end

-- Only explicit, single-stack sales. Revalidate exact item, stack, merchant and
-- exclusions at confirmation; never invoke this from a timer or event.
local function SaleCandidate(bag, slot)
    local c = C_Container
    if not MerchantReady() or not (c and c.GetContainerItemInfo and c.GetContainerItemQuestInfo
        and c.GetContainerItemPurchaseInfo and c.UseContainerItem and C_Item and C_Item.GetItemGUID
        and ItemLocation and ItemLocation.CreateFromBagAndSlot and GetTime) then return end
    if not BagAllowsSale(bag, c) then return end
    local info = c.GetContainerItemInfo(bag, slot)
    if not ns.Readable(info) or not info then return end
    local id, count, link = info.itemID, info.stackCount, info.hyperlink
    if not (ns.Readable(id) and ns.Readable(count) and ns.Readable(link) and ns.Readable(info.isLocked)
        and ns.Readable(info.hasNoValue)) then return end
    if type(id) ~= "number" or ns.db.marks[id] ~= "sell" or type(count) ~= "number"
        or count < 1 or type(link) ~= "string" or info.isLocked ~= false or info.hasNoValue ~= false then return end
    local quest = c.GetContainerItemQuestInfo(bag, slot)
    if not ns.Readable(quest) or not quest or not ns.Readable(quest.isQuestItem)
        or not ns.Readable(quest.questID) or quest.isQuestItem or quest.questID then return end
    local purchase = c.GetContainerItemPurchaseInfo(bag, slot, false)
    if not ns.Readable(purchase) or purchase then return end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    local guid = C_Item.GetItemGUID(location)
    if not ns.Readable(guid) or type(guid) ~= "string" or guid == "" then return end
    return { bag = bag, slot = slot, guid = guid, count = count, link = link }
end

function ns.PreviewSale()
    ns.CancelSale()
    if not MerchantReady() then
        ns.Say("Open a vendor's sell tab out of combat with an empty cursor.")
        return
    end
    local button = HoveredButton()
    if button then
        local bag, slot = Coordinates(button)
        if bag then sale = SaleCandidate(bag, slot) end
    else
        -- Keyboard users can preview the first eligible visible marked stack.
        NativeSlots(function(candidate)
            if sale then return end
            local bag, slot = Coordinates(candidate)
            if bag then sale = SaleCandidate(bag, slot) end
        end)
    end
    if not sale then ns.Say("No eligible Sell-marked stack selected in your regular bags."); return end
    sale.expires = GetTime() + 15
    ns.Say("Sell " .. sale.count .. " x " .. sale.link .. "? Type /be vendor confirm within 15 seconds.")
end

function ns.ConfirmSale()
    local preview = sale
    ns.CancelSale()
    if not preview or GetTime() > preview.expires then
        ns.Say("No active preview. Use /be vendor first.")
        return
    end
    local now = SaleCandidate(preview.bag, preview.slot)
    if not now or now.guid ~= preview.guid or now.count ~= preview.count or now.link ~= preview.link then
        ns.Say("Sale canceled: stack or merchant state changed.")
        return
    end
    if pcall(C_Container.UseContainerItem, now.bag, now.slot) then
        ns.Say("Vendor sale requested; check the merchant or buyback tab.")
    else
        ns.Say("Vendor sale raised a Lua error. Use Blizzard's merchant controls.")
    end
end
