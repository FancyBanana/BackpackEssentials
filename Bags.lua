local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local hooked = setmetatable({}, { __mode = "k" })
local anchors = {}
local handle, drag
local layoutHooked, openedReagent

function ns.BagFrames()
    local frames = {}
    if ContainerFrameCombinedBags then
        frames[1] = ContainerFrameCombinedBags
    end
    for index = 1, NUM_CONTAINER_FRAMES or 12 do
        local frame = _G["ContainerFrame" .. index]
        if frame then
            frames[#frames + 1] = frame
        end
    end
    return frames
end

local function CombinedShown()
    return ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown()
end

function ns.BackpackFrame()
    if CombinedShown() then
        return ContainerFrameCombinedBags
    end
    for _, frame in ipairs(ns.BagFrames()) do
        if frame:IsShown() and frame.GetBagID then
            local id = frame:GetBagID()
            if ns.Readable(id) and id == 0 then
                return frame
            end
        end
    end
end

-- Let Blizzard lay out its own reagent bag alongside the combined backpack.
local function ReagentBagID()
    return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
end

local function SyncReagent()
    local id = ReagentBagID()
    local manager = ContainerFrameSettingsManager
    if not id or type(OpenBag) ~= "function" or type(CloseBag) ~= "function"
        or type(IsBagOpen) ~= "function" or not manager or type(manager.IsUsingCombinedBags) ~= "function" then
        return
    end

    if manager:IsUsingCombinedBags(id) then
        openedReagent = nil
        return
    end

    local isOpen = IsBagOpen(id)
    if not CombinedShown() or not ns.db.reagent then
        if openedReagent and isOpen then
            CloseBag(id)
        end
        openedReagent = nil
        return
    end

    local getSlots = ns.GetContainerFunction("GetContainerNumSlots")
    if not isOpen and getSlots then
        local size = getSlots(id)
        if ns.Readable(size) and type(size) == "number" and size > 0 then
            OpenBag(id)
            openedReagent = IsBagOpen(id) or nil
        end
    end
end

function ns.ScheduleReagent()
    ns.RunSoon("reagent", function()
        ns.OutOfCombat("reagent", SyncReagent)
    end)
end

local function SameAnchor(record, point, relative, relativePoint, x, y)
    return record and record.point == point and record.relative == relative
        and record.relativePoint == relativePoint and math.abs(record.x - x) < 0.01
        and math.abs(record.y - y) < 0.01
end

local function MoveRoot(frame, bagSet, dx, dy)
    if not frame:IsShown() or frame:GetNumPoints() ~= 1 then
        return
    end

    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if not point or bagSet[relative] or not (ns.Readable(x) and ns.Readable(y))
        or type(x) ~= "number" or type(y) ~= "number" then
        return
    end

    local previous = anchors[frame]
    local baseX, baseY = x, y
    if SameAnchor(previous, point, relative, relativePoint, x, y) then
        baseX, baseY = previous.baseX, previous.baseY
    end

    local scale = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    local targetX, targetY = baseX + dx * scale, baseY + dy * scale
    if math.abs(targetX - x) >= 0.01 or math.abs(targetY - y) >= 0.01 then
        frame:SetPoint(point, relative, relativePoint, targetX, targetY)
    end
    anchors[frame] = {
        point = point,
        relative = relative,
        relativePoint = relativePoint,
        baseX = baseX,
        baseY = baseY,
        x = targetX,
        y = targetY,
    }
end

-- Move native roots once; other frames follow their original anchor chains.
local function ApplyOffset()
    local frames = ns.BagFrames()
    local bagSet = {}
    for _, frame in ipairs(frames) do
        bagSet[frame] = true
    end

    local dx = drag and drag.x or ns.db.offsetX
    local dy = drag and drag.y or ns.db.offsetY
    for _, frame in ipairs(frames) do
        MoveRoot(frame, bagSet, dx, dy)
    end
end

local function ApplyLayout()
    if layoutHooked then
        ApplyOffset()
    end
    if not handle then
        return
    end

    local frame = ns.BackpackFrame()
    if ns.db.locked or not frame or not layoutHooked then
        handle:Hide()
        return
    end

    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 3)
    handle:Show()
end

function ns.RefreshBagLayout()
    ns.OutOfCombat("layout", ApplyLayout)
end

function ns.EndBagDrag()
    if not drag then
        return
    end

    ns.db.offsetX, ns.db.offsetY = drag.x, drag.y
    drag = nil
    handle:SetScript("OnUpdate", nil)
    ns.RefreshBagLayout()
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

local function StartDrag()
    if ns.InCombat() or ns.db.locked or not ns.BackpackFrame() then
        return
    end

    local x, y = GetCursorPosition()
    drag = { cursorX = x, cursorY = y, x = ns.db.offsetX, y = ns.db.offsetY }
    -- Cursor motion has no event; update only during an active drag.
    handle:SetScript("OnUpdate", DragUpdate)
end

local function CreateHandle()
    if handle then
        return
    end

    handle = CreateFrame("Button", addonName .. "MoveBagsButton", UIParent, "UIPanelButtonTemplate")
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
    local isOpen = ns.BackpackFrame() ~= nil
    if not isOpen then
        ns.EndBagDrag()
    end
    ns.BackpackChanged(isOpen)
    ns.RefreshBagLayout()
    ns.ScheduleMarks()
end

function ns.BagsChanged()
    ns.RunSoon("bags", ObserveBags)
end

local function NativeLayoutChanged()
    anchors = {}
    ns.RefreshBagLayout()
end

local function BagVisibilityChanged(frame)
    ns.BagsChanged()
    if frame == ContainerFrameCombinedBags then
        ns.ScheduleReagent()
    elseif openedReagent and not frame:IsShown() and frame.GetBagID then
        local id = frame:GetBagID()
        if ns.Readable(id) and id == ReagentBagID() then
            openedReagent = nil
        end
    end
end

local function HookBagFrame(frame)
    if hooked[frame] or not frame.HookScript then
        return
    end

    frame:HookScript("OnShow", BagVisibilityChanged)
    frame:HookScript("OnHide", BagVisibilityChanged)
    if hooksecurefunc and type(frame.UpdateItems) == "function" then
        hooksecurefunc(frame, "UpdateItems", ns.ScheduleMarks)
    end
    hooked[frame] = true
end

local function InitializeBags()
    CreateHandle()
    if not layoutHooked and type(UpdateContainerFrameAnchors) == "function" and hooksecurefunc then
        hooksecurefunc("UpdateContainerFrameAnchors", NativeLayoutChanged)
        layoutHooked = true
    end
    for _, frame in ipairs(ns.BagFrames()) do
        HookBagFrame(frame)
    end
    ns.ScheduleReagent()
    ns.BagsChanged()
end

function ns.InitBags()
    ns.OutOfCombat("setup", InitializeBags)
end
