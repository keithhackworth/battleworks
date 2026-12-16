local function reportSelection(item)
	print(item.id)
end

local disabled = table.freeze({replay_lab=true})
local items = {}
for _, item in ipairs({
	{ id = "home", text = "Home", route = "home" },
	{ id = "battle", text = "Training Grounds", route = "battle" },
	{ id = "campaign", text = "Campaign", route = "campaign" },
	{ id = "competitions", text = "Battle Arena", route = "competitions" },
	{ id = "motor_pool", text = "Motor Pool", route = "motor_pool" },
	{ id = "replay_lab", text = "Replay Lab", route = "replay_lab" },
	{ id = "gear", text = "Gear", route = "gear" },
	{ id = "world_editor", text = "World Editor", route = "world_editor" },
}) do
	if not disabled[item.route] then
		item.onSelect = reportSelection
		table.insert(items, table.freeze(item))
	end
end

return table.freeze({ initialRoute = "home", items = table.freeze(items), disabled = disabled })
