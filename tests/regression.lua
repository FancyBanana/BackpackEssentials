local addonName, ns = ...
-- Run with Lua 5.1 from the BackpackEssentials directory. Not loaded by WoW.
local saved, output = {}, {}
addonName, ns = "BackpackEssentials", {}
local registered, hooks, options, bindingRows = {}, {}, {}, {}
local timers, now = {}, 0
local frames, slotItems = {}, {}
local combat, merchant, banker, confirmBank, repairing, targeting = false, false, false, false, false, false
local bankType, bankTabs, bagSorts, bankSorts, uses = 2, 1, 0, {}, {}
local mouse, cursor, popup, eventFrame, purchase
local bindingOrder = { "BACKPACKESSENTIALS_MARK_SAFE", "BACKPACKESSENTIALS_MARK_TRASH" }

local function unneeded() end
local function log(message) output[#output + 1] = message end
local function emit(event, ...)
    assert(registered[event], event)
    eventFrame.OnEvent(eventFrame, event, ...)
end
local function advance(seconds)
    local ending = now + seconds
    while true do
        table.sort(timers, function(a, b) return a.at < b.at end)
        if not timers[1] or timers[1].at > ending then break end
        local timer = table.remove(timers, 1)
        now = timer.at
        timer.callback()
    end
    now = ending
end

local function frame(parent)
    local f = { shown = true, parent = parent, x = 0, y = 0 }
    function f:IsShown() return self.shown end
    function f:IsVisible() return self:IsShown() and (not self.parent or self.parent:IsVisible()) end
    function f:Show()
        if not self.shown then
            self.shown = true
            if self.OnShow then self:OnShow() end
        end
    end
    function f:Hide()
        if self.shown then
            self.shown = false
            if self.OnHide then self:OnHide() end
        end
    end
    function f:SetScript(name, callback) self[name] = callback end
    function f:HookScript(name, callback) self[name] = function() callback(self) end end
    function f:GetNumPoints() return 1 end
    function f:GetPoint() return "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", self.x, self.y end
    function f:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
    function f:GetEffectiveScale() return 1 end
    function f:GetFrameLevel() return 3 end
    function f:CreateTexture()
        local texture = frame(self)
        function texture:SetAtlas(atlas) self.atlas = atlas end
        self.badge = texture
        return texture
    end
    for _, name in ipairs({ "SetSize", "SetText", "SetFrameStrata", "RegisterForDrag", "ClearAllPoints",
        "SetAllPoints", "EnableMouse", "SetMouseMotionEnabled", "RegisterForClicks", "SetFrameLevel" }) do
        f[name] = unneeded
    end
    return f
end

local function container(bag)
    local f = frame(UIParent)
    f:Hide()
    f.slot = frame(f)
    function f:GetBagID() return bag end
    function f.slot:GetBagID() return bag end
    function f.slot:GetID() return 1 end
    function f:EnumerateValidItems() return ipairs({ self.slot }) end
    function f:UpdateItems() end
    return f
end

UIParent = frame()
ContainerFrameCombinedBags, ContainerFrame1 = container(0), container(5)
function CreateFrame(kind, name, parent)
    local f = frame(parent)
    frames[#frames + 1] = f
    if kind == "Frame" then
        function f:RegisterEvent(event) registered[event] = true end
        eventFrame = f
    elseif name then
        _G[name] = f
    elseif parent then
        parent.guard = f
    end
    return f
end
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then
        hooks[target] = method
    else
        local original = target[method]
        target[method] = function(...) original(...); callback(...) end
    end
end
function UpdateContainerFrameAnchors() end
function MerchantFrame_Update() end
local onJunkConfirmed, excluded, nativeJunk, nativeRequests, betterBackpack = nil, false, 0, 0, false
local reagentExcluded, cachedQuality = false, nil
EventRegistry = { RegisterCallback = function(_, event, callback, owner)
    assert(event == "MerchantFrame.SellAllJunkButtonConfirmed" and not onJunkConfirmed and owner == ns)
    onJunkConfirmed = callback
end }
local function fireJunkConfirmed()
    assert(onJunkConfirmed)()
end
function MerchantFrame_OnSellAllJunkButtonConfirmed()
    nativeRequests = nativeRequests + 1
    fireJunkConfirmed()
end
function StaticPopup_Show() end
function StaticPopup_FindVisible(which) return popup and popup.which == which and popup or nil end
function StaticPopup_Hide(which, data)
    if popup and popup.which == which and popup.data == data then popup = nil end
end
local function showPopup(which, data)
    popup = { which = which, data = data }
    hooks.StaticPopup_Show(which, nil, nil, data)
end
function GetCursorInfo() if cursor then return "item", cursor end end
function ClearCursor() cursor = nil; emit("CURSOR_CHANGED") end
function GetMouseFoci() return { mouse } end
function SpellIsTargeting() return targeting end
function InRepairMode() return repairing end
function InCombatLockdown() return combat end
function GetTime() return now end
function GetCVarBool(key) assert(key == "bankConfirmTabCleanUp"); return confirmBank end
local cursorX, cursorY = 0, 0
function GetCursorPosition() return cursorX, cursorY end
function IsBagOpen(bag) assert(bag == 5); return ContainerFrame1:IsShown() end
function OpenBag(bag) assert(bag == 5); ContainerFrame1:Show() end
function CloseBag(bag) assert(bag == 5); ContainerFrame1:Hide() end
ContainerFrameSettingsManager = { IsUsingCombinedBags = function(_, bag) return bag == 0 end }
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { at = now + delay, callback = callback } end }
BankFrame = { IsVisible = function() return banker end, GetActiveBankType = function() return bankType end }
MerchantFrame = { IsVisible = function() return merchant end, selectedTab = 1 }
MerchantSellAllJunkButton = {
    SetShown = function(self, shown) self.shown = shown end,
    SetEnabled = function(self, enabled) self.enabled = enabled end,
    IsEnabled = function(self) return self.enabled end,
    Icon = { SetDesaturated = function(self, value) self.desaturated = value end },
}
C_MerchantFrame = { GetNumJunkItems = function() return nativeJunk end, IsSellAllJunkEnabled = function() return nativeJunk > 0 end }
C_AddOns = { IsAddOnLoaded = function(name) return name == "BetterBackpack" and betterBackpack end }
C_Bank = { FetchNumPurchasedBankTabs = function() return bankTabs end }
Enum = { BagIndex = { Backpack = 0, Bag_4 = 4, ReagentBag = 5 }, ItemQuality = { Poor = 0 }, BagSlotFlags = { ExcludeJunkSell = 1 } }
Constants = { InventoryConstants = { NumBagSlots = 4 } }
local function item(bag, slot) assert(slot == 1); return slotItems[bag] end
C_Container = {
    GetContainerNumSlots = function(bag) return (bag == 0 or bag == 5) and 1 or 0 end,
    GetContainerItemInfo = item,
    GetContainerItemID = function(bag, slot) local info = item(bag, slot); return info and info.itemID end,
    GetContainerItemQuestInfo = function() return { isQuestItem = false } end,
    GetContainerItemPurchaseInfo = function() return purchase end,
    GetBackpackSellJunkDisabled = function() return excluded end,
    GetBagSlotFlag = function(bag, flag) return bag == 5 and flag == 1 and reagentExcluded end,
    SortBags = function() bagSorts = bagSorts + 1 end,
    SortBank = function(kind) bankSorts[#bankSorts + 1] = kind end,
    UseContainerItem = function(bag, slot) uses[#uses + 1] = item(bag, slot).guid end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag, slot } end }
C_Item = {
    GetItemQualityByID = function(id) if id == 123 then return cachedQuality end end,
    GetItemGUID = function(location) return item(unpack(location)).guid end,
    GetItemIDByGUID = function(guid) if guid == "safe-guid" then return 123 end end,
}
Settings = {
    VarType = { Boolean = "boolean" },
    RegisterVerticalLayoutCategory = function() return { GetID = function() return 99 end } end,
    RegisterAddOnCategory = unneeded,
    RegisterAddOnSetting = function(_, _, key, db)
        local value = {}
        function value:SetValueChangedCallback(callback) self.callback = callback end
        function value:SetValue(newValue) db[key] = newValue; if self.callback then self.callback() end end
        return value
    end,
    CreateCheckbox = function(_, setting) options[#options + 1] = setting end,
    RegisterInitializer = function(_, row) bindingRows[#bindingRows + 1] = row end,
    OpenToCategory = function(id) Settings.opened = id end,
    KEYBINDINGS_CATEGORY_ID = 10,
}
function GetNumBindings() return #bindingOrder end
function GetBinding(i) return bindingOrder[i] end
function CreateKeybindingEntryInitializer(i) return { data = { bindingIndex = i } } end
SlashCmdList = {}
BackpackEssentialsDB = saved
local originalPrint = print
print = log
for line in io.lines("BackpackEssentials.toc") do
    local file = line:match("^(%S+%.lua)$")
    if file then assert(loadfile(file))(addonName, ns) end
end
emit("ADDON_LOADED", "OtherAddon", true)
assert(BackpackEssentialsDB == saved)
local nativePopupShow, nativeMerchantUpdate = StaticPopup_Show, MerchantFrame_Update
StaticPopup_Show, MerchantFrame_Update = nil, nil
emit("ADDON_LOADED", "BackpackEssentials")
assert(not hooks.StaticPopup_Show and not hooks.MerchantFrame_Update and not onJunkConfirmed)
emit("PLAYER_LOGIN")
advance(0)
local slash = assert(SlashCmdList.BACKPACKESSENTIALS)
assert(ns.db == BackpackEssentialsDB and ns.db ~= saved and #bindingRows == 2 and #options == 6)
slash("settings"); assert(Settings.opened == 99)
slash("binds"); assert(Settings.opened == 10)
table.insert(bindingOrder, 1, "OTHER_ACTION")
emit("ADDON_LOADED", "LateBindingAddon", true)
assert(#bindingRows == 2 and bindingRows[1].data.bindingIndex == 2 and bindingRows[2].data.bindingIndex == 3)

-- Open native reagent companion, move bags, lock/reset, preserve manually opened reagent bag.
local backpack, reagent = ContainerFrameCombinedBags, ContainerFrame1
backpack:Show(); advance(0)
assert(reagent:IsShown())
local handle = BackpackEssentialsMoveBagsButton
assert(handle:IsShown())
handle.OnDragStart(); cursorX, cursorY = 40, 20; handle.OnUpdate(); handle.OnDragStop()
assert(ns.db.offsetX == 40 and ns.db.offsetY == 20 and backpack.x == 40)
slash("lock"); assert(not handle:IsShown() and backpack.x == 40)
slash("unlock"); slash("reset"); assert(handle:IsShown() and backpack.x == 0)
slash("reagent off"); advance(0); assert(not reagent:IsShown())
reagent:Show(); slash("reagent on"); advance(0); backpack:Hide(); advance(0); assert(reagent:IsShown())
reagent:Hide(); advance(0)

-- Auto bag sort, locked-item rejection, combat deferral, cancellation on close.
local safe = { itemID = 123, guid = "safe-guid", quality = 0, stackCount = 1, hyperlink = "item:123", isLocked = true, hasNoValue = false }
slotItems[0] = safe
backpack:Show(); advance(0.3); assert(bagSorts == 0 and ns.SortStatus():find("locked", 1, true))
safe.isLocked = false
combat = true; emit("PLAYER_REGEN_DISABLED"); slash("sort bags"); assert(bagSorts == 0)
combat = false; emit("PLAYER_REGEN_ENABLED"); assert(bagSorts == 1)
backpack:Hide(); advance(0); backpack:Show(); advance(0); backpack:Hide(); advance(0.3); assert(bagSorts == 1)
backpack:Show(); advance(0.3); assert(bagSorts == 2)

-- Bank uses active type, honors confirmation and does not replay against a different bank.
banker = true; emit("BANKFRAME_OPENED"); advance(0.5); assert(bankSorts[1] == 2)
confirmBank = true; slash("sort bank"); assert(#bankSorts == 1)
confirmBank = false; bankTabs = 0; slash("sort bank"); assert(#bankSorts == 1)
bankTabs = 1; combat = true; slash("sort bank"); bankType = 1
combat = false; emit("PLAYER_REGEN_ENABLED"); assert(#bankSorts == 1)
slash("sort bank"); assert(bankSorts[2] == 1)
banker = false; emit("BANKFRAME_CLOSED")

-- Native guard on merchant and buyback switches, action mute, both delete routes.
mouse = backpack.slot
BackpackEssentials_MarkSafe(); advance(0)
assert(ns.db.marks[123] == "keep" and backpack.slot.badge.atlas == "AdventureMapIcon-Lock")
StaticPopup_Show, MerchantFrame_Update = nativePopupShow, nativeMerchantUpdate
merchant, cursor = true, 123; emit("MERCHANT_SHOW"); assert(not cursor)
assert(hooks.StaticPopup_Show and hooks.MerchantFrame_Update and onJunkConfirmed)
local shield = assert(backpack.slot.guard); assert(shield:IsShown())
MerchantFrame.selectedTab = 2; hooks.MerchantFrame_Update(); assert(not shield:IsShown())
MerchantFrame.selectedTab = 1; hooks.MerchantFrame_Update(); assert(shield:IsShown())
local chatSetting = options[1]
chatSetting:SetValue(false)
assert(ns.db.actionMessages == false)
local lines = #output; mouse = shield
BackpackEssentials_MarkSafe(); assert(not ns.db.marks[123] and not shield:IsShown() and #output == lines)
local bulk = { callback = MerchantFrame_OnSellAllJunkButtonConfirmed }
showPopup("GENERIC_CONFIRMATION", bulk); assert(popup)
BackpackEssentials_MarkSafe(); assert(ns.db.marks[123] == "keep" and not popup and shield:IsShown())
showPopup("DELETE_GOOD_ITEM_GAMEPAD", { itemGUID = "safe-guid" }); assert(not popup)
local otherDelete = { itemGUID = "unmarked-guid" }
showPopup("DELETE_ITEM", otherDelete)
hooks.StaticPopup_Show("DELETE_ITEM", nil, nil, { itemGUID = "safe-guid" })
assert(popup and popup.data == otherDelete)
slotItems[0] = nil; showPopup("GENERIC_CONFIRMATION", bulk); assert(popup)
slotItems[0] = safe; emit("BAG_UPDATE", 0); assert(not popup)
merchant = false; emit("MERCHANT_CLOSED"); assert(not shield:IsShown())
cursor = 123; showPopup("DELETE_ITEM", {}); assert(not popup and not cursor)
combat = true; cursor = 123; showPopup("DELETE_ITEM", {}); assert(popup and cursor == 123)
combat, cursor, popup = false, nil, nil

-- Explicit sale only; changed GUID and repair mode must cancel confirmation.
mouse = backpack.slot; BackpackEssentials_MarkTrash()
merchant = true; emit("MERCHANT_SHOW"); assert(not shield:IsShown())
slash("vendor"); assert(#uses == 0 and output[#output]:find("vendor confirm", 1, true))
safe.guid = "replacement"; slash("vendor confirm"); assert(#uses == 0)
slash("vendor"); repairing = true; slash("vendor confirm"); assert(#uses == 0)
repairing = false
purchase = { refundSeconds = 120, itemCount = 0, money = 100, currencyCount = 0 }
slash("vendor"); assert(output[#output]:find("vendor refund", 1, true))
slash("vendor confirm"); assert(#uses == 0)
purchase = { refundSeconds = 0, itemCount = 0, money = 0, currencyCount = 0 }
mouse = reagent.slot
slash("vendor"); assert(output[#output]:find("vendor confirm", 1, true))
lines = #output
slash("vendor confirm"); assert(#uses == 1 and uses[1] == "replacement" and #output == lines)
slash("vendor confirm"); assert(#uses == 1 and output[#output]:find("No active preview", 1, true))
chatSetting:SetValue(true)
assert(ns.db.actionMessages == true)
lines = #output
ns.SayAction("Action feedback test")
assert(#output == lines + 1 and output[#output]:find("Action feedback test", 1, true))
slash("messages off"); assert(ns.db.actionMessages == false)

-- Native bulk confirmation stays visible while Blizzard requests gray sales and emits its event.
purchase = nil
safe.quality = 1
emit("BAG_UPDATE_DELAYED")
assert(MerchantSellAllJunkButton.shown and MerchantSellAllJunkButton.enabled)
showPopup("GENERIC_CONFIRMATION", bulk)
assert(popup and output[#output]:find("Trash-marked stacks to sell: 1", 1, true) and #uses == 1)
MerchantFrame_OnSellAllJunkButtonConfirmed(); popup = nil
assert(nativeRequests == 1 and #uses == 2 and uses[2] == "replacement")
fireJunkConfirmed(); assert(#uses == 2)
showPopup("GENERIC_CONFIRMATION", bulk); popup = nil
fireJunkConfirmed(); assert(#uses == 2)
showPopup("GENERIC_CONFIRMATION", bulk); safe.guid = "changed-after-preview"
fireJunkConfirmed(); popup = nil; assert(#uses == 2)
showPopup("GENERIC_CONFIRMATION", bulk); excluded = true
emit("BAG_SLOT_FLAGS_UPDATED"); assert(not MerchantSellAllJunkButton.enabled)
fireJunkConfirmed(); popup = nil; assert(#uses == 2)
excluded = false; nativeJunk = 1; safe.quality = 0
MerchantSellAllJunkButton:SetEnabled(true) -- native update before addon post-hook
hooks.MerchantFrame_Update(); assert(MerchantSellAllJunkButton.enabled)
showPopup("GENERIC_CONFIRMATION", bulk); fireJunkConfirmed(); popup = nil; assert(#uses == 2)
safe.quality = 1
showPopup("GENERIC_CONFIRMATION", bulk); combat = true; emit("PLAYER_REGEN_DISABLED")
combat = false; emit("PLAYER_REGEN_ENABLED"); fireJunkConfirmed(); popup = nil; assert(#uses == 2)
betterBackpack = true
showPopup("GENERIC_CONFIRMATION", bulk); fireJunkConfirmed(); popup = nil; assert(#uses == 2)
betterBackpack = false

-- Reagent bag is included; exclusion, item locks, and late quality data still apply.
nativeJunk = 0
slotItems[0], slotItems[5] = nil, safe
safe.quality = nil
emit("BAG_UPDATE_DELAYED"); assert(not MerchantSellAllJunkButton.enabled)
assert(ns.JunkStatus():find("quality is unavailable", 1, true))
cachedQuality = 1; safe.isLocked = true
emit("ITEM_DATA_LOAD_RESULT", 123, true); advance(0.1)
assert(not MerchantSellAllJunkButton.enabled and ns.JunkStatus():find("item is locked", 1, true))
safe.isLocked = false
emit("ITEM_LOCK_CHANGED", 5, 1); advance(0.1)
assert(MerchantSellAllJunkButton.enabled and ns.JunkStatus():find("1 extra eligible", 1, true))
reagentExcluded = true; emit("BAG_SLOT_FLAGS_UPDATED"); assert(not MerchantSellAllJunkButton.enabled)
reagentExcluded = false; emit("BAG_SLOT_FLAGS_UPDATED"); assert(MerchantSellAllJunkButton.enabled)
showPopup("GENERIC_CONFIRMATION", bulk)
local confirmPopup, findPopup = popup, StaticPopup_FindVisible
StaticPopup_FindVisible = function(which, data)
    if which == "CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL" then return confirmPopup end
    return findPopup(which, data)
end
MerchantFrame_OnSellAllJunkButtonConfirmed(); popup = nil; assert(#uses == 2)
StaticPopup_FindVisible = findPopup
showPopup("GENERIC_CONFIRMATION", bulk); MerchantFrame_OnSellAllJunkButtonConfirmed(); popup = nil
assert(#uses == 3 and uses[3] == "changed-after-preview")

print = originalPrint
print("Backpack Essentials Lua 5.1 regression tests passed")
