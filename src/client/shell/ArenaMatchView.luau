-- Presentation is shared by an editor overlay and a future standalone HUD.
local View={}
local function sorted(record)
 local keys={}
 for key in record or {} do table.insert(keys,key) end
 table.sort(keys)
 return keys
end

local function values(lines,record,prefix)
 for _,key in sorted(record) do
  local value=record[key]
  if type(value)=="table" then values(lines,value,prefix..key.." / ")
  elseif type(value)=="number" or type(value)=="string" or type(value)=="boolean" then
   table.insert(lines,prefix..key.."   "..tostring(value))
  end
 end
end

function View.summary(match)
 local presentation=match.presentation or {}
 local result=match.results
 local lines={presentation.name or match.modeName or "Arena",presentation.objective or match.state}
 if presentation.showRound then table.insert(lines,"Round "..match.round) end
 if match.state=="Countdown" then table.insert(lines,"Starts in "..math.ceil(match.countdown)) end
 if type(presentation.remaining)=="number" then table.insert(lines,"Time remaining   "..math.ceil(math.max(0,presentation.remaining))) end
 values(lines,match.scores,if match.individual then "Participant " else "Team ")
 for _,goal in match.goals or {} do
  if goal.endsMatch then
   local objective=if goal.description and goal.description~="" then goal.description else goal.name
   table.insert(lines,objective..(if goal.subject then " • "..goal.subject else "").." • "..goal.status.." ("..goal.progress..")")
  end
 end
 values(lines,presentation.stats,"")
 values(lines,presentation.status,"")
 if result then
  if result.cancelled then table.insert(lines,"Match cancelled")
  elseif result.success~=nil and not result.reason then table.insert(lines,if result.success then "Mission accomplished" else "Mission failed")
  elseif result.draw then table.insert(lines,"Draw")
  elseif result.winnerTeam then table.insert(lines,"Winning team   "..result.winnerTeam)
  elseif result.winnerParticipant then table.insert(lines,"Winner   "..result.winnerParticipant) end
  if result.reason then table.insert(lines,result.reason) end
  if result.duration then table.insert(lines,"Match duration   "..math.floor(result.duration).."s") end
  values(lines,result.mode,"")
  for index,round in result.rounds or {} do values(lines,round,"Round "..index.." / ") end
 end
 return table.concat(lines,"\n")
end

function View.diagnostics(info)
 local lines={"Match "..info.id.." / "..info.state,"Snapshot "..info.snapshot,"Mode "..info.mode.id}
 values(lines,info.rules,"Rule ")
 for _,participant in info.participants do
  table.insert(lines,participant.id.." / "..participant.kind.." / "..(participant.team or "Individual").." / "..(participant.status or "Pending"))
 end
 for _,event in info.events do
  local detail=event.detail
  local label=string.format("%.1fs / round %d / %s",event.time,event.round,event.kind)
  if type(detail)=="string" then table.insert(lines,label.." / "..detail) else
   table.insert(lines,label)
   values(lines,detail,"  ")
  end
 end
 if info.results and info.results.reason then table.insert(lines,"Completion / "..info.results.reason) end
 return table.concat(lines,"\n")
end
return View
