local UI=script.Parent.Parent.UI
local Controls=require(UI.Components.Controls)
local Style=require(UI.InteractionStyle)
local Formats=require(game.ReplicatedStorage.Shared.ArenaFormats)
local S,M=Style.spacing,Style.metrics

local Landing={}

function Landing.mount(parent,actions)
 local touch=game:GetService("UserInputService").TouchEnabled
 local root=Controls.create(parent,"Frame",{Name="ArenaLanding",BackgroundTransparency=1})
 Style.setTheme(root,"Military")
 Controls.padding(root,S.lg,S.lg)
 Controls.stack(root,S.sm)
 local body=Controls.scroll(root)
 body.LayoutOrder=1
 body.Size=UDim2.fromScale(1,0)
 Controls.create(body,"UIFlexItem",{FlexMode=Enum.UIFlexMode.Fill})
 local bodyLayout=Controls.stack(body,S.md)
 bodyLayout.HorizontalAlignment=Enum.HorizontalAlignment.Center
 Controls.padding(body,S.xxs,S.xxs)
 local content=Controls.column(body,S.md)
 local bounds=Controls.create(content,"UISizeConstraint")
 local footer=Controls.column(root,S.xs)
 footer.LayoutOrder=2
 local view,selection
 local format="one_vs_one"
 local updates

 local function clear(container)
  for _,child in container:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
 end

 local function open(nextView)
  view=nextView
  bounds.MaxSize=Vector2.new(if nextView=="Home" then 1080 else 760,math.huge)
  clear(content)
  clear(footer)
  body.CanvasPosition=Vector2.zero
  updates=nil
 end

 local function button(parent,label,variant,callback,options)
  options=options or {}
  options.touch=touch
  return Controls.button(parent,label,variant,callback,options)
 end

 local function home(state)
  open("Home")
  local hero=Controls.panel(content)
  hero.Name="ArenaHero"
  Controls.text(hero,"BATTLE ARENA","Heading1")
  Controls.text(hero,"Compete online or invite friends to a private match.","Body","TextSecondary")

  local public,private=Controls.split(content,260,290,.58)
  local publicCard=Controls.panel(public,"PUBLIC MATCHMAKING")
  publicCard.Name="PublicMatchmakingCard"
  Controls.text(publicCard,"Queue for a match and vote on eligible games and worlds.","Body","TextSecondary")
  local formats=Controls.card(publicCard,"MATCH FORMATS")
  local row=Controls.create(formats,"Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,M.large)})
  local selectors={}
  for index,id in ipairs({"one_vs_one","two_vs_two","three_vs_three"}) do
   local select,_,paint=button(row,Formats.label(id),if format==id then "Selection" else "Secondary",function()
    format=id
    for key,update in selectors do update(if key==format then "Selection" else "Secondary") end
   end,{size="Large"})
   select.AutomaticSize=Enum.AutomaticSize.None
   select.Position=UDim2.new((index-1)/3,(index-1)*S.sm/3,0,0)
   select.Size=UDim2.new(1/3,-2*S.sm/3,1,0)
   selectors[id]=paint
  end
  local individuals,_,paint=button(formats,"No Teams",if format=="no_teams" then "Selection" else "Secondary",function()
   format="no_teams"
   for key,update in selectors do update(if key==format then "Selection" else "Secondary") end
  end,{size="Large"})
  individuals.AutomaticSize=Enum.AutomaticSize.None
  individuals.Size=UDim2.new(1,0,0,M.large)
  selectors.no_teams=paint
  local find=button(formats,"Find a Match","Primary",function() actions.browse(format) end,{size="Large"})
  find.AutomaticSize=Enum.AutomaticSize.None
  find.Size=UDim2.new(1,0,0,M.large)

  local privateCard=Controls.panel(private,"PRIVATE MATCHES")
  privateCard.Name="PrivateMatchesCard"
  Controls.text(privateCard,"Choose a game and invite friends, or join with a code.","Body","TextSecondary")
  local privateActions=Controls.toolbar(privateCard)
  button(privateActions,"Create Private Match","Primary",actions.catalog)
  button(privateActions,"No Teams Races","Secondary",actions.individual)
  local height=if touch then M.touch else M.field
  local joinWidth=140
  local inline=Controls.create(privateCard,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
  local code,field=Controls.field(inline,"Invitation code","",touch)
  field.Size=UDim2.new(1,-joinWidth-S.sm,0,0)
  local join,enableJoin=button(inline,"Join with Code","Secondary",function()
   actions.join(code.Text:match("^%s*(.-)%s*$"))
  end,{disabled=true})
  join.AutomaticSize=Enum.AutomaticSize.None
  join.AnchorPoint=Vector2.new(1,1)
  join.Position=UDim2.fromScale(1,1)
  join.Size=UDim2.fromOffset(joinWidth,height)
  code:GetPropertyChangedSignal("Text"):Connect(function() enableJoin(code.Text:find("%S")~=nil) end)

  local invitationPanel=Controls.card(privateCard)
  invitationPanel.Name="IncomingInvitations"
  local invitationHeading=Controls.text(invitationPanel,"INCOMING INVITATIONS","Heading3")
  local invites=Controls.column(invitationPanel,S.sm)
  local recovery=Controls.toolbar(footer)
  button(recovery,"Reconnect to Match","Secondary",actions.reconnect)
  local status=Controls.text(footer,"","Caption")
  local inviteList
  local function update(current)
   recovery.Visible=current.canResume==true
   local incoming=current.invited or {}
   if inviteList and #inviteList==#incoming then
    local changed=false
    for index,invite in incoming do
     local previous=inviteList[index]
     if invite.code~=previous.code or invite.host~=previous.host then changed=true;break end
    end
    if not changed then return status end
   end
   inviteList=incoming
   clear(invites)
   invitationHeading.Text=if #incoming>0 then ("INCOMING INVITATIONS (%d)"):format(#incoming) else "INCOMING INVITATIONS"
   if #incoming==0 then Controls.text(invites,"No pending invitations.","Caption","TextSecondary") end
   for _,invite in incoming do
    local row=Controls.card(invites)
    local name,action=Controls.split(row,100,112,.65)
    Controls.text(name,invite.host,"Body")
    local actionsRow=Controls.toolbar(action,true)
    button(actionsRow,"Join","Secondary",function() actions.join(invite.code) end)
   end
   return status
  end
  updates=update
  return update(state)
 end

 local preparationId,preparationStatus,waitingLabel,enableStart
 local function prepare(data)
  if view~="Prepare" or preparationId~=data.id then
   open("Prepare")
   preparationId=data.id
   local left,right=Controls.split(content,235,245,.49)
   local controls=Controls.panel(left,"YOUR ENTRY")
   local tools=Controls.toolbar(controls)
   button(tools,"Pick Tank","Secondary",actions.pick,{disabled=not data.id})
   button(tools,"Configure Tank","Secondary",actions.configure,{disabled=not data.id})
   local worlds=Controls.card(controls,"WORLD VOTING")
   Controls.text(worlds,"World choices appear after players accept a match, when the game offers a vote.","Body","TextSecondary")
   local start
   start,enableStart=button(controls,"Start Battle","Primary",actions.start,{size="Large",disabled=not data.id})
   start.AutomaticSize=Enum.AutomaticSize.None
   start.Size=UDim2.new(1,0,0,M.large)

   local tank=Controls.panel(right,"SELECTED TANK")
   if data.id then
    local stage=Controls.create(tank,"Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,140)})
    local details=Controls.text(tank,data.name,"Heading3")
    if actions.preview then actions.preview(stage,details,data.id) end
   else Controls.text(tank,"No owned tank available.","Body","TextSecondary") end
   local queue=Controls.card(right,"MATCHMAKING")
   waitingLabel=Controls.text(queue,"","Body")
   Controls.text(queue,"Public matches form from the queue. The map is chosen after players accept.","Caption","TextSecondary")
   preparationStatus=Controls.text(footer,"","Caption")
  end
  waitingLabel.Text=if data.waiting==nil then "Waiting player count unavailable"
   else ("%d waiting for %s"):format(data.waiting,data.format)
  enableStart(data.id~=nil and not data.joining)
  preparationStatus.Text=if data.joining then "Closing your previous session and joining matchmaking…" else data.notice or ""
  return preparationStatus
 end

 local function pickTank(tanks,current)
  open("PickTank")
  Controls.text(content,"Pick Tank","Heading2")
  for _,tank in tanks do
   Controls.selectionRow(content,tank.name,tank.tankId==current,function() actions.selectTank(tank.tankId) end)
  end
  return Controls.text(footer,"","Caption")
 end

 local function browse(result,selectedFormat)
  open("Browse")
  Controls.text(content,"Find a Match · "..Formats.label(selectedFormat),"Heading2")
  local status=Controls.text(footer,"","Caption")
  local toolbar=Controls.toolbar(footer)
  button(toolbar,"Back","Secondary",actions.back)
  button(toolbar,"Refresh","Secondary",function() actions.browse(selectedFormat) end)
  button(toolbar,"Any Game Type","Secondary",function() actions.public(selectedFormat) end)
  if not result or not result.groups or #result.groups==0 then
   status.Text="No eligible games are available for this format."
  end
  for _,group in result and result.groups or {} do
   local card=Controls.card(content)
   local rows=Controls.column(card,S.sm)
   local heading
   heading=button(card,group.name.." ▾","Secondary",function()
    rows.Visible=not rows.Visible
    heading.Text=group.name..(if rows.Visible then " ▾" else " ▸")
   end)
   rows.LayoutOrder=1
   rows.Visible=true
   for _,match in group.matches do
    local names={}
    for _,member in match.members do table.insert(names,member.name or "Player") end
    Controls.text(rows,string.format("%d/%d · %ds · %s",#names,match.capacity,match.remaining,table.concat(names,", ")),"Body")
   end
   button(rows,if #group.matches==0 then "Start Matchmaking" else "Join Matchmaking","Primary",function()
    actions.public(group.format,group.id,group.name)
   end)
  end
  return status
 end

 local function catalog(result)
  open("Catalog")
  local saved=result and result.saved
  Controls.text(content,if saved then "My Saved Worlds" elseif result and result.individualOnly then "No Teams Races" else "Choose a Game","Heading2")
  local filters=Controls.column(content,S.sm)
  local list=Controls.grid(content,190,182,4)
  local buttons={}
  local status=Controls.text(footer,"","Caption")
  local toolbar=Controls.toolbar(footer)
  button(toolbar,"Back","Secondary",if saved then actions.catalog else actions.back)
  local _,enable=button(toolbar,"Continue","Primary",function() actions.create(selection) end,{disabled=true})
  if result and result.developer then button(toolbar,"My Saved Worlds","Secondary",actions.saved) end
  if result and result.studioReview and #result.games==0 then
   button(toolbar,"Load Test Track Sprint","Secondary",actions.reviewRace)
  end
  selection=nil
  if not result or result.unavailable then
   status.Text=if saved then "Saved worlds are unavailable. Try again." else "The published game catalog is unavailable. Try again."
   button(toolbar,"Retry","Secondary",if saved then actions.saved elseif result and result.individualOnly then actions.individual else actions.catalog)
  elseif #result.games==0 then
   local message=if saved then "No saved worlds have a compatible private match format."
    elseif result.individualOnly then "No published races offer a No Teams format."
    else "No eligible games are published for private matches. You can still join with an invitation code."
   Controls.text(content,message,"Body","TextSecondary")
  end
  local cards,choices,seen={},{},{}
  for _,game in (result and result.games or {}) do
   local classification=game.gameType or (if game.individualFormat then "Race" else "Team Battle")
   if not seen[classification] then
    seen[classification]=true
    table.insert(choices,classification)
   end
   local card=Controls.card(list)
   table.insert(cards,{card=card,game=game,classification=classification})
   card.Size=UDim2.fromScale(1,1)
   card.AutomaticSize=Enum.AutomaticSize.None
   if game.thumbnail and tostring(game.thumbnail):match("^%d+$") then
    Controls.create(card,"ImageLabel",{Image="rbxassetid://"..game.thumbnail,BackgroundTransparency=1,
     ScaleType=Enum.ScaleType.Fit,Size=UDim2.new(1,0,0,55)})
   end
   Controls.text(card,if saved then game.worldName else game.name,"Heading3")
   Controls.text(card,if saved then game.name else game.worldName,"Caption","TextSecondary")
   local labels={}
   for _,id in game.formats do table.insert(labels,Formats.label(id)) end
   Controls.text(card,table.concat(labels," · "),"Caption","TextSecondary")
   local selectButton,_,paint=button(card,"Select","Secondary",function()
    selection=game
    for id,update in buttons do update(id==game.id) end
    status.Text=game.name.." selected"
    enable(true)
   end)
   buttons[game.id]=function(active)
    paint(if active then "Selection" else "Secondary")
    selectButton.Text=if active then "Selected" else "Select"
   end
  end
  if not saved and #choices>0 then
   table.sort(choices)
   local selectedType
   local randomButton,enableRandom=button(filters,"Random Game","Secondary",function()
    local eligible={}
    for _,item in cards do
     if item.classification==selectedType then table.insert(eligible,item.game) end
    end
    if #eligible>0 then actions.create(eligible[math.random(#eligible)]) end
   end,{disabled=true})
   table.insert(choices,1,"Choose a game type")
   Controls.dropdown(filters,"Game Type",choices,1,function(value)
    selectedType=if value==choices[1] then nil else value
    selection=nil
    status.Text=""
    enable(false)
    enableRandom(selectedType~=nil)
    for _,item in cards do
     item.card.Visible=item.classification==selectedType
     buttons[item.game.id](false)
    end
   end,touch)
   randomButton.LayoutOrder=1
   for _,item in cards do item.card.Visible=false end
  end
  return status
 end

 return {
  root=root, browse=browse, catalog=catalog, prepare=prepare, pickTank=pickTank,
  deactivate=function()
   view=nil
  end,
  home=function(state)
   if view=="Home" then return updates(state) end
   return home(state)
  end,
 }
end

return Landing
