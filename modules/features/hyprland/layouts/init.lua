local manager = require("layouts/manager")
local dual_master = require("layouts/dual_master")
local dwindle = require("layouts/dwindle")
local master = require("layouts/master")
local scrolling = require("layouts/scrolling")

dual_master.load_display_config()

manager.register(dual_master.definition)
manager.register(dwindle.definition)
manager.register(master.definition)
manager.register(scrolling.definition)

-- Saved layout (from SUPER+Backspace etc.) wins; otherwise default to dwindle.
local function preferred_layout()
    local saved = manager.load_saved_layout()
    if saved and manager.layouts[saved] then
        return saved
    end
    return "dwindle"
end

local function apply_preferred()
    local preferred = preferred_layout()
    if manager.current_name == preferred then return end
    if manager.is_layout_available(preferred) then
        manager.set_layout(preferred, true)
    elseif not manager.current_name then
        manager.set_layout("dwindle", true)
    end
end

apply_preferred()

-- Monitors may not be enumerated yet at config load; retry once started.
pcall(function()
    hl.on("hyprland.start", apply_preferred)
end)

return manager
