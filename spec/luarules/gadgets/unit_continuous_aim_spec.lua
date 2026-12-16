local SpecEnv = VFS.Include("spec/support/spec_env.lua")

describe("unit_continuous_aim", function()
	it("uses the weapon interval when present and keeps the unit interval for other weapons", function()
		local intervals = { 15, 15, 15 }
		local env = SpecEnv.new({
			gadget = {},
			gadgetHandler = {
				IsSyncedCode = function()
					return true
				end,
			},
			UnitDefs = {
				{
					customParams = { reaimtime = "4" },
					weapons = { { weaponDef = 1 }, { weaponDef = 2 }, { weaponDef = 2 } },
				},
			},
			WeaponDefs = {
				{ customParams = { reaimtime = "1" } },
				{ customParams = {} },
			},
			Spring = {
				SetUnitWeaponState = function(_, weaponNum, state, value)
					assert.equal("reaimTime", state)
					intervals[weaponNum] = value
				end,
			},
		})

		SpecEnv.include(env, "luarules/gadgets/unit_continuous_aim.lua")
		env.gadget:UnitCreated(1, 1, 0)

		assert.same({ 1, 4, 4 }, intervals)
	end)
end)
