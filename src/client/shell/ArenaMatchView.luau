-- Presentation is shared by an editor overlay and a future standalone HUD.
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local Theme=require(script.Parent.Parent.UI.Theme)
local Palette=Theme.palettes.Engineering
local Markers=require(game.ReplicatedStorage.Shared.GameplayMarkers)
local Teams=require(game.ReplicatedStorage.Shared.ArenaTeams)
local View={}
local function sorted(record)
 local keys={}
 for key in record or {} do table.insert(keys,key) end
 table.sort(keys)
 return keys
end

local function escapeRichText(value)
 return (value:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"))
end

function View.scoreText(match,richText)
 local scores={}
 local own=match.raceViewer
 if match.individual then
  if own and match.scores and match.scores[own]~=nil then
   table.insert(scores,"Your score  "..match.scores[own])
  end
 else
  local ids=sorted(match.scores)
  if match.viewerTeam and match.scores and match.scores[match.viewerTeam]~=nil then
   table.remove(ids,table.find(ids,match.viewerTeam))
   table.insert(ids,1,match.viewerTeam)
  end
  for _,id in ids do
   local label=(if id==match.viewerTeam then "YOUR TEAM · " else "")..Teams.name(match.teamNames,id).."  "..match.scores[id]
   if richText then
    local color=Teams.color(id)
    label=string.format('<font color="#%s">%s</font>',color:ToHex(),escapeRichText(label))
   end
   table.insert(scores,label)
  end
  if own and match.individualScores and match.individualScores[own]~=nil then
   table.insert(scores,"Your points  "..match.individualScores[own])
  end
 end
 return table.concat(scores,"   •   ")
end

function View.controlText(match,richText)
 local lines={}
 for _,id in sorted(match.controlClocks) do
  local goal=match.controlClocks[id]
  local teams={}
  local controlled=false
  for _,team in sorted(goal.teams) do
   local entry=goal.teams[team]
   local tenths=math.floor(math.max(0,entry.time)*10)
   local label=Teams.name(match.teamNames,team)
   controlled=controlled or entry.controlling or entry.contested
   if richText then
    local color=Markers.teamColor(team)
    label=string.format('<font color="#%s">●</font> %s',color:ToHex(),escapeRichText(label))
   end
   local state=if entry.contested then "Contested" elseif entry.controlling then "Controls" else "—"
   table.insert(teams,string.format("%s %d:%02d.%d %s",label,math.floor(tenths/600),math.floor(tenths/10)%60,tenths%10,state))
  end
  if #teams>0 then table.insert(lines,(if richText then escapeRichText(goal.name) else goal.name)..(if controlled then " · " elseif goal.occupied then " · Uncontrolled · " else " · Unoccupied · ")..table.concat(teams,"  •  ")) end
 end
 return table.concat(lines,"\n")
end

function View.createScoreBar(parent)
 local bar=Instance.new("TextLabel")
 bar.Name="ArenaScore"
 bar.AnchorPoint=Vector2.new(.5,0)
 bar.Position=UDim2.new(.5,0,0,8)
 bar.Size=UDim2.new(.9,0,0,30)
 Style.surface(bar,Palette.Panel,Palette.Border,Style.metrics.controlRadius)
 Style.text(bar,"Telemetry",Palette.TextPrimary)
 bar.TextTruncate=Enum.TextTruncate.AtEnd
 bar.BorderSizePixel=0
 bar.ZIndex=30
 bar.Visible=false
 bar.Parent=parent
 local limit=Instance.new("UISizeConstraint")
 limit.MaxSize=Vector2.new(520,90)
 limit.Parent=bar
 return bar
end

function View.updateScoreBar(bar,match)
 if not bar then return end
 local score=if match and match.state~="Results" then View.scoreText(match,true) else ""
 local control=if match and match.state=="Active" then View.controlText(match,true) else ""
 local teamMatch=match and not match.individual and score~=""
 local height=30
 if teamMatch then
  -- Telemetry uses a monospace font. Reserve wrapping space for authored names
  -- at the current viewport width and keep short scoreboards on one line.
  local plain=View.scoreText(match)
  local width=math.max(1,bar.AbsoluteSize.X-2*Style.spacing.sm)
  local columns=math.floor(width/(Style.typography.Telemetry[1]*.65))
  if (utf8.len(plain) or #plain)>columns then
   height=2*Style.metrics.compact+Style.spacing.xs
  end
 end
 bar.Size=UDim2.new(.9,0,0,height)
 bar.RichText=teamMatch==true
 bar.TextWrapped=teamMatch==true
 bar.TextTruncate=if teamMatch then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd
 bar.Text=score
 bar.Visible=score~=""
 local clocks=bar:FindFirstChild("ObjectiveControlClocks")
 if control~="" and not clocks then
  clocks=Instance.new("TextLabel")
  clocks.Name="ObjectiveControlClocks";clocks.Position=UDim2.fromScale(0,1)
  clocks.Size=UDim2.new(1,0,0,Style.metrics.compact)
  clocks.AutomaticSize=Enum.AutomaticSize.Y;clocks.RichText=true;clocks.TextWrapped=true;clocks.ZIndex=bar.ZIndex
  Style.surface(clocks,Palette.Panel,Palette.Border,Style.metrics.controlRadius)
  Style.text(clocks,"Caption",Palette.TextPrimary);clocks.Parent=bar
 end
 if clocks then clocks.Text=control;clocks.Visible=control~="" end
 return height-30+(if control~="" then math.max(Style.metrics.compact,clocks.AbsoluteSize.Y) else 0)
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

local function objectiveText(goal,teamNames)
 local name=if goal.description and goal.description~="" then goal.description else goal.name
 local text=name..(if goal.subject then " • "..((teamNames and teamNames[goal.subject]) or goal.subject) else "").." • "..(if goal.locked then "Locked" else goal.status)
 if goal.goalKind=="ZoneOccupancy" then
  return text..string.format(" • %d/%d participants • %d/%d zones • %.1fs remaining",
   goal.present or 0,goal.requiredParticipants or 0,goal.occupied or 0,goal.requiredZones or 0,math.max(0,(goal.duration or 0)-goal.progress))
 elseif goal.goalKind=="ReachCheckpoints" then
  return text.." • "..goal.progress.." reached • "..(goal.completedSequences or 0).." completed"
   ..(if goal.nextCheckpoint then " • Next "..goal.nextCheckpoint else "")
 end
 return text.." ("..goal.progress..")"
end

local function raceText(lines,race,viewer,teamNames)
 if not race then return end
 table.insert(lines,if race.official then "Official race results" else "Provisional standings · "..math.ceil(race.remaining).."s left")
 for _,team in race.teams or {} do
  table.insert(lines,(if team.place then tostring(team.place)..". " else "")..((teamNames and teamNames[team.id]) or ("Team "..team.id))..
   (if team.adjusted then string.format(" · %.2fs",team.adjusted) else " · DNF"))
 end
 for _,row in race.rows do
  local own=not viewer or row.id==viewer
  local prefix=(if row.place then tostring(row.place)..". " else "")..row.id..(if row.team then " ("..row.team..")" else "").." · "..row.status
  if row.adjusted then prefix..=string.format(" · %.2fs",row.adjusted) end
  if row.reason then prefix..=" · "..row.reason end
  table.insert(lines,prefix)
  if race.official then
   for _,attempt in row.attempts or {} do
    local times={}
    for _,lap in attempt.laps or {} do table.insert(times,string.format("%.2fs",lap)) end
    table.insert(lines,string.format("  Attempt %d · %s · raw %s · adjusted %s · penalty %.2fs · %d checkpoints",attempt.attempt,attempt.status,
     if attempt.raw then string.format("%.2fs",attempt.raw) else "—",if attempt.adjusted then string.format("%.2fs",attempt.adjusted) else "—",attempt.penalty,attempt.checkpoints or 0))
    if #times>0 then table.insert(lines,"  Laps "..table.concat(times," / ")) end
   end
  elseif own then
   table.insert(lines,string.format("Lap %d/%d · Attempt %d/%d · %d checkpoints",row.lap,race.laps,row.attempt,race.attempts,row.checkpoints))
   if row.countdown then table.insert(lines,"Your start in "..math.ceil(row.countdown)) end
   if row.elapsed then table.insert(lines,string.format("%.2fs elapsed · %.2fs lap · %.2fs penalty",row.elapsed,row.lapElapsed,row.penalty)) end
   if row.bestLap then table.insert(lines,string.format("Best lap %.2fs",row.bestLap)) end
   if row.nextCheckpoint and row.status=="Racing" then table.insert(lines,"Next checkpoint · "..row.nextCheckpoint) end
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
 local race=match.race or (result and result.race)
 if race then
  raceText(lines,race,match.raceViewer,match.teamNames)
  for _,id in sorted(match.scores) do
   if match.scores[id]~=0 then table.insert(lines,((match.teamNames or {})[id] or id).." points   "..match.scores[id]) end
  end
 elseif match.teamNames and not match.individual then
  for _,id in sorted(match.scores) do table.insert(lines,(if id==match.viewerTeam then "YOUR TEAM · " else "")..Teams.name(match.teamNames,id).."   "..match.scores[id]) end
 else values(lines,match.scores,if match.individual then "Participant " else "Team ") end
 if not match.individual then
  for _,id in sorted(match.individualScores) do
   if match.individualScores[id]~=0 then table.insert(lines,"Your points   "..match.individualScores[id]) end
  end
 end
 for _,goal in match.goals or {} do
  if goal.goalKind~="DestructionPoints" then table.insert(lines,objectiveText(goal,match.teamNames)) end
 end
 for _,asset in match.assets or {} do
  table.insert(lines,asset.name.." • "..(if asset.destroyed then "Destroyed" else string.format("%g / %g HP",asset.health,asset.maximum)))
 end
 values(lines,presentation.stats,"")
 values(lines,presentation.status,"")
 if result then
  if result.cancelled then table.insert(lines,"Match cancelled")
  elseif result.success~=nil and not result.reason then table.insert(lines,if result.success then "Mission accomplished" else "Mission failed")
  elseif result.draw then table.insert(lines,"Draw")
  elseif result.winnerTeam then table.insert(lines,"Winning team   "..((match.teamNames and match.teamNames[result.winnerTeam]) or result.winnerTeam))
  elseif result.winnerParticipant then table.insert(lines,"Winner   "..result.winnerParticipant) end
  if result.reason then table.insert(lines,result.reason) end
  if result.duration then table.insert(lines,"Match duration   "..math.floor(result.duration).."s") end
  local reward=result.myReward
  if reward and reward.status=="Settled" then
   table.insert(lines,string.format("Credits earned   %d",reward.credits))
   table.insert(lines,string.format("Progression earned   %d XP",reward.xp))
   if reward.rank then table.insert(lines,"Promoted to "..reward.rank) end
   for _,class in reward.unlocked or {} do table.insert(lines,class.." class unlocked") end
  elseif reward then
   table.insert(lines,reward.reason or "Rewards pending")
  end
  values(lines,result.mode,"")
  for index,round in result.rounds or {} do values(lines,round,"Round "..index.." / ") end
 end
 return table.concat(lines,"\n")
end

function View.diagnostics(info)
 local lines={"Match "..info.id.." / "..info.state,"Snapshot "..info.snapshot,"Mode "..info.mode.id}
 values(lines,info.rules,"Rule ")
 raceText(lines,info.race,nil)
 for _,participant in info.participants do
  table.insert(lines,participant.id.." / "..participant.kind.." / "..(participant.team or "Individual").." / "..(participant.status or "Pending"))
 end
 for _,goal in info.goals or {} do table.insert(lines,objectiveText(goal)) end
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
-- The adornee exists only on this client and never participates in gameplay.
function View.updateRaceMarker(marker,match,parent)
 local target
 if match and match.state=="Active" and match.raceViewer and match.race then
  for _,row in match.race.rows do
   if row.id==match.raceViewer and row.status=="Racing" then target=row;break end
  end
 end
 if not target or not target.nextPosition or not parent then
  if marker then marker.gui.Enabled=false end
  return marker
 end
 if not marker then
  local anchor=Instance.new("Part")
  anchor.Name="ArenaRaceWaypoint";anchor.Anchored=true;anchor.CanCollide=false;anchor.CanQuery=false;anchor.CanTouch=false
  anchor.Transparency=1;anchor.Size=Vector3.new(1,1,1);anchor.Parent=workspace
  local gui=Instance.new("BillboardGui")
  gui.Name="ArenaNextCheckpoint";gui.Adornee=anchor;gui.AlwaysOnTop=true
  gui.Size=UDim2.fromOffset(160,25);gui.MaxDistance=350;gui.Parent=parent
  local label=Instance.new("TextLabel")
  label.Size=UDim2.fromScale(1,1);label.BackgroundColor3=Palette.Panel;label.BackgroundTransparency=.25
  Style.text(label,"Caption",Palette.TextPrimary);label.Parent=gui
  marker={anchor=anchor,gui=gui,label=label}
 end
 local point=target.nextPosition
 marker.anchor.Position=Vector3.new(point.x,point.y+6,point.z)
 marker.label.Text=target.nextCheckpoint
 marker.gui.Enabled=true
 return marker
end

-- Local viewport guidance. Rotation is measured against the camera's ground axes.
function View.updateDirection(arrow,parent,camera,position,target)
 if not position or not target then
  if arrow then arrow.gui.Enabled=false end
  return arrow
 end
 local delta=Vector3.new(target.x-position.X,0,target.z-position.Z)
 local right=camera.CFrame.RightVector
 right=Vector3.new(right.X,0,right.Z)
 if delta.Magnitude<1 or right.Magnitude<1e-6 then
  if arrow then arrow.gui.Enabled=false end
  return arrow
 end
 right=right.Unit
 local forward=Vector3.new(0,1,0):Cross(right)
 if not arrow then
  local anchor=Instance.new("Part")
  anchor.Name="ArenaObjectiveDirection";anchor.Anchored=true
  anchor.CanCollide=false;anchor.CanQuery=false;anchor.CanTouch=false;anchor.Transparency=1
  anchor.Parent=workspace
  local gui=Instance.new("BillboardGui")
  gui.Name="ArenaDirectionArrow";gui.Adornee=anchor;gui.AlwaysOnTop=true
  gui.Size=UDim2.fromOffset(Style.metrics.title,Style.metrics.title);gui.Parent=parent
  local label=Instance.new("TextLabel")
  label.BackgroundTransparency=1;label.Size=UDim2.fromScale(1,1);label.Text="↑"
  Style.text(label,"Heading1",Theme.semantic.Warning)
  label.TextStrokeTransparency=.25;label.Parent=gui
  arrow={anchor=anchor,gui=gui,label=label}
 end
 arrow.anchor.Position=position+Vector3.new(0,8,0)
 arrow.label.Rotation=math.deg(math.atan2(delta:Dot(right),delta:Dot(forward)))
 arrow.gui.Enabled=true
 return arrow
end

function View.destroyMarker(marker)
 if marker then marker.gui:Destroy();marker.anchor:Destroy() end
end

return View
