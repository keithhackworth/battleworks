local Teams=require(script.Parent.ArenaTeams)
local Data=require(script.Parent.ArenaData)
local Catalog=require(script.Parent.ComponentCatalog)
local Starts=require(script.Parent.SpecificTankStart)
local ContactEffects=require(script.Parent.AssetContactEffects)
local Markers={}
Markers.raceRecoveryDistance=25
local team={label="Team ID",kind="id",default="alpha"}
local group={label="Spawn group",kind="id",optional=true}
local race={label="Race group",kind="id",default="main"}
local mode={label="Game mode ID",kind="id",optional=true}
local function number(label,default,min,max,integer)
 return {label=label,kind="number",default=default,min=min,max=max,integer=integer}
end

local zoneWidth=number("Zone width",24,1,2000)
local zoneHeight=number("Zone height",12,1,500)
local zoneDepth=number("Zone depth",24,1,2000)
local tiltX={label="Tilt X",kind="number",min=-360,max=360,optional=true}
local tiltZ={label="Tilt Z",kind="number",min=-360,max=360,optional=true}
local elevation={label="Support elevation (blank for terrain)",kind="number",min=-2000,max=2000,optional=true}

Markers.order={"LegacyStart","TeamSpawn","TeamSpawnGroup","IndividualSpawn","SpecificTankStart","RaceStart","RaceCheckpoint","RaceFinish","RaceRecovery","ObjectiveZone","ScoringZone","OccupancyZone","GroundLabel","ConfigurationZone"}
Markers.types={
 LegacyStart={label="Numbered start",placement="legacy"},
 TeamSpawn={label="Team spawn",placement="terrain",shape="spawn",color={83,186,247},fields={team=team,group=group,modeId=mode,elevation=elevation}},
 TeamSpawnGroup={label="Team spawn group",placement="terrain",shape="group",color={83,186,247},fields={team=team,group=group,modeId=mode,elevation=elevation,capacity=number("Spawn capacity",2,1,64,true),spacing=number("Spacing (studs)",16,1,100)}},
 IndividualSpawn={label="Individual spawn",placement="terrain",shape="spawn",color={126,219,207},fields={group=group,modeId=mode,elevation=elevation}},
 SpecificTankStart={label="Specific Tank Start",placement="terrain",shape="spawn",color={125,210,240},fields={modeId=mode,elevation=elevation,team={label="Team ID (optional)",kind="id",optional=true},tank={label="Tank configuration",kind="tank"}}},
 RaceStart={label="Race start",placement="terrain",shape="line",color={106,224,127},fields={group=race,modeId=mode,team={label="Starting team ID (blank for individual races)",kind="id",optional=true},elevation=elevation,width=number("Gate width",16,1,200),capacity={label="Starting positions",kind="number",default=1,min=1,max=64,integer=true,optional=true},spacing={label="Grid spacing (studs, blank for automatic)",kind="number",min=1,max=100,optional=true}}},
 RaceCheckpoint={label="Checkpoint",placement="terrain",shape="checkpoint",color={247,186,59},fields={group={label="Checkpoint sequence ID",kind="id",default="main"},modeId=mode,elevation=elevation,checkpointGroup={label="Equivalent checkpoint group (optional)",kind="id",optional=true},width=number("Checkpoint width",16,1,200),depth={label="Checkpoint depth",kind="number",default=4,min=1,max=200,optional=true},height={label="Checkpoint height",kind="number",default=12,min=1,max=200,optional=true},sequence=number("Checkpoint number",1,1,512,true)}},
 RaceFinish={label="Race finish",placement="terrain",shape="checkpoint",color={242,235,221},fields={group=race,modeId=mode,elevation=elevation,width=number("Gate width",16,1,200),depth={label="Gate depth",kind="number",min=1,max=200,optional=true},height={label="Gate height",kind="number",min=1,max=200,optional=true}}},
 RaceRecovery={label="Race recovery",placement="terrain",shape="spawn",color={239,175,104},
  fields={modeId=mode,elevation=elevation,checkpointId={label="Checkpoint instance ID",kind="id",optional=true}}},
 GroundLabel={label="Ground marker",placement="terrain",shape="groundLabel",color={111,116,73},fields={
  text={label="Marker text",kind="text",default=""},labelWidth=number("Marker width",12,1,200),labelDepth=number("Marker depth",8,1,200)}},
 ConfigurationZone={label="Training configuration zone",placement="terrain",shape="configuration",color={57,149,239},fields={
  zoneWidth=number("Zone width",22,4,200),zoneDepth=number("Zone depth",22,4,200)}},
 ScoringZone={label="Scoring zone",placement="terrain",shape="scoringZone",color={242,112,99},fields={
  modeId=mode,width=zoneWidth,depth=zoneDepth,height=zoneHeight,pitch=tiltX,roll=tiltZ,
  bottomOffset=number("Bottom offset from support",0,-1000,1000)}},
 OccupancyZone={label="Occupancy zone",placement="terrain",shape="scoringZone",color={113,217,184},fields={
  modeId=mode,width=zoneWidth,depth=zoneDepth,height=zoneHeight,pitch=tiltX,roll=tiltZ,
  bottomOffset=number("Bottom offset from support",0,-1000,1000)}},
 ObjectiveZone={label="Objective zone",placement="terrain",shape="zone",color={202,139,242},fields={group=group,modeId=mode,team={label="Team ID",kind="id",optional=true},radius=number("Legacy radius",12,1,100),pitch=tiltX,roll=tiltZ,
  width={label="Zone width",kind="number",min=1,max=2000,optional=true},
  height={label="Zone height",kind="number",min=1,max=500,optional=true},
  depth={label="Zone depth",kind="number",min=1,max=2000,optional=true}}},
}

