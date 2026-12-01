local Goal={
 name="Zone entry scoring",
 defaultScope="Everyone",
 parameters={
  enteringTeam={kind="enum",label="Eligible entering team",default="AnyTeam",values={"AnyTeam","TeamA","TeamB"}},
  points={kind="integer",label="Points per entry",default=1,min=1,max=10000},
  recipient={kind="enum",label="Award points to",default="OpposingTeam",values={"EnteringTeam","OpposingTeam","TeamA","TeamB"}},
  repeatPolicy={kind="enum",label="Repeat policy",default="OnceMatch",values={"OnceMatch","OnceDeployment","Rearm"}},
  outsideTime={kind="decimal",label="Minimum seconds outside before rearming",default=0,min=0,max=300},
 },
 objectives={capabilities={"ScoringZone"},min=1,max=32},
 evaluate=function() end,
}

function Goal.event(ctx,goal,state,event)
 local details=event.details
 if event.kind~="ZoneEntered" or not details or details.goal~=goal.id or type(details.contact)~="number" or type(details.deployment)~="number" then return end
 local entrant
 for _,slot in ctx.config.participants do
  if slot.id==event.participant then entrant=slot;break end
 end
 if not entrant or not entrant.team then return end
 local teams=ctx.config.teamOrder
 if not teams then
  teams={}
  for id in ctx.config.teams do table.insert(teams,id) end
  table.sort(teams)
 end
 local params=goal.parameters
 local named={TeamA=teams[1],TeamB=teams[2]}
 if params.enteringTeam~="AnyTeam" and entrant.team~=named[params.enteringTeam] then return end
 local recipient=if params.recipient=="EnteringTeam" then entrant.team else named[params.recipient]
 if params.recipient=="OpposingTeam" then
  for _,id in teams do
   if id~=entrant.team and ctx.relationship(id,entrant.team)=="Hostile" then
    if recipient then return end
    recipient=id
   end
  end
 end
 if not recipient then return end
 state.credits=state.credits or {}
 local prior=state.credits[entrant.id]
 if prior and (params.repeatPolicy=="OnceMatch" or details.contact<=prior.contact
  or (params.repeatPolicy=="OnceDeployment" and prior.deployment==details.deployment)) then return end
 state.credits[entrant.id]={contact=details.contact,deployment=details.deployment}
 state.progress+=1
 ctx.score(recipient,params.points,goal.name)
end

return Goal
