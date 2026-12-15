local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local function loadLightning(options)
	options = options or {}
	local damage, origins = {}, {}
	local weapon = {
		id = 1,
		type = "LightningCannon",
		damages = { [0] = 300, [1] = 30 },
		customParams = { spark_forkdamage = "0.25", spark_maxunits = "5", spark_range = "125" },
	}
	weapon.customParams.spark_passthrough = options.passthrough ~= false
	local env = SpecEnv.new({
		gadget = {},
		gadgetHandler = {
			IsSyncedCode = function()
				return true
			end,
			RegisterProjectile = function() end,
			RegisterUnitPreDamagedWeapon = function() end,
		},
		GG = { UnitAttributes = { WeaponDamageFactors = { [99] = { [1] = options.factor or 1 } } } },
		WeaponDefNames = { thor = weapon, lightning_chain = { id = 2 } },
		WeaponDefs = { weapon },
		UnitDefs = {
			[1] = { radius = 10, armorType = 0, weapons = {} },
			[2] = { radius = 10, armorType = 1, weapons = {} },
		},
		Spring = {
			GetProjectilePosition = function()
				return 0, 20, 0
			end,
			GetProjectileVelocity = function()
				return options.length or 550, 0, 0
			end,
			TraceRayBetweenPositions = function(_, _, _, endX)
				assert.equal((options.length or 550) - 10, endX)
				local hits = {}
				for _, hit in ipairs(options.hits or { { 100, 1 }, { 200, 2 } }) do
					if hit[1] <= endX then
						hits[#hits + 1] = hit
					end
				end
				return hits
			end,
			GetUnitDefID = function(id)
				return id == 2 and 2 or 1
			end,
			GetUnitIsDead = function()
				return false
			end,
			GetUnitBlocking = function()
				return true, true, true
			end,
			GetUnitsInSphere = function(x)
				origins[#origins + 1] = x
				return { 1, 2, 3, 4, 5, 6, 7, 8 }
			end,
			GetUnitPosition = function(id)
				return id * 100, 20, 0, id * 100, 20, 0, id * 100, 20, 0
			end,
			GetGroundHeight = function()
				return 0
			end,
			SpawnCEG = function() end,
			SpawnProjectile = function() end,
			AddUnitDamage = function(id, amount, _, owner, weaponID)
				damage[#damage + 1] = { id = id, amount = amount, owner = owner, weapon = weaponID }
			end,
		},
	})
	SpecEnv.include(env, "luarules/gadgets/unit_lightning_splash_dmg.lua")
	env.gadget:Initialize()
	return env.gadget, damage, origins
end

describe("piercing lightning", function()
	it("damages each pierced unit once and forks only at the last hit", function()
		local gadget, damage, origins = loadLightning({ hits = { { 100, 1 }, { 100, 1 }, { 200, 2 } } })
		gadget:ProjectileCreated(10, 99, 1)
		assert.equal(2, #damage)
		assert.equal(300, damage[1].amount)
		assert.equal(30, damage[2].amount)
		gadget:ProjectileDestroyed(10)
		assert.equal(1, #origins)
		assert.equal(200, origins[1])
		assert.equal(7, #damage)
		for i = 3, #damage do
			assert.equal(i, damage[i].id)
			assert.equal(75, damage[i].amount)
			assert.equal(1, damage[i].weapon)
		end
		gadget:ProjectileDestroyed(10)
		assert.equal(7, #damage)
	end)

	it("scales both direct and fork damage with the attacker's damage modifier", function()
		local gadget, damage = loadLightning({ factor = 2 })
		gadget:ProjectileCreated(10, 99, 1)
		gadget:ProjectileDestroyed(10)
		assert.equal(600, damage[1].amount)
		assert.equal(60, damage[2].amount)
		assert.equal(150, damage[3].amount)
	end)

	it("does not pierce beyond the engine's terrain or shield endpoint", function()
		local gadget, damage, origins = loadLightning({ length = 160 })
		gadget:ProjectileCreated(10, 99, 1)
		assert.equal(1, #damage)
		assert.equal(1, damage[1].id)
		gadget:ProjectileDestroyed(10)
		assert.equal(100, origins[1])
	end)

	it("excludes the shooter from direct damage", function()
		local gadget, damage = loadLightning({ hits = { { 0, 99 }, { 100, 1 } } })
		gadget:ProjectileCreated(10, 99, 1)
		assert.equal(1, #damage)
		assert.equal(1, damage[1].id)
	end)

	it("keeps ordinary lightning's direct-hit exclusion and generic spark damage", function()
		local gadget, damage, origins = loadLightning({ passthrough = false })
		gadget:UnitPreDamaged(1, 1, 0, 300, false, 1, -1, 99)
		gadget:ProjectileCreated(11, 99, 1)
		assert.equal(0, #damage)
		gadget:ProjectileDestroyed(11)
		assert.equal(550, origins[1])
		assert.equal(2, damage[1].id)
		assert.equal(-7, damage[1].weapon)
	end)
end)
