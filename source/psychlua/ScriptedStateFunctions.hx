package psychlua;

#if LUA_ALLOWED
import states.ScriptedState;
import substates.ScriptedSubState;

/**
 * Lua entry points for the scripted states and substates, so a mod can open its own screens
 * without the engine knowing about them.
 */
class ScriptedStateFunctions
{
	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;

		Lua_helper.add_callback(lua, "startScriptedState", function(name:String, ?args:Array<Dynamic> = null) {
			var started:Bool = ScriptedState.start(name, args);
			if (!started)
				FunkinLua.luaTrace('startScriptedState: no script found at scripts/states/$name.hx', false, false, FlxColor.RED);
			return started;
		});

		Lua_helper.add_callback(lua, "openScriptedSubstate", function(name:String, ?args:Array<Dynamic> = null) {
			var opened:Bool = ScriptedSubState.open(name, args);
			if (!opened)
				FunkinLua.luaTrace('openScriptedSubstate: no script found at scripts/substates/$name.hx', false, false, FlxColor.RED);
			return opened;
		});
	}
}
#end
