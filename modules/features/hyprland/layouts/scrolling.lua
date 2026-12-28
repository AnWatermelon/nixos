local M = {}

M.config = {
    resize_step = 0.05,
}

M.definition = {
    name = "scrolling",
    display_name = "Scrolling",
    engine = "scrolling",
    -- 3-finger horizontal swipe scrolls columns instead of switching workspaces.
    swipe_action = "scroll_move",

    init = function(self)
        hl.config({
            scrolling = {
                column_width = 0.5,
                fullscreen_on_one_column = true,
                explicit_column_widths = "0.333, 0.5, 0.667, 1.0",
            },
        })
    end,

    actions = {
        toggle_full_width = function()
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
        end,
        grow_width = function()
            hl.dispatch(hl.dsp.layout("colresize +" .. M.config.resize_step))
        end,
        shrink_width = function()
            hl.dispatch(hl.dsp.layout("colresize -" .. M.config.resize_step))
        end,
        cycle_width = function()
            hl.dispatch(hl.dsp.layout("colresize +conf"))
        end,
        scroll_next = function()
            hl.dispatch(hl.dsp.layout("focus r"))
        end,
        scroll_prev = function()
            hl.dispatch(hl.dsp.layout("focus l"))
        end,
        cycle_next = function()
            hl.dispatch(hl.dsp.layout("focus r"))
        end,
        cycle_prev = function()
            hl.dispatch(hl.dsp.layout("focus l"))
        end,
        promote = function()
            hl.dispatch(hl.dsp.layout("promote"))
        end,
        toggle_split = function()
            hl.dispatch(hl.dsp.layout("consume_or_expel next"))
        end,
    },
}

return M
