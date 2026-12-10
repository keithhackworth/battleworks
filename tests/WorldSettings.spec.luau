local Settings=require("WorldSettings")
local Contacts=require("VehicleContacts")
local count=0
local function check(v,m)count+=1;assert(v,m)end
local v={width=120,depth=90,boundary=true,ground={material="Grass",color={100,112,86}},zones={},spawns={{tank="Boomer",position={-22,0,20},heading=90},{tank="Rattler",position={22,0,20},heading=270}}}
check(Settings.validate(v)==v,"settings retain authored dimensions and spawns")
local block=Contacts.box("tree",Vector3.new(-22,4,20),2,2,-4,4,0)
check(not pcall(function()Settings.checkSpawns(v,{block})end),"actual runtime collider rejects unsafe spawn even if source bounds were wrong")
local p,yaw=Settings.spawn(v,"Boomer",1,{})
check(p.X==-22 and p.Z==20 and yaw==-math.pi/2,"configured initial pose and compass heading")
local shifted=Settings.spawn(v,"Boomer",2,{})
check(shifted.Z~=p.Z,"additional local pairs have deterministic separate spawn rows")
local safe=Settings.spawn(v,"Boomer",1,{block})
check(safe.Z~=20,"reset finds safe adjacent position if an object blocks anchor")
local bad=table.clone(v);bad.width=24;check(not pcall(function()Settings.validate(bad)end),"invalid dimensions")
bad=table.clone(v);bad.boundary=false;check(not pcall(function()Settings.validate(bad)end),"unsupported open boundaries explicit")
bad=table.clone(v);bad.zones={{kind="Lava",x=0,z=0,rx=2,rz=2,speed=.5}};check(not pcall(function()Settings.validate(bad)end),"unknown behavior rejected")
local Markers=require("GameplayMarkers")
for _,kind in Markers.order do
 if kind=="LegacyStart" then continue end
 local marker=Markers.new(kind,"elevated",0,0)
 Markers.set(marker,"elevation",20)
 check(marker.properties.elevation==20,kind.." saves a fitted support height")
end
local Geometry=require("WorldObjectGeometry")
local deck=Contacts.box("deck",Vector3.new(0,19,0),22,12,-1,1,0)
deck.surface=Geometry.from({0,18,0},{0,0,0},{44,2,24},1)
local raised=table.clone(v)
raised.spawns={{id="start_1",slot=1,position={0,0,0},heading=0,elevation=20}}
check(Settings.validate(raised,true)==raised and pcall(Settings.checkSpawns,raised,{deck}),"all three numbered start positions fit on the platform")
check(Settings.spawn(raised,"Boomer",1,{deck}).Y==20,"numbered starts deploy at authored elevation")
check(not pcall(Settings.checkSpawns,raised,{}),"missing elevated support rejects deployment")
local sandbox=table.clone(v)
sandbox.spawns={}
local beneath=Settings.sandboxSpawn(sandbox,"Boomer",1,{deck})
check(beneath and beneath.Magnitude==0,"sandbox places a stock tank under an elevated deck without markers")
local raisedSandbox=Settings.sandboxSpawn(raised,"Boomer",1,{deck})
check(raisedSandbox and math.abs(raisedSandbox.Y-20)<.002,"sandbox uses a safe authored start even with just one marker")
sandbox.zones={{kind="Water",x=0,z=0,rx=8,rz=8,speed=.9}}
local dry=Settings.sandboxSpawn(sandbox,"Boomer",1,{})
check(dry and dry.Magnitude>=14 and #sandbox.spawns==0,"sandbox finds a dry temporary point and leaves starts empty")
print(string.format("World settings suite passed: %d assertions",count))
