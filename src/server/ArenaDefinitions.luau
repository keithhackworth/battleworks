local Registry=require(script.Parent.ArenaRegistry)
local Deathmatch=require(script.Parent.TeamDeathmatch)
local Definitions={}

local function rule(label,kind,default,min,max)
 return {label=label,kind=kind,default=default,min=min,max=max,worldOverride=true,privateOverride=true}
end

function Definitions.new()
 local registry=Registry.new()
 registry:register("team_deathmatch",1,{
  goalHandlers={"DestructionPoints","DestroyEnemyTanks","ReachCheckpoints","ReachScore","DestroyTargets","ZoneEntryScoring"},defaultDestructionScoring=true,hostileTeamsOnly=true,
  formatLimits={perTeam=6,total=12},
  formats={one_vs_one={teams={alpha=1,bravo=1}},two_vs_two={teams={alpha=2,bravo=2}},three_vs_three={teams={alpha=3,bravo=3}}},
  requirements={markers={{kind="TeamSpawn",perTeam="teamCapacity",includeGroups=true}}},
  validateTeamSpawns=true,
  editorDefault={name="Team Deathmatch",description="Destroy opposing tanks",instructions="Score by destroying opposing tanks."},
  rules={
   weapons=rule("Weapons enabled","boolean",true),
   weaponDamage=rule("Weapon damage","boolean",true),
   contactDamage=rule("Environmental contact damage","boolean",true),
   collisionDamage=rule("Vehicle collision damage","boolean",false),
   respawn=rule("Respawning enabled","boolean",true),
   duration=rule("Match duration (seconds, 0 for no timer)","integer",300,0,1800),
   overtime=rule("Sudden-death overtime","boolean",true),
   overtimeLimit=rule("Overtime limit (seconds)","integer",60,1,600),
   environmentKills=rule("Environmental kill scoring","boolean",false),
   environmentPoints=rule("Environmental destruction points","integer",1,0,100),
   environmentLastAttacker=rule("Credit last attacker","boolean",false),
   environmentCreditWindow=rule("Last-attacker window","decimal",8,0,60),
   enemyScore=rule("Enemy destruction points","integer",1,1,100),
   scoreLimit=rule("Score limit (0 for none)","integer",0,0,1000),
   friendlyFire=rule("Friendly fire","boolean",false),
   friendlyPenalty=rule("Friendly destruction penalty","integer",1,0,100),
   respawnDelay=rule("Respawn delay (seconds)","decimal",3,0,60),
   spawnProtection=rule("Spawn protection (seconds)","decimal",3,0,30),
   manual=rule("Allow manual players","boolean",true),
   bunny=rule("Allow Bunny control","boolean",true),
   equipment={label="Allowed weapons",kind="enum",default="Any",values={"Any","CannonOnly","GatlingOnly"},worldOverride=true,privateOverride=true},
  },
 })
 registry:registerRuntime("team_deathmatch",1,Deathmatch)
 return registry
end
return Definitions
