local function send_to_rex()
	local pid = tonumber(vim.env.REX_REVIEW_AGENT_PID)
	if not pid then
		vim.notify(
			"Open the Rex review from the agent pane to send directly. Use C to copy instead.",
			vim.log.levels.WARN
		)
		return
	end
	if require("review").count() == 0 then
		vim.notify("No review comments to send", vim.log.levels.WARN)
		return
	end
	if vim.fn.executable("rex") == 0 then
		vim.notify("Rex CLI is not on PATH. Use C to copy instead.", vim.log.levels.ERROR)
		return
	end

	local markdown = require("review.export").generate_markdown()
	local result = vim.system({
		"rex",
		"do",
		"paste_worktree_review",
		"-s",
		vim.env.REX_SESSION,
		"-b",
		vim.env.REX_REVIEW_ORIGIN,
		"--args",
		"-",
	}, {
		stdin = vim.json.encode({ pid = pid, markdown = markdown }),
		text = true,
		timeout = 5000,
	}):wait()
	if result.code ~= 0 then
		vim.notify(
			"Rex handoff failed. Use C to copy instead.\n" .. vim.trim(result.stderr or ""),
			vim.log.levels.ERROR
		)
		return
	end

	vim.cmd("Review close")
	vim.cmd.qall()
end

return {
	"georgeguimaraes/review.nvim",
	version = "*",
	dependencies = { "esmuellert/codediff.nvim", "MunifTanjim/nui.nvim" },
	cmd = "Review",
	opts = {},
	config = function(_, opts)
		require("review").setup(opts)
		if vim.env.REX_REVIEW_ORIGIN then
			vim.api.nvim_create_user_command(
				"ReviewSend",
				send_to_rex,
				{ desc = "Paste review into the originating Rex agent" }
			)
			vim.keymap.set("n", "<leader>aR", send_to_rex, { desc = "Send review to originating Rex agent" })
		end
	end,
}
