-- Class identity belongs to the installed hull. Legacy starter IDs resolve to Bunny.
local Classes = {}
Classes.Order = table.freeze({"Bunny", "Raptor", "Rhino", "Mantis", "Scorpion"})
Classes.Tiers = table.freeze({Bunny="Bunny", Raptor="Dual", Rhino="Quad", Mantis="Hex", Scorpion="Octa"})
Classes.Chassis = table.freeze({Bunny="chassis.bunny", Raptor="chassis.raptor", Rhino="chassis.rhino", Mantis="chassis.mantis", Scorpion="chassis.scorpion"})
return table.freeze(Classes)
