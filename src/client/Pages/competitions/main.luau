local UI=script.Parent.Parent.Parent.UI
local Shell=script.Parent.Parent.Parent.shell
local Grounds=require(UI.TrainingGrounds)
local MatchView=require(Shell.ArenaMatchView)
local Format=require(game.ReplicatedStorage.Shared.ArenaFormats)
local LocalPlayer=game:GetService("Players").LocalPlayer

local function mount(context)
 local network=game.ReplicatedStorage:FindFirstChild("TankNetwork")
 local remote=network and network:FindFirstChild("PlayerWorlds")
 local panel=Instance.new("ScrollingFrame")
 panel.Size=UDim2.fromScale(1,1)
 panel.CanvasSize=UDim2.fromOffset(0,0)
 panel.AutomaticCanvasSize=Enum.AutomaticSize.Y
 panel.BackgroundColor3=Color3.fromRGB(26,32,21)
 panel.ScrollingDirection=Enum.ScrollingDirection.Y
 panel.Parent=context.content
 local layout=Instance.new("UIListLayout")
 layout.Padding=UDim.new(0,5);layout.Parent=panel
 local state,choices
 local playerGui=LocalPlayer:FindFirstChild("PlayerGui")
 local hud=Instance.new("ScreenGui")
 hud.Name="PrivateArenaHUD";hud.Enabled=false;hud.ResetOnSpawn=false;hud.Parent=playerGui
 context.scope:add(hud)
 local reading=Instance.new("TextLabel")
 reading.Size=UDim2.fromOffset(300,170);reading.Position=UDim2.new(1,-310,0,50)
 reading.TextWrapped=true;reading.TextColor3=Color3.fromRGB(240,229,199);reading.BackgroundColor3=Color3.fromRGB(31,40,25)
 reading.Parent=hud
 local active=true
 context.scope:add(function() active=false end)
 local function text(caption,kind)
  local control=Instance.new(kind or "TextLabel")
  control.Size=UDim2.new(1,-12,0,30)
  control.Text=caption;control.TextSize=16;control.Font=Enum.Font.RobotoCondensed
  control.TextXAlignment=Enum.TextXAlignment.Left;control.TextColor3=Color3.fromRGB(241,232,194)
  control.BackgroundColor3=Color3.fromRGB(56,66,42);control.BorderSizePixel=0
  control.Parent=panel
  return control
 end
 local status
 local function send(action,input)
  if not remote then return nil,"Private Arena is unavailable in this session." end
  local invoked,response=pcall(remote.InvokeServer,remote,"ArenaPrivate"..action,input)
  if not invoked or not response or not response.ok then return nil,if invoked and response then response.message else "Private Arena is unavailable." end
  return response
 end
 local draw,refresh
 local function act(action,payload)
  local response,reason=send(action,payload)
  if not active then return end
  if response then
   if response.invite then
    local invite=response.invite
    local ok,prompted=pcall(function()
     local social=game:GetService("SocialService")
     if not social:CanSendGameInviteAsync(LocalPlayer,invite.userId) then return false end
     local options=Instance.new("ExperienceInviteOptions")
     options.InviteUser=invite.userId
     options.LaunchData="bw-arena:"..invite.code
     social:PromptGameInvite(LocalPlayer,options)
     return true
    end)
    if not ok or not prompted then
     refresh()
     if status then status.Text="Roblox invitations are unavailable. Share the invitation code with that friend." end
     return
    end
   end
   if action=="Choices" then choices=response
   elseif action=="World" then choices=nil end
   refresh()
  elseif status then status.Text=reason end
 end
 local function button(label,callback)
  local control=text(label,"TextButton")
  control.Activated:Connect(callback)
  return control
 end
 draw=function()
  if not active then return end
  local position=panel.CanvasPosition
  for _,child in panel:GetChildren() do if child~=layout then child:Destroy() end end
  text("BATTLE ARENA  /  PRIVATE MATCHES")
  status=text(LocalPlayer:GetAttribute("ArenaTravelStatus") or "")
  local lobby=state.lobby
  if not lobby then
   if state.canResume then button("Reconnect to Match",function() act("Resume") end) end
   button("Create Private Match",function() act("Create") end)
   for _,invite in state.invited do
    button("Join "..invite.host.."'s private match",function() act("Join",{code=invite.code}) end)
   end
   local code=text("","TextBox")
   code.PlaceholderText="Invitation code";code.ClearTextOnFocus=false
   button("Join With Code",function() act("Join",{code=code.Text}) end)
   return
  end
  local host=lobby.host==LocalPlayer.UserId
  local hostName=tostring(lobby.host)
  for _,member in lobby.members do if member.userId==lobby.host then hostName=member.name end end
  text("Host  /  "..hostName)
  if lobby.world then text("World  /  "..(lobby.world.name or lobby.world.id)) end
  if lobby.mode then text(lobby.mode.name.."  /  "..Format.label(lobby.format)) end
  for id,value in lobby.rules do text((lobby.ruleLabels and lobby.ruleLabels[id] or id).."  /  "..tostring(value)) end
  local match=lobby.match
  if match and match.state~="Results" then
   text("Match  /  "..match.state)
   if lobby.travelPending then
    button("Retry Travel",function() act("Resume") end)
    if host then button("Cancel Match",function() act("Leave") end) end
    return
   end
   if match.state~="Waiting" then button("Enter Battlefield",function()
    Grounds.setReturnRoute("competitions")
    local ok,message=Grounds.enterPrivate()
    if not ok then status.Text=message or "Could not join the battlefield." end
   end) end
   if not lobby.remoteMatch then button("Leave Match",function() act("Leave") end) end
   return
  end
  if match then
   local results=text(MatchView.summary(match))
   results.TextWrapped=true;results.AutomaticSize=Enum.AutomaticSize.Y
   if lobby.remoteMatch then
    button("Return to Battle Arena",function() act("Return") end)
    return
   end
   button(if lobby.editor then "Return to World Editor" else "Return to Battle Arena",function()
    act("Leave");context.router:navigate(if lobby.editor then "world_editor" else "competitions")
   end)
  end
  local teams={}
  for team in lobby.shape and lobby.shape.teams or {} do table.insert(teams,team) end
  table.sort(teams)
  if lobby.shape then
   if lobby.shape.maxPlayers then text("Individual slots  /  "..#lobby.members.." of "..lobby.shape.maxPlayers)
   else
    for _,team in teams do
     local used=0
     for _,member in lobby.members do if member.team==team then used+=1 end end
     for _,bot in lobby.bots do if bot.team==team then used+=1 end end
     text(team.." slots  /  "..used.." of "..lobby.shape.teams[team])
    end
   end
  end
  for _,member in lobby.members do
   text(member.name.."  /  "..(member.team or "Individual").."  /  "..(member.tankName or "Choose tank")
    ..(if member.ready then "  /  Ready" else "  /  Preparing"))
   if host and #teams>1 then
    button("Change team for "..member.name,function()
     local index=table.find(teams,member.team) or 0
     act("Team",{userId=member.userId,team=teams[index%#teams+1]})
    end)
   end
  end
  if lobby.shape then
   for _,choice in state.tanks do
    if choice.kind=="Player" then button("Select "..choice.name,function() act("Tank",{id=choice.tankId}) end) end
   end
   button("Configure in Motor Pool",function() context.router:navigate("motor_pool") end)
   button("Confirm Readiness",function() act("Ready") end)
  end
  if host then
   button("Browse Worlds and Game Modes",function() act("Choices") end)
   if choices then
    for _,world in choices.worlds do
     button((world.name or world.id).."  /  "..world.kind,function()
      local response,reason=send("World",world)
      if response then act("Choices") else status.Text=reason end
     end)
    end
    for _,mode in choices.modes do
     for id,format in mode.formats do
      local label=mode.name.."  /  "..Format.label(id)
      if format.eligible then button(label,function() act("Format",{id=mode.id,version=mode.version,format=id}) end)
      else
       local issue=text(label.."  /  "..table.concat(format.issues,"; "))
       issue.TextWrapped=true;issue.AutomaticSize=Enum.AutomaticSize.Y
      end
     end
     if lobby.mode and lobby.mode.id==mode.id and lobby.mode.version==mode.version then
      for id,rule in mode.rules do
       local value=lobby.rules[id]
       if value==nil then value=lobby.shape.defaults[id] end
       local caption=rule.label or id
       if rule.kind=="boolean" or rule.kind=="enum" then
        button(caption.."  /  "..tostring(value),function()
         local rules=table.clone(lobby.rules)
         if rule.kind=="boolean" then rules[id]=not value else rules[id]=rule.values[(table.find(rule.values,value) or 0)%#rule.values+1] end
         act("Rules",{rules=rules})
        end)
       else
        text(caption)
        local box=text(tostring(value),"TextBox")
        box.ClearTextOnFocus=false
        box.FocusLost:Connect(function(enter)
         if not enter then return end
         local rules=table.clone(lobby.rules)
         rules[id]=if rule.kind=="integer" or rule.kind=="decimal" then tonumber(box.Text) else box.Text
         act("Rules",{rules=rules})
        end)
       end
      end
     end
    end
   end
   if state.crossServer then
    local friend=text("","TextBox")
    friend.PlaceholderText="Roblox friend’s UserId";friend.ClearTextOnFocus=false
    button("Invite Roblox Friend",function() act("Invite",{userId=tonumber(friend.Text)}) end)
   end
   for _,player in state.players do
    local pending
    for _,invite in lobby.invites do if invite.userId==player.userId then pending=invite;break end end
    if pending then
     text("Invited  /  "..player.name)
     local code=text(pending.code,"TextBox")
     code.TextEditable=false;code.ClearTextOnFocus=false
     button("Revoke invitation for "..player.name,function() act("Revoke",{userId=player.userId}) end)
    else button("Invite "..player.name,function() act("Invite",{userId=player.userId}) end) end
   end
   for _,invite in lobby.invites do
    local isLocal=false
    for _,player in state.players do if player.userId==invite.userId then isLocal=true;break end end
    if not isLocal then
     local code=text(invite.code,"TextBox")
     code.TextEditable=false;code.ClearTextOnFocus=false
     button("Revoke cross-server invitation",function() act("Revoke",{userId=invite.userId}) end)
    end
   end
   for _,bot in lobby.bots do text(bot.kind.."  /  "..bot.tankId.."  /  "..(bot.team or "Individual")) end
   if lobby.shape then
    local groups=if #teams==0 then {false} else teams
    for _,team in groups do
     for _,choice in state.tanks do
      if choice.kind~="Player" then
       button("Add "..choice.name..(if team then " to "..team else ""),function()
        local bots=table.clone(lobby.bots)
        table.insert(bots,{kind=choice.kind,tankId=choice.tankId,team=team or nil})
        act("Bots",{bots=bots})
       end)
      end
     end
    end
    if #lobby.bots>0 then button("Clear Bots",function() act("Bots",{bots={}}) end) end
    button(if match then "Start Rematch" else "Start Match",function() act("Start") end)
   end
  end
  button(if host then "Close Lobby" else "Leave Lobby",function() act("Leave");choices=nil end)
  panel.CanvasPosition=position
 end
 refresh=function()
  local response,message=send("State")
  if not active then return end
  if response then state=response;draw() else
   if not status then status=text(message or "Private Arena is unavailable.") else status.Text=message end
  end
 end
 refresh()
 context.scope:add(LocalPlayer:GetAttributeChangedSignal("ArenaTravelStatus"):Connect(function()
  if status then status.Text=LocalPlayer:GetAttribute("ArenaTravelStatus") or "" end
 end))
 if remote then
  task.spawn(function()
   while active do
    task.wait(2)
    if not active then break end
    local response=send("State")
    if response and active then
     local match=response.lobby and response.lobby.match
     hud.Enabled=match~=nil and match.state~="Results" and playerGui~=nil and playerGui:GetAttribute("BattleWorksGameplayActive")==true
     if hud.Enabled then reading.Text=MatchView.summary(match) end
     local http=game:GetService("HttpService")
     local function key(data)
      if not data then return "" end
      local lobby=data.lobby
      local match=lobby and lobby.match
      if match and match.state~="Results" then
       lobby=table.clone(lobby)
       lobby.match={state=match.state,id=match.id}
       data=table.clone(data);data.lobby=lobby
      end
      return http:JSONEncode(data)
     end
     if key(state)~=key(response) and not game:GetService("UserInputService"):GetFocusedTextBox() then state=response;draw() end
    end
   end
  end)
 end
end

return {layout="standard",arenaLobby=true,mount=mount,unmount=function() end}
