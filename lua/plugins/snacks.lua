return {
  "folke/snacks.nvim",
  ---@type snacks.Config
  opts = {
    scroll = { enabled = false },
    notifier = {
      filter = function(notif)
        return not (notif.msg and notif.msg:find("AutoSave"))
      end,
    },
    -- animate = {
    --   fps = 120, -- frames per second. Global setting for all animations
    --   easing = "linear",
    -- }
  },
}
