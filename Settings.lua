local addonName, ns = ...
assert(addonName and ns, "Backpack Essentials must load through its TOC")

local category
local settings = {}
local bindingRows = {}
local bindingActions = {
    "BACKPACKESSENTIALS_MARK_SAFE",
    "BACKPACKESSENTIALS_MARK_TRASH",
}

-- Let Blizzard capture keys, resolve conflicts, and save the active binding set.
function ns.AddBindingRows()
    if not category or ns.InCombat()
        or type(Settings.RegisterInitializer) ~= "function"
        or type(CreateKeybindingEntryInitializer) ~= "function"
        or type(GetNumBindings) ~= "function" or type(GetBinding) ~= "function" then
        return
    end

    local indices = {}
    for index = 1, GetNumBindings() do
        local action = GetBinding(index)
        if ns.Readable(action) and type(action) == "string" then
            indices[action] = index
        end
    end
    for _, action in ipairs(bindingActions) do
        if not indices[action] then
            return -- Bindings.xml might not be registered yet.
        end
    end

    for _, action in ipairs(bindingActions) do
        local row = bindingRows[action]
        if row then
            row.data.bindingIndex = indices[action]
        else
            row = CreateKeybindingEntryInitializer(indices[action], false)
            Settings.RegisterInitializer(category, row)
            bindingRows[action] = row
        end
    end
end

local options = {
    {
        key = "actionMessages",
        label = "Show addon messages in chat",
        tooltip = "Show all Backpack Essentials chat messages, including help, errors, and warnings. Does not affect Blizzard messages or confirmation dialogs.",
    },
    {
        key = "locked",
        label = "Lock bag position",
        tooltip = "Hides the Move bags handle. Uncheck to move your backpack again.",
        apply = function()
            ns.EndBagDrag()
            ns.RefreshBagLayout()
        end,
    },
    {
        key = "reagent",
        label = "Show reagent bag beside backpack",
        tooltip = "Opens Blizzard's reagent bag alongside the combined backpack when available.",
        apply = ns.ScheduleReagent,
    },
    {
        key = "sortBags",
        label = "Sort bags when backpack opens",
        tooltip = "Requests Blizzard's bag sort when you open your backpack.",
    },
    {
        key = "sortBank",
        label = "Sort bank when it opens",
        tooltip = "Sorts the active bank when it opens, unless Blizzard requires cleanup confirmation. Use Blizzard's sort button if confirmation is enabled.",
    },
    {
        key = "sortCombat",
        label = "Attempt automatic sorting in combat",
        tooltip = "Blizzard may block sorting in combat. When unchecked, Backpack Essentials waits until combat ends if the window stays open.",
    },
}

local optionsByKey = {}
for _, option in ipairs(options) do
    optionsByKey[option.key] = option
end

local function CanRegister()
    return Settings and Settings.VarType and Settings.VarType.Boolean
        and type(Settings.RegisterVerticalLayoutCategory) == "function"
        and type(Settings.RegisterAddOnSetting) == "function"
        and type(Settings.CreateCheckbox) == "function"
        and type(Settings.RegisterAddOnCategory) == "function"
end

function ns.RegisterSettings()
    if category or not ns.db or not CanRegister() then
        return
    end

    category = Settings.RegisterVerticalLayoutCategory("Backpack Essentials")
    for _, option in ipairs(options) do
        local key = option.key
        local setting = Settings.RegisterAddOnSetting(category, addonName .. "_" .. key, key,
            ns.db, Settings.VarType.Boolean, option.label, ns.GetDefault(key))
        if option.apply then
            setting:SetValueChangedCallback(option.apply)
        end
        settings[key] = setting
        Settings.CreateCheckbox(category, setting, option.tooltip)
    end
    ns.AddBindingRows()
    Settings.RegisterAddOnCategory(category)
end

function ns.SetOption(key, value)
    local setting = settings[key]
    if setting then
        setting:SetValue(value, true)
        return
    end

    -- Keep slash commands usable if Blizzard's Settings panel is unavailable.
    ns.db[key] = value
    local option = optionsByKey[key]
    if option and option.apply then
        option.apply()
    end
end

local function OpenCategory(id)
    if ns.InCombat() then
        ns.Say("Open Settings after combat.")
    elseif id and Settings and type(Settings.OpenToCategory) == "function" then
        Settings.OpenToCategory(id)
    else
        ns.Say("Settings unavailable. Use /be help for commands.")
    end
end

function ns.OpenSettings()
    ns.RegisterSettings()
    ns.AddBindingRows()
    OpenCategory(category and category:GetID())
end

function ns.OpenKeybindings()
    OpenCategory(Settings and Settings.KEYBINDINGS_CATEGORY_ID)
end
