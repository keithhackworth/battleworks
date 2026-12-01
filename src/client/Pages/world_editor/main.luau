local WorldEditorAccess = require(script.Parent.Parent.Parent.UI.WorldEditorAccess)

return {
	layout = "standard",
	editor = true,
	mount = function(context)
		local ok, message = WorldEditorAccess.open(context.content)
		assert(ok, message)
		context.scope:add(WorldEditorAccess.close)
		WorldEditorAccess.setPrivateLobbyHandler(function() context.router:navigate("competitions") end)
		context.scope:add(function() WorldEditorAccess.setPrivateLobbyHandler(nil) end)
	end,
	unmount = function() end,
}
