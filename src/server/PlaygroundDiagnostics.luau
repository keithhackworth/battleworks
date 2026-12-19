-- Studio-only state and fixed-memory wall-clock timing buckets.
local Diagnostics = {}
Diagnostics.__index = Diagnostics
local phases = {"BW", "scan", "physics", "contacts", "projectiles", "tick"}
local detailFields = {
	"objectiveSamples", "objectiveZoneQueries", "objectiveZoneCandidates", "objectiveSamplingSeconds",
	"objectiveGoalEvaluations", "objectiveGoalStateWrites", "objectiveGoalStateChanges", "objectiveGoalSeconds",
	"scoringZoneEvaluations", "scoringZoneQueries", "scoringZoneEvents", "scoringZoneSeconds",
	"scoreUpdates", "scoreUpdateSeconds", "matchHistoryWrites", "matchSteps", "matchStepSeconds",
	"terrainSampleQueries", "terrainRaycasts", "spatialQueries", "candidateChecks", "candidateCandidates",
	"pairVisits", "vehiclePairVisits", "narrowTests", "boxSatTests", "faceEvaluations", "contacts",
	"candidateListRebuilds", "correctionRebuilds",
	"obstacleCacheBuilds", "obstacleCacheInvalidations", "movingPoseUpdates",
	"staticObstacleBodies", "worldObjectSupportQueries", "worldObjectGeometryChecks", "worldObjectGeometryCandidates",
	"tankPhysicsSteps", "tankPhysicsSeconds", "tankPhysicsMaxSeconds",
	"staticIndexBuilds", "staticIndexInvalidations", "dynamicIndexUpdates",
	"indexQueries", "indexNodesVisited", "objectBoundsTested", "primitiveBoundsTested",
	"indexCandidatesReturned", "indexMaintenanceSeconds", "indexQuerySeconds",
}

local function emptyDetails()
	local details={}
	for _,name in detailFields do details[name]=0 end
	return details
end

local contactDetailFields = {
	{"spatialQueries","spatialQueries"},
	{"candidateChecks","candidateChecks"},
	{"candidateCandidates","candidateCandidates"},
	{"pairVisits","pairVisits"},
	{"vehiclePairVisits","vehiclePairVisits"},
	{"narrowTests","narrowTests"},
	{"boxSatTests","boxSatTests"},
	{"faceEvaluations","faceEvaluations"},
	{"contacts","contacts"},
	{"rebuilds","candidateListRebuilds"},
	{"correctionRebuilds","correctionRebuilds"},
	{"obstacleCacheBuilds","obstacleCacheBuilds"},
	{"obstacleCacheInvalidations","obstacleCacheInvalidations"},
	{"movingPoseUpdates","movingPoseUpdates"},
	{"terrainSampleQueries","terrainSampleQueries"},
	{"worldObjectSupportQueries","worldObjectSupportQueries"},
	{"worldObjectGeometryChecks","worldObjectGeometryChecks"},
	{"worldObjectGeometryCandidates","worldObjectGeometryCandidates"},
	{"indexQueries","indexQueries"},
	{"indexNodesVisited","indexNodesVisited"},
	{"objectBoundsTested","objectBoundsTested"},
	{"primitiveBoundsTested","primitiveBoundsTested"},
	{"indexCandidatesReturned","indexCandidatesReturned"},
	{"indexQuerySeconds","indexQuerySeconds"},
}

