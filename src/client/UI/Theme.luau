local Theme = {
	font = Enum.Font.GothamBold,
	background = Color3.fromRGB(25, 27, 23),
	panel = Color3.fromRGB(65, 66, 38),
	steel = Color3.fromRGB(163, 151, 132),
	ink = Color3.fromRGB(28, 25, 20),
	text = Color3.fromRGB(239, 233, 219),
	accent = Color3.fromRGB(247, 183, 79),
	dogTag = table.freeze({
		artwork = "dogtags",
		chain = "dogtags/chain2.png",
		connector = "dogtags/chain_connector2.png",
		hoverScale = 1.04,
		selectedScale = 1.09,
		engraving = Color3.fromRGB(32, 27, 21),
		engravingEdge = Color3.fromRGB(218, 201, 171),
		fallbackAspect = 8 / 3,
		menuWidthScale = 1.334,
	}),
	footlocker = table.freeze({ artwork = "footlockers/olive/panels" }),
	header = table.freeze({
		title = "BattleWorks",
		logo = "branding/logo3.png",
		logoEyelet = Vector2.new(0.951, 0.448),
		tagEyelet = Vector2.new(0.114, 0.50),
	}),
	metrics = table.freeze({
		referenceHeight = 800,
		navFraction = 0.28,
		navMax = 345,
		minTagHeight = 24,
		maxTagHeight = 104,
		rowGap = 1,
		headerHeight = 44,
		scrollbar = 4,
	}),
}

local function palette(values)
	for name, hex in values do values[name] = Color3.fromRGB(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16)) end
	return table.freeze(values)
end

Theme.palettes = table.freeze({
	Engineering = palette({
		Window="0C1726", Panel="132438", Card="1B3047", Input="091320", Border="34516D",
		ControlBorder="607C98", Hover="28445F", TextPrimary="F1F5F9", TextSecondary="A8BDD1",
		TextMuted="8298AE", PrimaryAction="F59E0B", OnPrimary="111827", Selection="0961AA",
		OnSelection="FFFFFF", DisabledSurface="263546", DisabledText="8298AE", Focus="93C5FD",
	}),
	Military = palette({
		Window="1C241B", Panel="283325", Card="35432E", Input="151D14", Border="687458",
		ControlBorder="859273", Hover="46573C", TextPrimary="F1F5E8", TextSecondary="B9C1A5",
		TextMuted="9BA68A", PrimaryAction="C9A45C", OnPrimary="111827", Selection="4B6138",
		OnSelection="FFFFFF", DisabledSurface="343C30", DisabledText="9BA68A", Focus="E5C984",
	}),
})

Theme.semantic = palette({
	Information="60A5FA", Success="4ADE80", Warning="FACC15", Danger="DC2626",
	DestructiveAction="B91C1C", PositiveAction="116832", OnDanger="FFFFFF", OnPositive="FFFFFF",
	Backdrop="080F19", Drivetrain="E56565", Turret="60A5FA", Weapon="FFA94D", Scanners="7BC96F",
})
Theme.backdropOpacity = .65

return table.freeze(Theme)
