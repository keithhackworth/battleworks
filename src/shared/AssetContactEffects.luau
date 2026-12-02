local Data=require(script.Parent.ArenaData)
local Effects={}
Effects.options={
 damage={"None","Fixed","Impact","Continuous","Destroy"},
 unit={"Points","Percent"},frequency={"Contact","Periodic"},
 force={"None","Normal","Amplified"},scoreFrequency={"Contact","Attempt","Deployment","Cooldown"},
 visual={"None","Flash"},
}
Effects.defaults=table.freeze({damage="None",unit="Points",amount=10,frequency="Contact",interval=1,
 impactSpeed=8,force="Normal",knockback=16,checkpointReset=false,scoreFrequency="Contact",
 scoreCooldown=1,points=0,sound="",visual="None"})
local ranges={amount={0,100000},interval={.05,3600},impactSpeed={0,1000},knockback={0,100},scoreCooldown={.05,3600},points={0,10000}}

function Effects.validate(value)
 assert(type(value)=="table","Invalid Contact Effects")
 for key in value do
  assert(Effects.defaults[key]~=nil or key=="teams" or key=="scoreTeam","Unknown Contact Effects field: "..tostring(key))
 end
 local config=table.clone(Effects.defaults)
 for key,v in value do config[key]=v end
 for key,values in Effects.options do assert(table.find(values,config[key]),"Invalid contact "..key) end
 for key,range in ranges do
  local n=config[key]
  assert(type(n)=="number" and n>=range[1] and n<=range[2],"Invalid contact "..key)
 end
 assert(config.unit~="Percent" or config.amount<=100,"Contact percentage must be 0–100")
 assert(config.points%1==0 and (config.points==0 or Data.id(config.scoreTeam)),"Select a valid score team and whole points")
 assert(config.scoreTeam==nil or Data.id(config.scoreTeam),"Invalid score team")
 assert(type(config.checkpointReset)=="boolean","Invalid checkpoint reset setting")
 assert(type(config.sound)=="string" and #config.sound<=160 and (config.sound=="" or config.sound:match("^[%w][%w_-]*$")),"Invalid contact sound catalog key")
 if config.teams then Data.ids(config.teams,12) end
 return config
end

function Effects.blocks(object)
 return object.solid and not (object.contactEffects and object.contactEffects.force=="None")
end

function Effects.accepts(config,team)
 return not config.teams or #config.teams==0 or table.find(config.teams,team)~=nil
end

function Effects.damage(config,tracker,began,now,dt,speed,maxHealth)
 if config.damage=="None" then return 0 end
 local amount=if config.unit=="Percent" then maxHealth*config.amount/100 else config.amount
 if config.damage=="Continuous" then return amount*dt end
 local eligible=if config.frequency=="Contact" then began else now>=(tracker.nextDamage or 0)
 if not eligible then return 0 end
 if config.damage=="Impact" then
  if speed<=config.impactSpeed then return 0 end
  amount*=math.min(10,(speed-config.impactSpeed)/10)
 elseif config.damage=="Destroy" then amount=maxHealth end
 tracker.nextDamage=now+config.interval
 return amount
end

function Effects.score(config,tracker,began,attempt,life,now)
 if config.points==0 then return false end
 local cadence=config.scoreFrequency
 if cadence=="Contact" then return began end
 if cadence=="Attempt" then
  if not attempt or attempt<=(tracker.attempt or 0) then return false end
  tracker.attempt=attempt
 elseif cadence=="Deployment" then
  if tracker.life==life then return false end
  tracker.life=life
 else
  if now<(tracker.nextScore or 0) then return false end
  tracker.nextScore=now+config.scoreCooldown
 end
 return true
end

return Effects
