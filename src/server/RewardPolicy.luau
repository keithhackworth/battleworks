-- All callers are trusted server gameplay producers.
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Classes=require(Shared.TankClasses)
local Settings=require(script.Parent.RewardConfiguration)
local Progression=require(script.Parent.PlayerProgression)
local Policy={}
local channels={Public=true,Private=true,Training=true}
local stats={matches=true,wins=true,losses=true,draws=true,completedObjectives=true,activeSeconds=true,
 uniqueOpponents=true,destructions=true,defeats=true,participation=true}
local triggers={completion=true,victory=true,defeat=true,draw=true,individualPoint=true,teamPoint=true,objective=true,opponent=true,performance=true}
local metrics={HighestScore=true,FastestCompletion=true,LongestSurvival=true,MostObjectives=true}

local function number(value)
 return Progression.amount(value)
end
local function requirements(rule)
 assert(type(rule)=="table" and number(rule.xp),"Configure a nonnegative XP requirement")
 for key,value in rule.stats or {} do assert(stats[key] and number(value),"Unknown progression statistic") end
 for _,key in rule.achievements or {} do assert(Data.id(key),"Invalid achievement requirement") end
end
function Policy.validate(config)
 assert(type(config.enabled)=="boolean" and type(config.activities)=="table","Invalid reward policy")
 assert(type(config.ranks)=="table" and #config.ranks>0 and config.ranks[1].name=="Recruit" and config.ranks[1].xp==0,"Recruit starts at zero XP")
 local previous,names=-1,{}
 for _,rank in config.ranks do
  requirements(rank)
  assert(type(rank.name)=="string" and #rank.name<=40 and not names[rank.name] and rank.xp>previous,"Order rank thresholds by XP")
  previous=rank.xp;names[rank.name]=true
 end
 for name,rule in config.classes do
  assert(name~="Bunny" and Classes.Chassis[name],"Unknown class threshold")
  requirements(rule)
  local earned=rule.xp>0 or #(rule.achievements or {})>0
  for _,threshold in rule.stats or {} do if threshold>0 then earned=true end end
  assert(earned,"Class unlocks require gameplay")
 end
 for channel,modes in config.activities do
  assert(channels[channel] and type(modes)=="table","Unknown reward activity")
  for mode,rule in modes do
   assert(Data.id(mode) and type(rule)=="table","Invalid reward mode")
   assert(number(rule.minimumSeconds) and rule.minimumSeconds>0 and number(rule.minimumActiveSeconds)
    and rule.minimumActiveSeconds>0 and number(rule.minimumHumans) and rule.minimumHumans>0
    and number(rule.minimumActions) and rule.minimumActions>0,"Configure duration, attendance and meaningful activity")
   assert(number(rule.creditCap) and number(rule.xpCap),"Configure payout caps")
   assert(rule.minimumOpponents==nil or number(rule.minimumOpponents),"Invalid opponent requirement")
   assert(rule.minimumInterval==nil or (number(rule.minimumInterval) and rule.minimumInterval<=30*24*60*60),"Invalid reward interval")
   assert(rule.cooldownGroup==nil or Data.id(rule.cooldownGroup),"Invalid cooldown group")
   assert(rule.disconnect==nil or rule.disconnect=="Present" or rule.disconnect=="Qualified","Invalid disconnect policy")
   for key,award in rule.awards or {} do
    assert(triggers[key] and number(award.credits) and number(award.xp),"Invalid award")
    if key=="individualPoint" or key=="teamPoint" or key=="objective" or key=="opponent" then
     assert(number(award.cap),"Configure a multiplier cap")
    end
   end
   if rule.awards and rule.awards.performance then
    local measure=rule.performance
    assert(measure and metrics[measure.metric] and number(measure.threshold),"Invalid performance qualification")
   end
   for _,key in rule.achievements or {} do assert(Data.id(key),"Invalid activity achievement") end
  end
 end
 return config
end

function Policy.version(version,settings)
 settings=settings or Settings
 return assert(settings.versions[version],"Pinned reward policy is unavailable")
end
function Policy.active(settings)
 settings=settings or Settings
 return Policy.version(settings.activeVersion,settings),settings.activeVersion
end
function Policy.pin(channel,mode,official,settings)
 local config,version=Policy.active(settings)
 if not channel then return {version=version,reason="Editor tests never award progression."} end
 if not Policy.validate(config).enabled then return {version=version,reason="Rewards are disabled."} end
 local rule=config.activities[channel] and config.activities[channel][mode]
 if not rule then return {version=version,reason="This activity does not award progression."} end
 if channel~="Training" and not official and not rule.allowUnofficial then
  return {version=version,reason="This match requires an eligible published game."}
 end
 return {version=version,channel=channel,mode=mode,enabled=true}
end

local function outcome(config,result,slot)
 if result.draw then return "draw" end
 if result.success~=nil then return if result.success then "victory" else "defeat" end
 if result.winnerParticipant or result.winnerTeam then
  return if result.winnerParticipant==slot.id or (slot.team and result.winnerTeam==slot.team) then "victory" else "defeat"
 end
 return "completion"
end
local function objectives(list,slot)
 local count=0
 for _,goal in list or {} do
  local applies=goal.kind=="Everyone"
   or (goal.kind=="Participant" and goal.subject==slot.id)
   or (goal.kind=="Team" and slot.team~=nil and goal.subject==slot.team)
  if goal.status=="Complete" and applies then count+=1 end
 end
 return count
end

function Policy.plan(config,result,activity,now,settings)
 local pin=config.rewardPolicy
 local plan={schemaVersion=1,id=config.id,version=pin.version,awards={},views={},issuedAt=now}
 local rules=pin.enabled and Policy.version(pin.version,settings)
 local rule=rules and rules.activities[pin.channel][pin.mode]
 local reason=pin.reason
 if rule and result.cancelled then reason="Cancelled matches do not award progression."
 elseif rule and (result.authoritativeDuration or 0)<rule.minimumSeconds then reason="The activity ended before the minimum duration."
 elseif rule then
  local humans=0
  for _,slot in config.participants do
   local evidence=activity[slot.id]
   if slot.userId and evidence and not evidence.abandoned and (evidence.connected or rule.disconnect=="Qualified") and evidence.active>=rule.minimumActiveSeconds
    and evidence.actions>=rule.minimumActions then humans+=1 end
  end
  if humans<rule.minimumHumans then reason="Too few players met the participation requirement." end
 end
 for _,slot in config.participants do
  if not slot.userId then continue end
  local key=tostring(slot.userId)
  local info=activity[slot.id]
  local excluded=reason
  if not excluded and rule then
   if not info or info.abandoned then excluded="Participant abandoned the match."
   elseif info.connected==false and rule.disconnect~="Qualified" then excluded="Participant was disconnected at completion."
   elseif info.active<rule.minimumActiveSeconds or info.actions<rule.minimumActions then excluded="Participation requirement not met."
   elseif info.opponents<(rule.minimumOpponents or 0) then excluded="Not enough distinct opponents." end
  end
  if excluded or not rule then plan.views[key]={status="Ineligible",reason=excluded or "This activity does not award progression."};continue end
  local ending=outcome(config,result,slot)
  local ownScore=if slot.team then (result.individualScores or {})[slot.id] else (result.scores or {})[slot.id]
  local teamScore=slot.team and (result.scores or {})[slot.team] or 0
  local goalCount=objectives(result.goals,slot)
  local awards=rule.awards or {}
  local credits,xp=0,0
  local function grant(trigger,units)
   local award=awards[trigger]
   if not award then return end
   local times=math.min(math.max(0,math.floor(units)),award.cap or 1)
   credits=math.min(rule.creditCap,credits+times*award.credits)
   xp=math.min(rule.xpCap,xp+times*award.xp)
  end
  grant("completion",1)
  if ending~="completion" then grant(ending,1) end
  grant("individualPoint",ownScore or 0);grant("teamPoint",teamScore)
  grant("objective",goalCount);grant("opponent",info.opponents)
  if rule.performance then
   local metric=rule.performance.metric
   local values=result.performance and result.performance[metric]
   local value=values and (values[slot.id] or (slot.team and values[slot.team]))
   if Data.finite(value) and (if metric=="FastestCompletion" then value<=rule.performance.threshold else value>=rule.performance.threshold) then
    grant("performance",1)
   end
  end
  plan.awards[key]={credits=credits,xp=xp,bucket=rule.cooldownGroup or (pin.channel.."/"..pin.mode),minimumInterval=rule.minimumInterval,
   achievements=rule.achievements,stats={matches=1,participation=info.actions,activeSeconds=math.floor(info.active),
    wins=if ending=="victory" then 1 else 0,losses=if ending=="defeat" then 1 else 0,draws=if ending=="draw" then 1 else 0,
    completedObjectives=goalCount,uniqueOpponents=info.opponents,destructions=info.destructions,defeats=info.defeats}}
  plan.views[key]={status="Pending"}
 end
 return plan
end

return Policy