for _,kind in {"ScoringZone","OccupancyZone","ObjectiveZone"} do
 local fields=Markers.types[kind].fields
 fields.verticalMode={label="Vertical positioning",kind="enum",values={"Absolute","TerrainRelative"},optional=true,default="Absolute"}
 if not fields.bottomOffset then fields.bottomOffset={label="Bottom offset from support",kind="number",min=-1000,max=1000,optional=true} end
end

for _,kind in Markers.order do
 local fields=Markers.types[kind].fields
 if fields then fields.elevation=elevation end
end

function Markers.teamColor(team)
 return Teams.color(team)
end

function Markers.spawnXZ(marker,index)
 local spacing=marker.properties and marker.properties.spacing or 0
 local offset=(index-((marker.capacity or 1)+1)/2)*spacing
 local heading=math.rad(marker.heading)
 return marker.position[1]+math.cos(heading)*offset,marker.position[3]+math.sin(heading)*offset
end

-- Use the supported chassis envelope so the grid stays the same with any roster.
local raceWidth,raceDepth=0,0
for _,component in Catalog do
 local hitbox=component.Properties.Hitbox
 if hitbox then
  raceWidth=math.max(raceWidth,component.Properties.CollisionWidth or component.Properties.Radius*2)
  raceDepth=math.max(raceDepth,component.Properties.CollisionLength or component.Properties.Radius*2)
 end
end

function Markers.raceLine(marker)
 local width=marker.properties.width
 local requested=marker.properties.spacing
 local spacing=math.max(raceWidth+1,requested or 0)
 local columns=math.max(1,1+math.floor((width-raceWidth)/spacing))
 if not requested and columns>1 then
  -- Fit the most lanes with clearance, then spread them out up to the preferred gap.
  spacing=math.min(raceWidth+6,(width-raceWidth)/(columns-1))
 end
 return columns,spacing,math.max(raceDepth+1,requested or (raceDepth+6))
end

function Markers.raceSlotXZ(marker,index)
 local columns,spacing,rowSpacing=Markers.raceLine(marker)
 local column=(index-1)%columns
 local row=math.floor((index-1)/columns)
 local across=(column-(columns-1)/2)*spacing
 local behind=row*rowSpacing
 local heading=math.rad(marker.heading)
 local sine,cosine=math.sin(heading),math.cos(heading)
 return marker.position[1]+cosine*across-sine*behind,marker.position[3]+sine*across+cosine*behind
end

