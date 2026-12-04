local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

BINDING_NAME_BACKPACKESSENTIALS_MARK_SAFE = "Toggle Safe mark on hovered item"
BINDING_NAME_BACKPACKESSENTIALS_MARK_TRASH = "Toggle Trash mark on hovered item"

local function MarkHoveredItem(mark)
    if ns.db then
        ns.MarkItem(mark, "")
    end
end

function BackpackEssentials_MarkSafe()
    MarkHoveredItem("keep")
end

function BackpackEssentials_MarkTrash()
    MarkHoveredItem("sell")
end
