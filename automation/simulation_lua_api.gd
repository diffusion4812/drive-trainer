class_name SimulationLuaAPI
extends RefCounted

const BOOTSTRAP := """
local read, write, catalog = ...
return {
	read = function(name)
		if type(name) ~= "string" then
			error("sim.read requires a diagnostic name", 2)
		end
		local result = read(name)
		if result.error ~= nil then error(result.error, 2) end
		return result.value
	end,
	write = function(address, value)
		if type(address) ~= "string" then
			error("sim.write requires a command address", 2)
		end
		local message = write(address, value)
		if message ~= "" then error(message, 2) end
	end,
	signals = function()
		local copy = {}
		for name, metadata in pairs(catalog) do
			copy[name] = {
				unit = metadata.unit,
				description = metadata.description,
				type = metadata.type,
			}
		end
		return copy
	end,
}
"""

static func install(lua: LuaState) -> Variant:
	var catalog: LuaTable = lua.do_string("return {}")
	var definitions := SimHub.get_diagnostic_catalog()
	for diagnostic: StringName in definitions:
		var metadata: Dictionary = definitions[diagnostic]
		if not metadata["automation_available"]:
			continue
		var entry: LuaTable = lua.do_string("return {}")
		entry["unit"] = metadata["unit"]
		entry["description"] = metadata["description"]
		entry["type"] = type_string(metadata["type"])
		catalog[String(diagnostic)] = entry
	var factory: Variant = lua.load_string(BOOTSTRAP)
	if factory is LuaError:
		return factory
	var api: Variant = factory.invoke(SimHub.read_automation_diagnostic, SimHub.write_command, catalog)
	if api is LuaError:
		return api
	lua.globals["sim"] = api
	return null