function Markers.raceGrid(document,modeId,counts)
 local groups,grid={},{}
 for _,marker in Markers.list(document) do
  local group=marker.team or false
  if marker.kind=="RaceStart" and counts[group] and (not marker.modeId or marker.modeId==modeId) then
   groups[group]=groups[group] or {}
   table.insert(groups[group],marker)
  end
 end
 for group,markers in groups do
  table.sort(markers,function(a,b)return a.id<b.id end)
  local positions,columns={},{}
  local widest=1
  for i,marker in markers do
   columns[i]=Markers.raceLine(marker)
   widest=math.max(widest,columns[i])
  end
  grid[group]=positions
  local row=0
  while #positions<counts[group] do
   for column=1,widest do
    for i,marker in markers do
     if column<=columns[i] and #positions<counts[group] then
      table.insert(positions,{marker=marker,slot=row*columns[i]+column})
     end
    end
   end
   row+=1
  end
 end
 return grid
end

function Markers.raceRosterCounts(participants)
 local counts={}
 for _,slot in participants do
  local team=slot.team or false
  counts[team]=(counts[team] or 0)+1
 end
 return counts
end

function Markers.canMoveGateVertically(marker)
 return marker.kind=="RaceCheckpoint" or marker.kind=="RaceFinish"
end

function Markers.raceResizeField(marker,axis)
 if marker.kind=="RaceStart" then return if axis==1 then "width" else nil end
 if Markers.canMoveGateVertically(marker) then
  return ({"width","height","depth"})[axis]
 end
end

function Markers.checkpointSize(marker)
 local props=marker.properties
 return Vector3.new(props.width,props.height or 12,props.depth or 4)
end

function Markers.checkpointPose(marker,ground)
 local size=Markers.checkpointSize(marker)
 return CFrame.new(marker.position[1],ground+size.Y/2,marker.position[3])*CFrame.Angles(0,-math.rad(marker.heading),0)
end

Markers.zoneDimensions={"width","height","depth"}

function Markers.isArenaZone(marker)
 return marker and (marker.kind=="ScoringZone" or marker.kind=="OccupancyZone" or marker.kind=="ObjectiveZone")
end

function Markers.terrainRelative(marker)
 return Markers.isArenaZone(marker) and marker.properties.verticalMode=="TerrainRelative"
end

function Markers.scoringZoneSize(marker)
 local p=marker.properties
 local diameter=(p.radius or 12)*2
 return Vector3.new(p.width or diameter,p.height or 1,p.depth or diameter)
end

function Markers.zoneRotation(marker)
 return {marker.properties.pitch or 0,-marker.heading,marker.properties.roll or 0}
end

function Markers.scoringZoneCenter(marker,ground)
 return Vector3.new(marker.position[1],ground+(marker.properties.bottomOffset or 0)+Markers.scoringZoneSize(marker).Y/2,marker.position[3])
end

function Markers.list(document)
 return document.gameplay and document.gameplay.markers or {}
end

function Markers.objectives(document,modeId)
 local result={}
 for _,objective in (document.gameplay and document.gameplay.objectives or {}) do
  if not objective.modeId or objective.modeId==modeId then result[objective.id]=objective end
 end
 return result
end

function Markers.new(kind,id,x,z)
 local definition=assert(Markers.types[kind],"Unknown marker type")
 local marker={kind=kind,id=id,heading=0,position={x,0,z},properties={}}
 for key,field in assert(definition.fields,"Use legacy start placement") do
  if key=="team" or key=="group" or key=="modeId" or key=="capacity" then marker[key]=field.default
  else marker.properties[key]=if field.kind=="tank" then Starts.default() else field.default end
 end
 return marker
end

function Markers.get(marker,key)
 if key=="team" or key=="group" or key=="modeId" or key=="capacity" then return marker[key] end
 return marker.properties[key]
end

