local model = {}
model.categories = { "combat", "economy", "efficiency" }

function model.classify(definitions)
	local result = {}
	for id, def in pairs(definitions) do
		local cp = def.customParams or {}
		local economy = def.speed == 0 and not cp.israptor and not cp.paratrooper
			and ((def.energyMake >= 20 and (not def.energyUpkeep or def.energyUpkeep < 10))
				or def.extractsMetal > 0 or def.windGenerator > 0 or def.tidalGenerator > 0
				or cp.solar or (cp.energyconv_capacity and cp.energyconv_efficiency))
		local combat = #def.weapons > 0 and not (economy and def.extractsMetal > 0)
		result[id] = { cost = def.energyCost + 60 * def.metalCost,
			category = combat and "combat" or (economy and "economy" or nil) }
	end
	return result
end

function model.snapshot(teams, previous)
	local snapshot, totalKills, totalUsed, count = {}, 1, 1, 0
	local resourcesKnown = true
	for id, team in pairs(teams) do
		local divisor = math.max(1, team.players)
		local all = team.all / divisor
		snapshot[id] = { scores = { combat = team.combat / divisor, economy = team.economy / divisor },
			ranks = {}, trends = {}, leaders = {} }
		totalKills, count = totalKills + all, count + 1
		if team.used == nil or team.produced == nil then
			resourcesKnown = false
		else
			totalUsed = totalUsed + team.used
		end
	end
	for id, team in pairs(teams) do
		if resourcesKnown and totalKills > 7500 * count then
			snapshot[id].scores.efficiency = count * (team.all / math.max(1, team.players) / totalKills
				- team.produced / totalUsed)
		end
	end
	for _, category in ipairs(model.categories) do
		local order = {}
		for id, row in pairs(snapshot) do
			if row.scores[category] ~= nil then order[#order + 1] = id end
		end
		table.sort(order, function(a, b)
			local x, y = snapshot[a].scores[category], snapshot[b].scores[category]
			return x > y or (x == y and a < b)
		end)
		local first = order[1]
		if first and snapshot[first].scores[category] > 0
			and (not order[2] or snapshot[first].scores[category] > snapshot[order[2]].scores[category]) then
			snapshot[first].leaders[category] = true
		end
		local rank = 0
		for position, id in ipairs(order) do
			local row, score = snapshot[id], snapshot[id].scores[category]
			if position == 1 or score ~= snapshot[order[position - 1]].scores[category] then rank = position end
			row.ranks[category], row.trends[category] = rank, 0
			local old = previous and previous[id]
			-- Compare against the same opponent in both samples, including after an overtake.
			local rivalID = order[position == 1 and 2 or position - 1]
			local rival, oldRival = snapshot[rivalID], previous and previous[rivalID]
			if old and old.scores[category] ~= nil and rival and oldRival
				and oldRival.scores[category] ~= nil then
				local change = (score - old.scores[category])
					- (rival.scores[category] - oldRival.scores[category])
				local threshold = math.max(0.000001,
					math.max(math.abs(score), math.abs(rival.scores[category])) * 0.002)
				row.trends[category] = change > threshold and 1 or (change < -threshold and -1 or 0)
			end
		end
	end
	return snapshot
end

return model
