-- One renderer per persistent tank ID; selection never replaces a model.
local Components=require(game.ReplicatedStorage.Shared.VehicleComponents)
local Registry = {}
function Registry.sync(renderers, states, create)
	for id, renderer in renderers do
		local state = states[id]
		if not state or renderer.tankType ~= (state.tankType or "Boomer") or renderer.generation ~= (state.generation or 0) or (state.weaponId and renderer.weaponId and renderer.weaponId~=state.weaponId) or renderer.hasAssembly~=(state.assembly~=nil) then
			renderer:destroy(); renderers[id] = nil
		end
	end
	for id, state in states do
		if not renderers[id] then
			local components
   if state.assembly then
    local ok,profile=pcall(function() return Components.resolve(Components.decodeAssembly(state.assembly)) end)
    if ok then components=profile end
   end
   local renderer = create(id,state.tankType or "Boomer",state.weaponId,nil,components)
   renderer.hasAssembly=state.assembly~=nil
   renderer.generation = state.generation or 0
			renderer:resetPose(state); renderers[id] = renderer
		end
		local renderer=renderers[id]
		if renderer.setPaint then renderer:setPaint(state.paint) end
	end
end
return Registry
