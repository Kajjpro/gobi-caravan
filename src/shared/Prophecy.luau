-- Шагайн тал, зөний текст.
local Prophecy = {}

Prophecy.Faces = { "Horse", "Camel", "Sheep", "Goat" }

Prophecy.FaceNames = {
	Horse = "Морь",
	Camel = "Тэмээ",
	Sheep = "Хонь",
	Goat = "Ямаа",
}

Prophecy.Results = {
	Horse = { Title = "Морь", Text = "Салхи хурдан морь шиг. Маргааш шөнө шуурга олон байна." },
	Camel = { Title = "Тэмээ", Text = "Тэмээгээ хамгаал. Хорхой тэмээний алхмыг илүү сонсоно." },
	Sheep = { Title = "Хонь", Text = "Хүйтэн хүчтэй. Түлээгээ хэмнэ, бие биедээ ойр бай." },
	Goat = { Title = "Ямаа", Text = "Алмас ойрхон. Хэзээ ч ганцаараа бүү яв." },
	Vision = { Title = "Ховор зөн", Text = "Дөрвөн шагай нэг өнгөөр буулаа. Хорхой хаана байгааг чи харах болно." },
	Calm = { Title = "Тайван", Text = "Шагай тэнцүү буулаа. Маргааш шөнө тайван байх болов уу." },
}

-- Зөн тус бүрийн дараагийн шөнийн нөлөө
Prophecy.Effects = {
	Horse = { WindMult = 0.6 }, -- тайван үе богиносно = шуурга олон
	Camel = { CamelNoiseMult = 2 },
	Sheep = { ColdMult = 1.3 },
	Goat = { AlmasEarly = true },
	Vision = { WormVision = true },
	Calm = {},
}

-- 4 шагайн тоогоор үр дүнг тодорхойлно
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
