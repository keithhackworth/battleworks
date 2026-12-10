-- Enable only after the award schedule and qualification rules are approved.
-- Retain old versions for in-flight pinned matches.
return {
 activeVersion=1,
 recoverPending=false, -- Keep enabled after the first rewarded season, including during a payout pause.
 versions={
  [1]={
   enabled=false,
   activities={Public={},Private={},Training={}},
   ranks={{name="Recruit",xp=0}},
   classes={},
  },
 },
}
