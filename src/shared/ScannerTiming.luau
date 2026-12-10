local Timing={}

function Timing.acquisition(sensor,power)
 if power<=0 then return nil end
 return sensor.Acquisition/power
end

function Timing.cooldownRemaining(sensor,last,time)
 return if last then math.max(0,last+sensor.Cooldown-time) else 0
end

return table.freeze(Timing)