function Diagnostics.new(window, now)
	local self = setmetatable({enabled=true, clock=0, window=window, buckets={}, scan=0}, Diagnostics)
	for i=1,window+1 do
		self.buckets[i]={count=0, second=-math.huge, total=table.create(#phases,0), peak=table.create(#phases,0),details=emptyDetails()}
	end
	self:reset(now)
	return self
end

function Diagnostics:newDetails()
	return emptyDetails()
end

function Diagnostics:addContactStats(details, stats)
	if not details or not stats then return end
	for _,fields in contactDetailFields do
		details[fields[2]]+=stats[fields[1]] or 0
	end
end

function Diagnostics:reset(now)
	for _,bucket in self.buckets do bucket.second=-math.huge end
	self.nextReport=math.floor(now)+self.window+1
end

function Diagnostics:bucket(now)
	local second=math.floor(now)
	local bucket=self.buckets[second%#self.buckets+1]
	if bucket.second~=second then
		bucket.second=second
		bucket.count=0
		bucket.callbacks=0;bucket.steps=0;bucket.maxSteps=0
		bucket.buffered=0;bucket.carry=0;bucket.clipped=0
		for i=1,#phases do bucket.total[i]=0; bucket.peak[i]=0 end
		for _,name in detailFields do bucket.details[name]=0 end
	end
	return bucket
end

function Diagnostics:record(now, bw, scan, physics, contacts, projectiles, tick)
	local bucket=self:bucket(now)
	bucket.count+=1
	for i=1,#phases do
		local duration=if i==1 then bw elseif i==2 then scan elseif i==3 then physics elseif i==4 then contacts elseif i==5 then projectiles else tick
		bucket.total[i]+=duration
		bucket.peak[i]=math.max(bucket.peak[i],duration)
	end
end

function Diagnostics:recordDetails(now, details)
	if not details then return end
	local bucket=self:bucket(now)
	for _,name in detailFields do
		if name=="tankPhysicsMaxSeconds" then
			bucket.details[name]=math.max(bucket.details[name],details[name] or 0)
		else
			bucket.details[name]+=details[name] or 0
		end
	end
end

function Diagnostics:heartbeat(now,steps,buffered,carry,clipped)
	local bucket=self:bucket(now)
	bucket.callbacks+=1;bucket.steps+=steps;bucket.maxSteps=math.max(bucket.maxSteps,steps)
	bucket.buffered=math.max(bucket.buffered,buffered);bucket.carry=math.max(bucket.carry,carry)
	bucket.clipped+=clipped
end

function Diagnostics:report(now, tanks)
	local second=math.floor(now)
	if second<self.nextReport then return end
	self.nextReport=second+math.max(1,math.floor(self.window/2))
	local count, total, peak=0,table.create(#phases,0),table.create(#phases,0)
	local details=emptyDetails()
	local callbacks,steps,maxSteps,buffered,carry,clipped=0,0,0,0,0,0
	for _,bucket in self.buckets do
		if bucket.second>=second-self.window and bucket.second<second then
			count+=bucket.count
			callbacks+=bucket.callbacks;steps+=bucket.steps;maxSteps=math.max(maxSteps,bucket.maxSteps)
			buffered=math.max(buffered,bucket.buffered);carry=math.max(carry,bucket.carry);clipped+=bucket.clipped
			for i=1,#phases do
				total[i]+=bucket.total[i]
				peak[i]=math.max(peak[i],bucket.peak[i])
			end
			for _,name in detailFields do
				if name=="tankPhysicsMaxSeconds" then
					details[name]=math.max(details[name],bucket.details[name])
				else
					details[name]+=bucket.details[name]
				end
			end
		end
	end
	if count==0 then return end
	local public,auto=0,0
	for _,tank in tanks do
		if tank.public then public+=1 end
		if tank.state.controlMode=="Auto" then auto+=1 end
	end
	local readings=table.create(#phases)
	for i,name in phases do
		readings[i]=string.format("%s %.3f/%.3f",name,1000*total[i]/count,1000*peak[i])
	end
	print(string.format("[BattleWorks perf] BW=%s public=%d auto=%d window=%ds ticks=%d | avg/max ms per tick | %s",
		if self.enabled then "ON" else "OFF",public,auto,self.window,count,table.concat(readings," | ")))
	print(string.format("[BattleWorks perf detail] avg/tick | occupancy samples=%.2f checks=%.2f hits=%.2f %.3fms; goal evals=%.2f writes=%.2f changes=%.2f %.3fms; entry zones=%.2f queries=%.2f events=%.2f %.3fms; scores=%.2f %.3fms history=%.2f; broadphase queries=%.2f scanned=%.2f candidates=%.2f pairs=%.2f vehicle-pairs=%.2f narrow=%.2f box-SAT=%.2f axes=%.2f contacts=%.2f rebuilds=%.2f corrections=%.2f; obstacle cache builds/invalidations=%.2f/%.2f moving poses=%.2f; world bodies=%.2f support queries=%.2f geometry checks/hits=%.2f/%.2f; terrain samples/raycasts=%.2f/%.2f; tank steps=%.2f %.3fms avg %.3fms max",
		details.objectiveSamples/count,details.objectiveZoneQueries/count,details.objectiveZoneCandidates/count,
		1000*details.objectiveSamplingSeconds/count,details.objectiveGoalEvaluations/count,
		details.objectiveGoalStateWrites/count,details.objectiveGoalStateChanges/count,1000*details.objectiveGoalSeconds/count,
		details.scoringZoneEvaluations/count,details.scoringZoneQueries/count,details.scoringZoneEvents/count,
		1000*details.scoringZoneSeconds/count,
		details.scoreUpdates/count,1000*details.scoreUpdateSeconds/count,details.matchHistoryWrites/count,
		details.spatialQueries/count,details.candidateChecks/count,details.candidateCandidates/count,
		details.pairVisits/count,details.vehiclePairVisits/count,details.narrowTests/count,details.boxSatTests/count,
		details.faceEvaluations/count,details.contacts/count,
		details.candidateListRebuilds/count,details.correctionRebuilds/count,
		details.obstacleCacheBuilds/count,details.obstacleCacheInvalidations/count,details.movingPoseUpdates/count,
		details.staticObstacleBodies/count,details.worldObjectSupportQueries/count,
		details.worldObjectGeometryChecks/count,details.worldObjectGeometryCandidates/count,
		details.terrainSampleQueries/count,details.terrainRaycasts/count,details.tankPhysicsSteps/count,
		1000*details.tankPhysicsSeconds/count,1000*details.tankPhysicsSeconds/math.max(1,details.tankPhysicsSteps),
		1000*details.tankPhysicsMaxSeconds))
	if details.indexQueries>0 or details.staticIndexBuilds>0 then
  print(string.format("[BattleWorks spatial index] window builds=%d static-invalidations=%d dynamic-updates=%d | avg/tick queries=%.2f nodes=%.2f objects=%.2f primitives=%.2f candidates=%.2f exact-support=%.2f maintenance=%.3fms query=%.3fms",
   details.staticIndexBuilds,details.staticIndexInvalidations,details.dynamicIndexUpdates,
   details.indexQueries/count,details.indexNodesVisited/count,details.objectBoundsTested/count,details.primitiveBoundsTested/count,
   details.indexCandidatesReturned/count,details.worldObjectGeometryChecks/count,
   1000*details.indexMaintenanceSeconds/count,1000*details.indexQuerySeconds/count))
 end
	local matchSteps=details.matchSteps/count
	if matchSteps>0 then
		print(string.format("[BattleWorks match detail] avg/tick | match steps=%.2f %.3fms",
			matchSteps,1000*details.matchStepSeconds/count))
	end
	if callbacks>0 then
		print(string.format("[BattleWorks accumulator] %.1f Hz | steps/callback avg %.2f max %d | max buffered %.2f ms | max carry %.2f ms | elapsed clipped %.2f ms",
			callbacks/self.window,steps/callbacks,maxSteps,1000*buffered,1000*carry,1000*clipped))
	end
end

return Diagnostics
