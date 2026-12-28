local M = {}

M.layouts = {}
M.layout_order = {}
M.current_name = nil

local DEFAULT_SWIPE_ACTION = "workspace"
M.swipe_action = nil

local function apply_swipe_action(action)
    if M.swipe_action == action then return end
    if M.swipe_action then
        hl.gesture({ fingers = 3, direction = "horizontal", action = "unset" })
    end
    hl.gesture({ fingers = 3, direction = "horizontal", action = action })
    M.swipe_action = action
end

-- Persist the user-selected layout across sessions/reboots.
local function state_file()
    local ok, path = pcall(function()
        local base = os.getenv("XDG_STATE_HOME")
        if not base or base == "" then
            base = (os.getenv("HOME") or "") .. "/.local/state"
        end
        return base .. "/hypr/layout"
    end)
    return ok and path or nil
end

function M.load_saved_layout()
    local path = state_file()
    if not path then return nil end
    local ok, name = pcall(function()
        local f = io.open(path, "r")
        if not f then return nil end
        local content = f:read("*l")
        f:close()
        return content
    end)
    if ok and name and name ~= "" then
        return name
    end
    return nil
end

local function save_layout(name)
    local path = state_file()
    if not path then return end
    pcall(function()
        local f = io.open(path, "w")
        if not f then
            os.execute("mkdir -p '" .. path:match("(.*)/") .. "'")
            f = io.open(path, "w")
        end
        if f then
            f:write(name, "\n")
            f:close()
        end
    end)
end

function M.register(def)
    assert(def.name and def.engine, "Layout must define name and engine")
    def.display_name = def.display_name or def.name
    def.actions = def.actions or {}

    if def.init then
        def.init(def)
    end

    M.layouts[def.name] = def
    local found = false
    for _, name in ipairs(M.layout_order) do
        if name == def.name then
            found = true
            break
        end
    end
    if not found then
        table.insert(M.layout_order, def.name)
    end
end

function M.is_layout_available(name)
    local layout = M.layouts[name]
    if not layout then return false end
    if layout.is_available then
        local ok, avail = pcall(layout.is_available, layout)
        if ok then return avail end
        return false
    end
    if layout.is_enabled then
        local ok, enabled = pcall(layout.is_enabled, layout)
        if ok then return enabled end
        return false
    end
    return true
end

function M.get_active_layout()
    if not M.current_name then return nil end
    return M.layouts[M.current_name]
end

-- `persist`: remember this as the preferred layout. Defaults to true unless
-- `silent`, so startup restores and automatic fallbacks don't overwrite the
-- saved choice.
function M.set_layout(name, silent, persist)
    if persist == nil then persist = not silent end
    local layout = M.layouts[name]
    if not layout then
        hl.notification.create({ text = "Unknown layout: " .. tostring(name), timeout = 3000 })
        return false
    end

    if not M.is_layout_available(name) then
        if not silent then
            local reason = layout.unavailable_reason or layout.disabled_reason or (layout.display_name .. " is not available")
            hl.notification.create({ text = reason, timeout = 3000 })
        end
        return false
    end

    if M.current_name and M.current_name ~= name then
        local old_layout = M.layouts[M.current_name]
        if old_layout and old_layout.on_deactivate then
            pcall(old_layout.on_deactivate, old_layout)
        end
    end

    M.current_name = name
    if persist then
        save_layout(name)
    end

    hl.config({
        general = {
            layout = layout.engine,
        },
    })

    apply_swipe_action(layout.swipe_action or DEFAULT_SWIPE_ACTION)

    if layout.on_activate then
        pcall(layout.on_activate, layout)
    end

    if not silent then
        hl.notification.create({
            text = "Layout: " .. layout.display_name,
            timeout = 2000,
        })
    end

    return true
end

function M.cycle_layout(step, persist)
    step = step or 1
    if persist == nil then persist = true end
    if #M.layout_order == 0 then return end

    local current_idx = 1
    for idx, name in ipairs(M.layout_order) do
        if name == M.current_name then
            current_idx = idx
            break
        end
    end

    local n = #M.layout_order
    for offset = 1, n do
        local candidate_idx = ((current_idx - 1 + (step * offset)) % n) + 1
        local candidate_name = M.layout_order[candidate_idx]
        if M.is_layout_available(candidate_name) then
            M.set_layout(candidate_name, false, persist)
            return
        end
    end
end

function M.has_action(action_name)
    local layout = M.get_active_layout()
    return layout ~= nil and layout.actions[action_name] ~= nil
end

function M.dispatch_action(action_name, ...)
    local layout = M.get_active_layout()
    if layout and layout.actions and layout.actions[action_name] then
        return layout.actions[action_name](...)
    end
end

local function handle_monitor_change()
    -- If the saved layout needs multiple monitors and enough are connected
    -- again (e.g. a monitor was unplugged then reconnected), switch back to it.
    local saved = M.load_saved_layout()
    local saved_layout = saved and M.layouts[saved]
    if saved_layout
        and (saved_layout.min_monitors or 1) > 1
        and saved ~= M.current_name
        and M.is_layout_available(saved)
    then
        M.set_layout(saved, false, false)
        return
    end

    if M.current_name and not M.is_layout_available(M.current_name) then
        local old_layout = M.layouts[M.current_name]
        local name = old_layout and old_layout.display_name or M.current_name
        local reason = (old_layout and old_layout.min_monitors)
            and ("requires " .. old_layout.min_monitors .. " monitors")
            or "unavailable"
        hl.notification.create({
            text = name .. " disabled (" .. reason .. "). Switching to Dwindle.",
            timeout = 3000,
        })
        if not M.set_layout("dwindle", false, false) then
            M.cycle_layout(1, false)
        end
    end
end

pcall(function()
    hl.on("monitor.added", handle_monitor_change)
    hl.on("monitor.removed", handle_monitor_change)
end)

return M
