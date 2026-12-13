local Shapes=require(game.ReplicatedStorage.Shared.WorldShapes)

-- Authored world data. Symmetric cover and wide lanes leave clear deployment
-- space for both sides and allow tanks to flank the central checkpoint.
local id="iron_yard"
local world={
 schemaVersion=2,id=id,name="Iron Yard",description="A mirrored vehicle yard with central cover and two flanking lanes.",
 settings={width=192,depth=208,boundary=true,ground={material="Concrete",color={103,105,96}}},
 objects={},spawns={},gameplay={sourceIdentity=id,markers={}},
}
local function cover(id,name,x,z,width,depth,height)
 local shape=Shapes.draft("Rectangle",{{-width/2,-depth/2},{width/2,depth/2}},{91,96,78},height)
 table.insert(world.objects,{
  id=id,name=name,type=Shapes.id,asset=Shapes.asset,shape=shape,bounds={width,height,depth},
  position={x,height/2,z},rotation={0,0,0},scale=1,solid=true,destructible=false,hp=100,
 })
end
cover("center_cover","Central barricade",0,0,38,12,7)
for _,side in {-1,1} do
 local name=if side<0 then "west" else "east"
 cover(name.."_outer","Outer lane cover",side*65,0,13,30,6)
 cover(name.."_north","North barricade",side*34,-36,22,10,6)
 cover(name.."_south","South barricade",side*34,36,22,10,6)
end
for _,team in {"alpha","bravo"} do
 for lane,x in ipairs({-37,0,37}) do
  table.insert(world.gameplay.markers,{kind="TeamSpawn",id=team.."_"..lane,name=team.." "..lane,team=team,properties={},
   position={x,0,if team=="alpha" then 77 else -77},heading=if team=="alpha" then 0 else 180})
 end
end

return {
 authoringVersion=1,global=world,defaults={world={officialCatalog=true,privateCompetition=true}},
 games={{id="iron_yard_team_battle",name="Iron Yard Team Battle",category="Combat",
  definition={formats={"one_vs_one","two_vs_two","three_vs_three"},rules={duration=180,scoreLimit=5},
   description="Use the barricades for cover and flank through the outer lanes."}}},
}