function Markers.set(marker,key,value)
 local field=assert(Markers.types[marker.kind].fields[key],"Unknown marker property")
 if field.kind=="tank" then Starts.validate(value);marker.properties[key]=value;return end
 if value=="" and field.optional then value=nil end
 if field.kind=="number" and value~=nil then
  value=assert(tonumber(value),"Invalid "..field.label)
 end
 assert((value==nil and field.optional) or (field.kind=="id" and Data.id(value))
  or (field.kind=="enum" and table.find(field.values,value)~=nil)
  or (field.kind=="text" and type(value)=="string" and #value<=120 and not value:find("%c"))
  or (field.kind=="number" and Data.finite(value) and value>=field.min and value<=field.max and (not field.integer or value%1==0)),
  "Invalid "..field.label)
 if key=="team" or key=="group" or key=="modeId" or key=="capacity" then marker[key]=value else marker.properties[key]=value end
end

function Markers.validate(document,ids)
 local gameplay=document.gameplay or {}
 Data.keys(gameplay,{markers=true,objectives=true,sourceIdentity=true,nextInstance=true})
 assert(gameplay.sourceIdentity==nil or Data.id(gameplay.sourceIdentity),"Invalid saved world identity")
 assert(gameplay.nextInstance==nil or (Data.finite(gameplay.nextInstance) and gameplay.nextInstance>=1 and gameplay.nextInstance<=1000000000 and gameplay.nextInstance%1==0),"Invalid instance sequence")
 Data.array(Markers.list(document),512)
 for _,marker in Markers.list(document) do
  Data.keys(marker,{kind=true,id=true,name=true,heading=true,position=true,properties=true,team=true,group=true,modeId=true,capacity=true,contactEffects=true})
  assert(Data.id(marker.id) and not ids[marker.id],"Invalid or duplicate marker ID")
  if marker.name~=nil then Data.text(marker.name,100,true) end
  ids[marker.id]=true
  if marker.contactEffects~=nil then
   assert(marker.kind=="ScoringZone","Contact Effects require a scoring zone")
   ContactEffects.validate(marker.contactEffects)
  end
  local fields=assert(Markers.types[marker.kind] and Markers.types[marker.kind].fields,"Unknown gameplay marker type")
  Data.array(marker.position,3)
  assert(#marker.position==3 and Data.finite(marker.position[1]) and (Markers.types[marker.kind].placement=="terrain" and marker.position[2]==0) and Data.finite(marker.position[3]),"Marker must be anchored to terrain")
  assert(math.abs(marker.position[1])<=document.settings.width/2 and math.abs(marker.position[3])<=document.settings.depth/2,"Marker is outside the world")
  assert(Data.finite(marker.heading),"Invalid marker heading")
  local known={}
  for key in fields do
   if key~="team" and key~="group" and key~="modeId" and key~="capacity" then known[key]=true end
   Markers.set(marker,key,Markers.get(marker,key))
  end
  Data.keys(marker.properties,known)
  for _,key in {"team","group","modeId","capacity"} do assert(marker[key]==nil or fields[key],"Property unavailable for marker type: "..key) end
 end
 Data.array(gameplay.objectives or {},512)
 local objects={}
 for _,object in document.objects do objects[object.id]=true end
 for _,objective in gameplay.objectives or {} do
  Data.keys(objective,{id=true,objectId=true,team=true,modeId=true,properties=true})
  assert(Data.id(objective.id) and not ids[objective.id] and objects[objective.objectId],"Invalid or duplicate asset objective")
  assert((objective.team==nil or Data.id(objective.team)) and (objective.modeId==nil or Data.id(objective.modeId)),"Invalid objective affiliation")
  assert(objective.properties==nil or type(objective.properties)=="table","Invalid objective properties")
  local count=0
  for key,value in objective.properties or {} do
   count+=1
   assert(count<=32 and Data.id(key) and (type(value)=="boolean" or Data.finite(value) or Data.reference(value)),"Invalid objective property")
  end
  ids[objective.id]=true
 end
end

function Markers.label(marker)
 local definition=Markers.types[marker.kind]
 local positions=if marker.kind=="RaceStart" then " / "..Markers.raceLine(marker).." across" else ""
 return (if marker.name then marker.name.." / " else "")..definition.label..(if marker.team then " / "..marker.team elseif marker.properties.sequence then " "..marker.properties.sequence else "")..positions
end
return Markers
