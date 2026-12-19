local Diagnostics=require("PlaygroundDiagnostics")
local diagnostics=Diagnostics.new(5,0)
local first=diagnostics:newDetails()
first.objectiveSamples=1
first.staticIndexBuilds=1
diagnostics:addContactStats(first,{indexQueries=3,primitiveBoundsTested=15,indexQuerySeconds=.002})
first.tankPhysicsMaxSeconds=.01
diagnostics:recordDetails(1,first)
local second=diagnostics:newDetails()
second.objectiveSamples=3
second.dynamicIndexUpdates=4
diagnostics:addContactStats(second,{indexQueries=2,primitiveBoundsTested=12,indexQuerySeconds=.001})
second.tankPhysicsMaxSeconds=.02
diagnostics:recordDetails(1,second)
local bucket=diagnostics:bucket(1)
assert(bucket.details.objectiveSamples==4,"diagnostic counters aggregate within a reporting second")
assert(bucket.details.staticIndexBuilds==1 and bucket.details.dynamicIndexUpdates==4,
 "index maintenance counters aggregate with other diagnostics")
assert(bucket.details.indexQueries==5 and bucket.details.primitiveBoundsTested==27 and bucket.details.indexQuerySeconds==.003,
 "query counts and time aggregate across contact and support sources")
assert(bucket.details.tankPhysicsMaxSeconds==.02,"maximum per-tank time keeps the window peak")
diagnostics:reset(6)
local resetDetails=diagnostics:newDetails()
resetDetails.objectiveSamples=2
diagnostics:recordDetails(7,resetDetails)
assert(diagnostics:bucket(7).details.objectiveSamples==2,"reset reporting windows start with fresh counters")
local reporting=Diagnostics.new(5,0)
reporting:record(6,0,0,0,0,0,0)
reporting:recordDetails(6,reporting:newDetails())
reporting:report(7,{})
print("Playground diagnostics aggregation passed")
