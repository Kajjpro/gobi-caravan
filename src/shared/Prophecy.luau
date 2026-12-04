-- Shagai (anklebone) faces and prophecy text.
local Prophecy = {}

Prophecy.Faces = { "Horse", "Camel", "Sheep", "Goat" }

Prophecy.FaceNames = {
	Horse = "Horse",
	Camel = "Camel",
	Sheep = "Sheep",
	Goat = "Goat",
}

Prophecy.Results = {
	Horse = { Title = "Horse", Text = "The wind runs like a horse. Tomorrow night brings many storms." },
	Camel = { Title = "Camel", Text = "Guard your camels. The worm will hear their steps more easily." },
	Sheep = { Title = "Sheep", Text = "A bitter cold is coming. Save firewood and stay close together." },
	Goat = { Title = "Goat", Text = "The Almas is near. Never walk alone." },
	Vision = { Title = "Rare Vision", Text = "All four bones landed the same. You will see where the worm hunts." },
	Calm = { Title = "Calm", Text = "The bones are split. Tomorrow night may be quiet." },
}

-- What each prophecy changes about the next night
Prophecy.Effects = {
	Horse = { WindMult = 0.6 }, -- shorter calm = more storms
	Camel = { CamelNoiseMult = 2 },
	Sheep = { ColdMult = 1.3 },
	Goat = { AlmasEarly = true },
	Vision = { WormVision = true },
	Calm = {},
}

-- Turns 4 bone faces into a result
function Prophecy.resolve(faces)
	local counts = {}
	for _, f in ipairs(faces) do
		counts[f] = (counts[f] or 0) + 1
	end
	local best, bestCount, tie = nil, 0, false
	for _, f in ipairs(Prophecy.Faces) do
		local c = counts[f] or 0
		if c == 4 then
			return "Vision"
		end
		if c > bestCount then
			best, bestCount, tie = f, c, false
		elseif c == bestCount and c > 0 then
			tie = true
		end
	end
	if tie or not best then
		return "Calm"
	end
	return best
end

return Prophecy
