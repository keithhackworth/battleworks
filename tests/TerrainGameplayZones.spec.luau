local Data=require("ArenaData")
local Markers=require("GameplayMarkers")
local H=require("WorldHeightfield")
local Zone=require("GameplayZoneGeometry")
local Checkpoints=require("ArenaCheckpoints")
local Zones=require("ArenaScoringZones")
local Definitions=require("ArenaDefinitions")
local Match=require("ArenaMatch")
local Sessions=require("ArenaTestSessions")
local Document=require("WorldEditorDocument")
local State=require("WorldEditorState")
local Authoring=require("WorldAuthoring")
local registry=Definitions.new()
local builtin=registry:editorModes()[1].mode
local runtime=registry:runtime(builtin.implementation,builtin.implementationVersion)

local doc=Document.editorFresh()
doc.id="terrain_zones";doc.name="Terrain Zones";doc.spawns={}
doc.settings.width=120;doc.settings.depth=120
local field=H.new(120,120)
doc.settings.terrain=field
for z=0,field.rows do for x=0,field.columns do
 field.heights[H.index(field,x,z)]=math.round((10+8*math.cos(x*math.pi/5)+3*math.sin(z*math.pi/4))*H.Unit)
end end
local settings=doc.settings
local marker=Markers.new("ScoringZone","valley",0,0)
Markers.set(marker,"verticalMode","TerrainRelative")
Markers.set(marker,"width",100);Markers.set(marker,"depth",90)
Markers.set(marker,"bottomOffset",-2);Markers.set(marker,"height",4)
marker.properties.elevation=150 -- fitted asset height must never influence a relative zone
marker.heading=17
marker.contactEffects={damage="Destroy",force="None"}
doc.gameplay.markers={marker}

-- A single marker spans the largest supported world.
do
 local whole=Data.copy(marker)
 whole.heading=0
 Markers.set(whole,"width",2000);Markers.set(whole,"depth",2000)
 local large={width=2000,depth=2000,terrain=H.new(2000,2000)}
 local full=Zone.volume(whole,large)
 assert(Zone.contains(full,Vector3.new(-999,0,-999)) and Zone.contains(full,Vector3.new(999,0,999)))
 assert(not pcall(Markers.set,whole,"width",2001))
end

local volume=Zone.volume(marker,settings)
local function at(x,z,height)
 return Vector3.new(x,H.sample(field,settings.width,settings.depth,x,z)+height,z)
end
for _,xz in {{-35,-10},{0,0},{25,15},{35,-15}} do
 local x,z=table.unpack(xz)
 assert(Zone.contains(volume,at(x,z,0)),"rolling surface must be continuously covered")
 assert(not Zone.contains(volume,at(x,z,15)),"an elevated bridge is outside the trigger")
 assert(not Zone.contains(volume,at(x,z,-4)))
 local fraction=Zone.entry(volume,at(x,z,60),at(x,z,-40))
 assert(fraction and math.abs(fraction-.58)<1e-6,"a fast fall cannot skip a thin relative zone")
end
assert(not Zone.contains(volume,at(59,59,0)),"rotated horizontal footprint is respected")
local above=Data.copy(marker);above.properties.bottomOffset=8
local aboveVolume=Zone.volume(above,settings)
assert(Zone.contains(aboveVolume,at(0,0,9)) and not Zone.contains(aboveVolume,at(0,0,0)),"positive terrain offsets raise the complete zone")
-- Long horizontal sweeps can cross a valley between two points above/below
-- the volume. The exact triangulation must find the intermediate crossing.
local narrow=Data.copy(marker)
narrow.properties.bottomOffset=0;narrow.properties.height=1
local narrowVolume=Zone.volume(narrow,settings)
local from,to=Vector3.new(-30,10,0),Vector3.new(30,10,0)
assert(Zone.entry(narrowVolume,from,to)~=nil)
local tilted=Data.copy(marker);tilted.properties.pitch=22;tilted.properties.roll=13
local tiltedVolume=Zone.volume(tilted,settings)
local flat=tiltedVolume.center+tiltedVolume.right*10+tiltedVolume.up*.5
assert(Zone.contains(tiltedVolume,Zone.warp(tiltedVolume,flat)))
local count=0
Zone.wire(tiltedVolume,function(a,b)
 count+=1
 assert(Zone.contains(tiltedVolume,a,1e-5) and Zone.contains(tiltedVolume,b,1e-5))
end)
assert(count>12 and count<1500,"bounded wire grid follows the runtime geometry")
local oldSignature=Zone.terrainSignature(volume)
field.heights[H.index(field,10,10)]+=16
assert(oldSignature~=Zone.terrainSignature(volume),"terrain changes invalidate the preview")

