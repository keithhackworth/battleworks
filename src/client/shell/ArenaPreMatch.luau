local UI=script.Parent.Parent.UI
local Controls=require(UI.Components.Controls)
local Style=require(UI.InteractionStyle)
local Format=require(game.ReplicatedStorage.Shared.ArenaFormats)
local View={}

local touch=game:GetService("UserInputService").TouchEnabled
local function publicButton(parent,label,role,callback)
 return Controls.button(parent,label,role,callback,{size="Large",touch=touch})
end
local function mapCard(parent,map,action)
 local card=Controls.card(parent,map.worldName or map.name)
 if map.thumbnail and map.thumbnail~="" then
  Controls.create(card,"ImageLabel",{Name="PublishedThumbnail",Image="rbxassetid://"..map.thumbnail,
   Size=UDim2.new(1,0,0,Style.metrics.touch*2),ScaleType=Enum.ScaleType.Fit,BackgroundTransparency=1})
 end
 if map.modeName and map.modeName~=map.worldName then Controls.text(card,map.modeName,"Heading3") end
 local details={}
 if map.gameType then table.insert(details,map.gameType) end
 if map.category and map.category~="" and map.category~=map.gameType then table.insert(details,map.category) end
 if map.format then table.insert(details,Format.label(map.format)) end
 if #details>0 then Controls.text(card,table.concat(details," · "),"Caption","TextSecondary") end
 if map.highlights and #map.highlights>0 then
  Controls.text(card,table.concat(map.highlights," · "),"Caption")
 end
 if map.instructions and map.instructions~="" then
  local limit=utf8.offset(map.instructions,if action then 121 else 501)
  Controls.text(card,if limit then map.instructions:sub(1,limit-1).."…" else map.instructions,"Body")
 end
 if action then action(card) end
 return card
end
local function showRoster(parent,members,capacity,preparing)
 local card=Controls.card(parent,if preparing then "Player readiness" else "Players")
 for _,member in members do
  local suffix=if preparing then (if member.ready then " · Ready" else " · Preparing") else ""
  Controls.text(card,member.name..(if member.you then " (you)" else "")..suffix,"Body")
 end
 if capacity and capacity>#members then
  local open=capacity-#members
  Controls.text(card,open..(if open==1 then " position available" else " positions available"),"Caption","TextSecondary")
 end
end
function View.render(panel,public,tanks,actions)
 local countDisplay
 local entry,lobby=public.entry,public.lobby
 local phase=lobby and lobby.phase
 local stage=Controls.column(panel,Style.spacing.md)
 stage.Name="ArenaPreMatch"
 Controls.padding(stage,Style.spacing.xs,Style.spacing.xs)
 local heading=({Accept="Match found",VoteMode="Vote for a game",VoteWorld="Vote for a map",Prepare="Prepare your tank",
  SelectMode="Finding eligible maps",SelectWorld="Finding eligible maps",Pin="Confirming the selected map",
  Allocating="Launching match",Travel="Joining the battlefield"})[phase] or "Finding players"
 local countdown=if lobby then (if phase=="Accept" or phase=="VoteMode" or phase=="VoteWorld" or phase=="Prepare" then lobby.deadline else nil) else entry.fillDeadline
 if countdown then
  local _,number=Controls.countdown(stage,heading)
  countDisplay={label=number,deadline=countdown}
  number.Text=tostring(Controls.secondsUntil(countdown))
 else Controls.text(stage,heading,"Heading1") end
 local mode=lobby and (lobby.modeName or (lobby.selection and lobby.selection.modeName)) or entry.gameType or (if entry.format=="no_teams" then "Individual Matchmaking" else "Team Battle")
 Controls.text(stage,mode.." · "..Format.label(entry.format),"Heading2")
 if entry.notice then Controls.text(stage,entry.notice,"Body") end
 if not lobby then
  showRoster(stage,entry.members or {},entry.capacity,false)
  return countDisplay
 end
 if phase=="Accept" then
  if not lobby.accepted then publicButton(stage,"Accept Match","Primary",function() actions.request("Accept",{lobby=lobby.id}) end) end
  showRoster(stage,lobby.members,nil,false)
 elseif lobby.ballot then
  local ballot=lobby.ballot
  Controls.text(stage,ballot.voted.." of "..#lobby.members.." players responded","Caption","TextSecondary")
  local choices=Controls.column(stage)
  choices.Name="MapChoices"
  local layout=Controls.stack(choices,Style.spacing.sm)
  local cards={}
  for index,candidate in ballot.candidates do
   table.insert(cards,mapCard(choices,candidate,function(card)
    local votes=candidate.total
    Controls.text(card,votes..(if votes==1 then " vote" else " votes"),"Caption")
    publicButton(card,if ballot.selected==index then "Your vote" elseif phase=="VoteMode" then "Vote for this game" else "Vote for this map",
     if ballot.selected==index then "Selection" else "Primary",function()
      actions.request("Vote",{lobby=lobby.id,phase=phase,ballot=ballot.id,choice=index})
     end)
   end))
  end
  local function reflow()
   local width=choices.AbsoluteSize.X
   local columns=if width>=720 then math.max(1,math.min(#cards,3)) else 1
   layout.FillDirection=if columns>1 then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
   layout.Wraps=columns>1
   for _,card in cards do card.Size=UDim2.new(1/columns,-Style.spacing.sm*(columns-1)/columns,0,0) end
  end
  reflow()
  choices:GetPropertyChangedSignal("AbsoluteSize"):Connect(reflow)
  if phase=="VoteWorld" then
   publicButton(stage,if ballot.selected==0 then "Abstaining" else "Abstain From Vote",
    if ballot.selected==0 then "Selection" else "Secondary",function()
     actions.request("Vote",{lobby=lobby.id,phase=phase,ballot=ballot.id,choice=0})
    end)
  end
 elseif phase=="Prepare" and lobby.selection then
  mapCard(stage,lobby.selection)
  showRoster(stage,lobby.members,nil,true)
  local buttons=Controls.toolbar(stage)
  publicButton(buttons,"Configure Tank","Secondary",function() actions.configure(entry,lobby) end)
  publicButton(buttons,if lobby.ready then "Ready ✓" else "Ready","Primary",function()
   if not lobby.ready then actions.request("Ready",{lobby=lobby.id,tankId=entry.tankId}) end
  end)
  Controls.text(stage,"Selected tank · "..actions.tankName(entry.tankId),"Body")
  for _,tank in tanks or {} do
   if tank.kind=="Player" and tank.tankId~=entry.tankId then
    publicButton(stage,"Select "..tank.name,"Secondary",function()
     actions.request("SelectTank",{lobby=lobby.id,tankId=tank.tankId})
    end)
   end
  end
 elseif phase=="Travel" then
  publicButton(stage,"Retry Travel","Secondary",function() actions.request("Retry",{lobby=lobby.id}) end)
 end
 return countDisplay
end

return View
