local addonName, ns = ...

local hooked = setmetatable({}, { __mode = "k" })
local anchors = setmetatable({}, { __mode = "k" })
local handle, drag
local layoutHooked, bagsQueued, reagentQueued
local openedReagent

function ns.BagFrames()
    local frames = {}
    if ContainerFrameCombinedBags then frames[1] = ContainerFrameCombinedBags end
    for i = 1, NUM_CONTAINER_FRAMES or 12 do
        local frame = _G["ContainerFrame" .. i]
        if frame then frames[#frames + 1] = frame end
    end
    return frames
end

function ns.ReagentID()
    return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
end

local function CombinedShown()
    return ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown()
end

function ns.BackpackFrame()
    if CombinedShown() then return ContainerFrameCombinedBags end
    for _, frame in ipairs(ns.BagFrames()) do
        if frame:IsShown() and frame.GetBagID then
            local id = frame:GetBagID()
            if ns.Readable(id) and id == 0 then return frame end
        end
    end
end

-- Use Blizzard's real reagent bag; never copy its buttons or hide its frame.
-- Blizzard's own bag layout puts the separate bag alongside the combined grid.
local function SyncReagent()
    local id = ns.ReagentID()
    if not id or not (OpenBag and CloseBag and IsBagOpen) then return end
    local manager = ContainerFrameSettingsManager
    if not (manager and manager.IsUsingCombinedBags) or manager:IsUsingCombinedBags(id) then
        openedReagent = nil
        return
    end
    if not CombinedShown() or not ns.db.reagent then
        if openedReagent and IsBagOpen(id) then CloseBag(id) end
        openedReagent = nil
        return
    end
    if not IsBagOpen(id) and C_Container and C_Container.GetContainerNumSlots then
        local size = C_Container.GetContainerNumSlots(id)
        if ns.Readable(size) and type(size) == "number" and size > 0 then
            OpenBag(id)
            openedReagent = IsBagOpen(id) or nil
        end
    end
end

function ns.ScheduleReagent()
    if reagentQueued or not (C_Timer and C_Timer.After) then return end
    reagentQueued = true
    C_Timer.After(0, function()
        reagentQueued = false
        ns.OutOfCombat("reagent", SyncReagent)
    end)
end

local function SameAnchor(record, point, relative, relativePoint, x, y)
    return record and record.point == point and record.relative == relative
        and record.relativePoint == relativePoint and math.abs(record.x - x) < 0.01
        and math.abs(record.y - y) < 0.01
end

-- Translate native anchor roots only. Other bags follow via their native anchors.
-- Remember both original/applied coordinates so repeated refreshes do not drift.
local function ApplyOffset()
    local frames, bagSet = ns.BagFrames(), {}
    for _, frame in ipairs(frames) do bagSet[frame] = true end
    local dx = drag and drag.x or ns.db.offsetX
    local dy = drag and drag.y or ns.db.offsetY
    for _, frame in ipairs(frames) do
        if frame:IsShown() and frame:GetNumPoints() == 1 then
            local point, relative, relativePoint, x, y = frame:GetPoint(1)
            if point and not bagSet[relative] and ns.Readable(x) and ns.Readable(y)
                and type(x) == "number" and type(y) == "number" then
                local last = anchors[frame]
                local baseX, baseY = x, y
                if SameAnchor(last, point, relative, relativePoint, x, y) then
                    baseX, baseY = last.baseX, last.baseY
                end
                local scale = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
                local targetX, targetY = baseX + dx * scale, baseY + dy * scale
                if math.abs(targetX - x) >= 0.01 or math.abs(targetY - y) >= 0.01 then
                    frame:SetPoint(point, relative, relativePoint, targetX, targetY)
                end
                anchors[frame] = { point = point, relative = relative, relativePoint = relativePoint,
                    baseX = baseX, baseY = baseY, x = targetX, y = targetY }
            end
        end
    end
end

local function PlaceHandle()
    if not handle then return end
    local frame = ns.BackpackFrame()
    if ns.db.locked or not frame or not layoutHooked then
        handle:Hide()
        return
    end
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 3)
    handle:Show()
end

local function ApplyLayout()
    if layoutHooked then ApplyOffset() end
    PlaceHandle()
end

function ns.RefreshBagLayout()
    ns.OutOfCombat("layout", ApplyLayout)
end

local function DragUpdate()
    if not drag or ns.InCombat() or not ns.BackpackFrame() then
        ns.EndBagDrag()
        return
    end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    drag.x = ns.db.offsetX + (x - drag.cursorX) / scale
    drag.y = ns.db.offsetY + (y - drag.cursorY) / scale
    ApplyOffset()
end

function ns.EndBagDrag()
    if not drag then return end
    ns.db.offsetX, ns.db.offsetY = drag.x, drag.y
    drag = nil
    handle:SetScript("OnUpdate", nil)
    ns.RefreshBagLayout()
end

local function StartDrag()
    if ns.InCombat() or ns.db.locked or not ns.BackpackFrame() then return end
    local x, y = GetCursorPosition()
    drag = { cursorX = x, cursorY = y, x = ns.db.offsetX, y = ns.db.offsetY }
    -- No cursor-motion event: update only during an active drag.
    handle:SetScript("OnUpdate", DragUpdate)
end

local function CreateHandle()
    if handle then return end
    handle = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
    handle:SetSize(74, 20)
    handle:SetText("Move bags")
    handle:SetFrameStrata("DIALOG")
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", StartDrag)
    handle:SetScript("OnDragStop", ns.EndBagDrag)
    handle:SetScript("OnHide", ns.EndBagDrag)
    handle:Hide()
end

local function ObserveBags()
    bagsQueued = false
    if not ns.BackpackFrame() then ns.EndBagDrag() end
    ns.BackpackChanged(ns.BackpackFrame() ~= nil)
    ns.RefreshBagLayout()
    ns.ScheduleMarks()
end

function ns.BagsChanged()
    if bagsQueued then return end
    if C_Timer and C_Timer.After then
        bagsQueued = true
        C_Timer.After(0, ObserveBags)
    else
        ObserveBags()
    end
end

function ns.InitBags()
    ns.OutOfCombat("setup", function()
        CreateHandle()
        if not layoutHooked and type(UpdateContainerFrameAnchors) == "function" and hooksecurefunc then
            hooksecurefunc("UpdateContainerFrameAnchors", function()
                anchors = setmetatable({}, { __mode = "k" })
                ns.RefreshBagLayout()
            end)
            layoutHooked = true
        end
        for _, frame in ipairs(ns.BagFrames()) do
            if not hooked[frame] and frame.HookScript then
                hooked[frame] = true
                local function VisibilityChanged(self)
                    ns.BagsChanged()
                    if self == ContainerFrameCombinedBags then ns.ScheduleReagent() end
                end
                frame:HookScript("OnShow", VisibilityChanged)
                frame:HookScript("OnHide", VisibilityChanged)
                if hooksecurefunc and type(frame.UpdateItems) == "function" then
                    hooksecurefunc(frame, "UpdateItems", ns.ScheduleMarks)
                end
            end
        end
        ns.ScheduleReagent()
        ns.BagsChanged()
    end)
end