local absolute=Data.copy(marker);absolute.properties.verticalMode=nil;absolute.properties.elevation=150
local absoluteVolume=Zone.volume(absolute,settings)
assert(not Zone.contains(absoluteVolume,at(0,0,0)) and Zone.contains(absoluteVolume,Vector3.new(0,150,0)))
assert(not Checkpoints.overlap(volume,absoluteVolume))
absolute.properties.elevation=H.sample(field,120,120,0,0)
assert(Checkpoints.overlap(volume,Zone.volume(absolute,settings)),"mixed occupancy modes overlap at the real surface")

local catalog=Document.catalog({})
local saved=Document.export(doc,catalog)
assert(saved.gameplay.markers[1].properties.verticalMode=="TerrainRelative" and saved.gameplay.markers[1].contactEffects.damage=="Destroy")
local editor=State.new(saved)
editor:select("valley");editor:duplicate()
assert(#editor.document.gameplay.markers==2 and editor.document.gameplay.markers[2].contactEffects.damage=="Destroy")
assert(Document.export(editor.document,catalog).gameplay.markers[2].properties.verticalMode=="TerrainRelative")
editor:undo();assert(#editor.document.gameplay.markers==1)
editor:redo();assert(#editor.document.gameplay.markers==2)
local envelope={authoringVersion=1,global=saved,games={{id="game",name="Game",overrides={{id="valley",properties={
 {path="properties.bottomOffset",op="set",value=-5},{path="contactEffects.damage",op="set",value="Fixed"},
}}}}}}
local resolved=Authoring.resolve(Authoring.load(envelope),"game")
assert(resolved.gameplay.markers[1].properties.bottomOffset==-5 and resolved.gameplay.markers[1].contactEffects.damage=="Fixed")
assert(saved.gameplay.markers[1].properties.bottomOffset==-2 and saved.gameplay.markers[1].contactEffects.damage=="Destroy")
for _,invalid in {"Unknown",true,12} do
 local bad=Data.copy(saved);bad.gameplay.markers[1].properties.verticalMode=invalid
 assert(not pcall(Document.export,bad,catalog))
end
local bad=Data.copy(saved);bad.gameplay.markers[1].kind="OccupancyZone"
assert(not pcall(Document.export,bad,catalog),"only scoring zones accept Contact Effects")

local function make(document,scoreLimit,repeatPolicy,unbound)
 local mode=Data.copy(builtin)
 mode.rules.environmentKills=true;mode.rules.environmentPoints=1;mode.rules.scoreLimit=scoreLimit or 0;mode.rules.overtime=false
 mode.objectiveRequirements={{id="zone",name="Zone",capability="ScoringZone",cardinality="Many"}}
 mode.goals={{id="score",name="Score",description="",scope="Everyone",kind="ZoneEntryScoring",endsMatch=false,
  objectives={"zone"},parameters={points=1,recipient="OpposingTeam",repeatPolicy=repeatPolicy or "OnceDeployment"}}}
 local destruction={id="destruction",name="Destruction points",description="",scope="EachTeam",kind="DestructionPoints",endsMatch=false,objectives={},parameters={}}
 if unbound then mode.objectiveRequirements={};mode.goals={destruction}
 else table.insert(mode.goals,destruction) end
 mode=registry:normalize(mode)
 local match=Match.new({id="terrain_match",classification="EditorTest",world={version="v1",document=document},
  mode=mode,rules=mode.rules,teams={alpha=1,bravo=1},participants={
   {id="pilot",team="alpha",kind="Player",userId=1,tank={}},
   {id="other",team="bravo",kind="Player",userId=2,tank={}},
  },objectives=if unbound then {} else {zone={"valley"}}},runtime,{cleanup=function()end})
 assert(match:start() and match:step(3))
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 return match,sessions
end
local function tank(match,id,team,life)
 return {arenaMatchId=match.config.id,arenaParticipant=id,arenaTeam=team,arenaLife=life or 1,
  state={health=100,maxHealth=100,linearVelocity=Vector3.new(0,-100,0)}}
end
local function step(match,sessions,driver,from,to,time,recipient,expected)
 driver.state.motionStepStart=from;driver.state.position=to
 sessions:scoringZones(driver,from,to,time)
 local calls=0
 sessions:applyScoringZoneEffects(driver,{state=driver.state},time,1/60,function(_,asset,_,_,damage)
  calls+=1
  if recipient then assert(match.scores[recipient]==expected,"scoring completes before applying Contact Effects") end
  driver.state.health=math.max(0,driver.state.health-damage)
  if driver.state.health==0 then
   sessions:queueEvent(match.config.id,"TankDestroyed",driver.arenaParticipant,{life=driver.arenaLife,cause="Environment",source=asset.id,
    collapse={attacker=if driver.arenaTeam=="alpha" then "other" else "pilot",assetId="bridge"}})
  end
 end,true)
 return calls
end

do
 local match,sessions=make(saved,1)
 local alpha,bravo=tank(match,"pilot","alpha"),tank(match,"other","bravo")
 assert(step(match,sessions,alpha,at(-10,0,50),at(-10,0,-20),1,"bravo",1)==1)
 assert(alpha.state.health==0 and match.state=="Active")
 assert(step(match,sessions,bravo,at(10,0,50),at(10,0,-20),1,"alpha",1)==1)
 assert(bravo.state.health==0 and match.state=="Active")
 sessions:flushEvents()
 assert(match.scores.alpha==1 and match.scores.bravo==1,"environmental destruction cannot add a second point")
 assert(match.results and match.results.draw,"simultaneous scoring and destruction resolve in one batch")
end

do
 local match,sessions=make(saved)
 local driver=tank(match,"pilot","alpha")
 assert(step(match,sessions,driver,at(-20,0,30),at(20,0,30),1)==0)
 sessions:flushEvents()
 assert(match.scores.bravo==0 and driver.state.health==100)
 step(match,sessions,driver,at(20,0,30),at(20,0,-10),2,"bravo",1)
 sessions:flushEvents()
 assert(match.scores.bravo==1)
 step(match,sessions,driver,at(20,0,-10),at(20,0,-20),3)
 sessions:flushEvents()
 assert(match.scores.bravo==1)
 local respawn=tank(match,"pilot","alpha",2)
 assert(step(match,sessions,respawn,at(-20,0,30),at(20,0,30),4)==0)
 sessions:flushEvents()
 assert(match.scores.bravo==1)
 step(match,sessions,respawn,at(20,0,30),at(20,0,-10),5,"bravo",2)
 sessions:flushEvents()
 assert(match.scores.bravo==2,"a subsequent deployment may earn one new point")
end

do
 local continuous=Data.copy(saved)
 continuous.gameplay.markers[1].contactEffects={damage="Continuous",amount=3000,force="None"}
 local match,sessions=make(continuous)
 local driver=tank(match,"pilot","alpha")
 step(match,sessions,driver,at(0,0,10),at(0,0,0),1,"bravo",1)
 assert(driver.state.health==50)
 sessions:flushEvents()
 step(match,sessions,driver,at(0,0,0),at(0,0,0),2,"bravo",1)
 sessions:flushEvents()
 assert(driver.state.health==0 and match.scores.bravo==1,"continuous damage retains its ordinary cadence without duplicate environmental points")
end

do
 local filtered=Data.copy(saved)
 filtered.gameplay.markers[1].contactEffects.teams={"bravo"}
 local match,sessions=make(filtered)
 local driver=tank(match,"pilot","alpha")
 assert(step(match,sessions,driver,at(0,0,20),at(0,0,0),1)==0)
 sessions:flushEvents()
 assert(driver.state.health==100 and match.scores.bravo==1,"the Contact Effects team filter is independent of entry scoring")
end

do
 local match,sessions=make(saved,nil,nil,true)
 local driver=tank(match,"pilot","alpha")
 assert(step(match,sessions,driver,at(0,0,20),at(0,0,0),1)==1)
 sessions:flushEvents()
 assert(driver.state.health==0 and match.scores.bravo==1,"unbound scoring zone provides a generic kill-only hazard with normal environmental credit")
end

do
 local absoluteCombined=Data.copy(saved)
 absoluteCombined.gameplay.markers[1].properties.verticalMode="Absolute"
 local match,sessions=make(absoluteCombined)
 local driver=tank(match,"pilot","alpha")
 assert(step(match,sessions,driver,Vector3.new(0,165,0),Vector3.new(0,140,0),1,"bravo",1)==1)
 sessions:flushEvents()
 assert(driver.state.health==0 and match.scores.bravo==1,"absolute combined zones use the same score-before-damage and duplicate suppression")
end

do
 local legacy=Data.copy(saved)
 legacy.gameplay.markers[1].properties.verticalMode=nil
 legacy.gameplay.markers[1].contactEffects=nil
 local match,sessions=make(legacy)
 local driver=tank(match,"pilot","alpha")
 assert(step(match,sessions,driver,Vector3.new(0,160,0),Vector3.new(0,140,0),1)==0)
 sessions:flushEvents()
 assert(match.scores.bravo==1 and driver.state.health==100,"legacy absolute scoring remains unchanged")
end
print("Terrain-relative gameplay zones, swept entry, combined scoring/effects and persistence passed")
