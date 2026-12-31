# Parked: the baby sabertooth's looks (0.8.109)

Replaced by the snow leopard on 2026-12-31. The model is in the place: `ServerStorage.OldPetModels.BabySabertooth_1`. To bring it back, put this block in `PetLookConfig.Species` and the model in `ReplicatedStorage.PetModels`.

```lua
	-- Short, broad and heavy, with long fangs, a stump of a tail and stripes. It rears up and slams both paws down. The Legendary is a
	-- white tiger with fangs of ice; the Mythic has stripes and a great mane in the colours of the aurora.
	BabySabertooth = {
		Size = 0.92,
		Bones = MANED,
		SitTilt = 0.5,
		SitDrop = 0.165,
		TailUp = 0.05,
		TailSwing = 0.7,
		WalkStride = 2.1,
		RunStride = 5.6,
		Idles = { "Shake", "Sniff" },
		Looks = {
			-- Oat, no stripes yet.
			{ Coat = cat(fur(rgb(190, 176, 154), rgb(230, 224, 212), rgb(208, 198, 180), rgb(190, 176, 154), AMBER), rgb(232, 226, 208), rgb(150, 134, 112)) },
			-- Tan with brown stripes.
			{ Coat = cat(fur(rgb(200, 162, 112), rgb(238, 228, 208), rgb(218, 192, 152), rgb(200, 162, 112), AMBER), rgb(238, 230, 208), rgb(122, 88, 58)) },
			-- Gold with nearly black stripes.
			{ Coat = cat(fur(rgb(214, 164, 74), rgb(248, 238, 214), rgb(232, 200, 134), rgb(214, 164, 74), rgb(255, 204, 96)), rgb(244, 236, 212), rgb(48, 40, 38)) },
			-- White tiger.
			{
				Coat = cat(fur(rgb(232, 236, 240), rgb(250, 251, 252), rgb(240, 243, 246), rgb(232, 236, 240), rgb(120, 220, 255)), rgb(240, 244, 248), rgb(46, 52, 60), { rgb(196, 206, 216), rgb(226, 232, 238), rgb(248, 250, 252) }),
				EyesGlow = true,
				Mist = 0.4,
			},
			-- Dark as the winter night, with the aurora in its stripes, mane and tail.
			{
				Coat = cat(fur(rgb(62, 76, 80), rgb(96, 118, 120), rgb(50, 62, 66), rgb(62, 76, 80), rgb(150, 255, 210)), rgb(214, 240, 236), rgb(96, 240, 176), { rgb(24, 92, 98), rgb(42, 158, 142), rgb(140, 232, 190) }),
				EyesGlow = true,
				MarksGlow = true,
				Mist = 1,
				Light = true,
				Glow = rgb(130, 240, 196),
				Tails = { Count = 1, Fan = 0, Length = 1.05, Width = 0.95, Rise = -0.5, Colors = { rgb(28, 84, 90), rgb(46, 166, 148), rgb(156, 240, 200) } },
			},
		},
		Golden = {
			Coat = rgb(222, 180, 82),
			Face = rgb(222, 180, 82),
			Light = rgb(252, 242, 210),
			Leg = rgb(236, 206, 128),
			Fang = rgb(255, 246, 220),
			Mark = rgb(146, 100, 36),
			ManeA = rgb(176, 126, 44),
			ManeB = rgb(214, 168, 70),
			ManeC = rgb(248, 220, 140),
			Tail = rgb(214, 168, 70),
			Tip = rgb(252, 236, 186),
			Eye = rgb(255, 206, 116),
			Ice = rgb(236, 198, 116),
		},
	},
```
