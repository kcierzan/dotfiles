local terminal = "com.superlogical.terminal"

local function foreground(block_id)
  local process = assert(rex.block.call(terminal, "process", { block_id = block_id }))
  return assert(process.foreground, "Could not read the foreground process")
end

local function is_agent(process)
  for _, key in ipairs({ "name", "argv0", "invoked_path", "script" }) do
    local name = (process[key] or ""):match("[^/]+$")
    if name == "claude" or name == "opencode" then
      return true
    end
  end
  return false
end

rex.action {
  name = "open_lazygit",
  title = "Open LazyGit in a Floating Pane",
  run = function(ctx)
    assert(ctx.block_id, "Focus a terminal pane first")
    local pane = assert(rex.session.describe_block { block_id = ctx.block_id }).block
    assert(pane.creator_name == terminal, "Focus a terminal pane first")

    local process = assert(rex.block.call(terminal, "process", { block_id = ctx.block_id }))
    local cwd = assert(process.foreground and process.foreground.cwd,
      "Could not read the focused terminal's working directory")

    return assert(rex.session.new_layer {
      window_id = pane.window_id,
      bounds = { 0.1, 0.1, 0.8, 0.8 },
      focus = true,
      layout = rex.layout.block {
        flavor = terminal .. ".shell",
        options = { cwd = cwd, command = { "lazygit" } },
      },
    })
  end,
}

rex.bind("cmd+shift+g", "open_lazygit")

rex.action {
  name = "open_worktree_review",
  title = "Review Worktree in a Floating Pane",
  run = function(ctx)
    assert(ctx.block_id, "Focus a terminal pane first")
    local pane = assert(rex.session.describe_block { block_id = ctx.block_id }).block
    assert(pane.creator_name == terminal, "Focus a terminal pane first")

    local process = foreground(ctx.block_id)
    local repo = assert(rex.exec({ "git", "rev-parse", "--show-toplevel" }, {
      cwd = assert(process.cwd, "Could not read the focused terminal's working directory"),
      timeout = 5,
    }))
    assert(repo.ok, "The focused terminal is not in a Git worktree")

    return assert(rex.session.new_layer {
      window_id = pane.window_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = rex.layout.block {
        flavor = terminal .. ".shell",
        label = "Worktree Review",
        options = {
          cwd = repo.stdout:gsub("\n$", ""),
          command = {
            "env",
            "REX_REVIEW_ORIGIN=" .. ctx.block_id,
            "REX_REVIEW_AGENT_PID=" .. (is_agent(process) and tostring(process.pid) or ""),
            "nvim", "+Review",
          },
        },
      },
    })
  end,
}

rex.bind("alt+space>r", "open_worktree_review")

rex.action {
  name = "paste_worktree_review",
  title = "Paste Worktree Review into Originating Agent",
  run = function(ctx, args)
    local process = foreground(assert(ctx.block_id, "Missing originating pane"))
    assert(process.pid == args.pid and is_agent(process), "The originating agent is no longer in this pane")
    assert(type(args.markdown) == "string" and args.markdown ~= "", "No review text")
    assert(not args.markdown:find("[%z\1-\8\11-\31\127]"), "Review text contains terminal control characters")

    -- Write one bracketed paste, never a submit key. Refuse if the pane cannot accept it.
    local terminal_modes = assert(rex.block.call(terminal, "modes", { block_id = ctx.block_id }))
    for _, mode in ipairs(terminal_modes.modes) do
      if mode.number == 2004 and mode.set then
        return assert(rex.block.call(terminal, "write", {
          block_id = ctx.block_id,
          data = "\27[200~" .. args.markdown .. "\27[201~",
        }))
      end
    end
    error("The originating agent is not accepting bracketed paste")
  end,
}
