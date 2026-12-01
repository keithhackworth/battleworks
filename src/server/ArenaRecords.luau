local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Records={}
local metrics={HighestScore=true,FastestCompletion=true,LongestSurvival=true,MostObjectives=true}

function Records.normalize(value)
 if value==nil then return end
 Data.keys(value,{metric=true,personalBest=true,leaderboard=true})
 assert(metrics[value.metric] and type(value.personalBest)=="boolean" and type(value.leaderboard)=="boolean","Invalid competitive record configuration")
end

function Records.result(config,result)
 local settings=config.mode.competitiveRecords
 if not settings or not (settings.personalBest or settings.leaderboard) then return nil end
 local values
 if settings.metric=="HighestScore" then
  values={scores=result.scores,individualScores=result.individualScores}
 elseif type(result.performance)=="table" then
  local measured=result.performance[settings.metric]
  if type(measured)=="table" then
   values={}
   for id,value in measured do
    if Data.id(id) and Data.finite(value) and value>=0 then values[id]=value end
   end
   if next(values)==nil then values=nil end
  end
 end
 local official=config.officialRecords
 local eligible=config.classification=="Competitive" and not result.cancelled and official
  and official.unmodified==true and type(official.ruleset)=="string" and type(official.worldId)=="string"
  and type(config.modeVersion)=="string" and type(config.format)=="string" and values~=nil
 return {metric=settings.metric,eligible=eligible==true,personalBest=settings.personalBest,leaderboard=settings.leaderboard,
  identity=if eligible then {mode=config.mode.id,modeVersion=config.modeVersion,ruleset=official.ruleset,
   world=official.worldId,worldVersion=config.world.version,format=config.format,metric=settings.metric} else nil,
  values=values}
end
return Records
