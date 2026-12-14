local Data=require(script.Parent.ArenaData)
local Formats={}
local presets={[1]="one_vs_one",[2]="two_vs_two",[3]="three_vs_three"}
local captions={one_vs_one="1v1",two_vs_two="2v2",three_vs_three="3v3",no_teams="No Teams"}

function Formats.id(format)
 if type(format)=="string" then return format end
 local sizes=format.teamSizes
 if #sizes==0 then return "individual_"..format.minPlayers.."_"..format.maxPlayers end
 if #sizes==2 and sizes[1]==sizes[2] and presets[sizes[1]] then return presets[sizes[1]] end
 return "teams_"..table.concat(sizes,"_")
end

function Formats.isIndividual(id)
 return id:match("^individual_%d+_%d+$")~=nil
end

function Formats.label(id)
 local sizes=id:match("^teams_([%d_]+)$")
 if sizes then return (sizes:gsub("_","v")) end
 local minimum,maximum=id:match("^individual_(%d+)_(%d+)$")
 if minimum then return "No Teams ("..minimum.."–"..maximum..")" end
 return captions[id] or id
end

function Formats.ids(list)
 local ids={}
 for _,format in list do table.insert(ids,Formats.id(format)) end
 return ids
end

function Formats.resolve(entry,implementation)
 if type(entry)=="string" then return assert(implementation.formats[entry],"Unsupported format: "..entry) end
 Data.keys(entry,{teamSizes=true,minPlayers=true,maxPlayers=true})
 Data.array(entry.teamSizes,2)
 local limits=implementation.formatLimits or {}
 local function capacity(value,limit)
  return Data.finite(value) and value%1==0 and value>=1 and value<=limit
 end
 if #entry.teamSizes==0 then
  local limit=limits.individual or 0
  assert(capacity(entry.minPlayers,limit) and capacity(entry.maxPlayers,limit) and entry.minPlayers<=entry.maxPlayers,"Invalid individual participant range")
  return {teams={},minPlayers=entry.minPlayers,maxPlayers=entry.maxPlayers}
 end
 local alpha,bravo=entry.teamSizes[1],entry.teamSizes[2]
 local limit=limits.perTeam or 0
 assert(#entry.teamSizes==2 and capacity(alpha,limit) and capacity(bravo,limit) and alpha+bravo<=(limits.total or 0)
  and entry.minPlayers==nil and entry.maxPlayers==nil,"Invalid team capacities for this game mode")
 return implementation.formats[Formats.id(entry)] or {teams={alpha=alpha,bravo=bravo}}
end

function Formats.find(mode,id,implementation)
 for _,entry in mode.formats do
  if Formats.id(entry)==id then return Formats.resolve(entry,implementation) end
 end
end

return Formats
