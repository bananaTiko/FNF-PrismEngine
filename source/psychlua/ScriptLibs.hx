package psychlua;

import flixel.FlxG;
import flixel.FlxObject;

/**
 * Function packs copied from other engines' script APIs. A script turns a pack on by itself:
 *
 *   useLib('codename');  // HScript, Prism or Lua
 *
 * Nothing is added until that line runs, so a script that does not ask keeps the globals it had.
 * A pack never takes a name the engine already has: if the Lua API already has `screenCenter`,
 * the pack keeps the engine's version and the script keeps working.
 *
 * `hasLib(name)` says whether the pack is on, `getLibs()` lists the packs this script turned on,
 * and `listLibs()` returns every pack name the engine knows.
 */
class ScriptLibs
{
	public static var NAMES:Array<String> = ['codename', 'vslice'];

	public static var DESCRIPTIONS:Map<String, String> = [
		'codename' => 'Codename Engine helpers: switchState, resetState, openSubState, closeSubState, createInstance, screenCenter',
		'vslice' => 'V-Slice Conductor helpers: stepToTime, beatToTime, timeToStep, timeToBeat, getCurrentStep, getCurrentBeat, getSongPosition'
	];

	/** Lowercase pack name, or null when the engine has no pack with that name. */
	public static function normalize(name:String):String
	{
		if (name == null) return null;

		var key:String = name.trim().toLowerCase();
		return NAMES.contains(key) ? key : null;
	}

	/** `codename, vslice`, for error text. */
	public static function list():String
		return NAMES.join(', ');

	/** What a pack adds, for `listLibs` and the console. */
	public static function describe(name:String):String
	{
		var key:String = normalize(name);
		return key == null ? '' : DESCRIPTIONS.get(key);
	}

	#if HSCRIPT_ALLOWED
	/** Adds a pack to one HScript or Prism script. Returns false when the name is unknown. */
	public static function apply(script:HScript, name:String):Bool
	{
		var key:String = normalize(name);
		if (key == null || script == null) return false;

		for (entry in functions(key))
			script.defineGlobal(entry.name, entry.fn);

		return true;
	}
	#end

	#if LUA_ALLOWED
	/** Adds a pack to one Lua script, keeping any function of the same name it already had. */
	public static function applyLua(funk:FunkinLua, name:String):Bool
	{
		var key:String = normalize(name);
		if (key == null || funk == null || funk.lua == null) return false;

		for (entry in functions(key))
		{
			if (luaHasFunction(funk, entry.name)) continue;
			Lua_helper.add_callback(funk.lua, entry.name, entry.fn);
		}

		return true;
	}

	static function luaHasFunction(funk:FunkinLua, name:String):Bool
	{
		Lua.getglobal(funk.lua, name);
		var type:Int = Lua.type(funk.lua, -1);
		Lua.pop(funk.lua, 1);
		return type > Lua.LUA_TNIL;
	}
	#end

	/** Function named `name` of a pack, or null when the pack has no such function. */
	public static function get(name:String, functionName:String):Dynamic
	{
		for (entry in functions(normalize(name)))
			if (entry.name == functionName) return entry.fn;

		return null;
	}

	/** Every function of a pack, in the order it was written. */
	public static function functions(name:String):Array<{name:String, fn:Dynamic}>
	{
		return switch (normalize(name))
		{
			case 'codename': codename();
			case 'vslice': vslice();
			default: [];
		}
	}

	// --- Codename Engine: state control, substates and object creation ---
	static function codename():Array<{name:String, fn:Dynamic}>
	{
		return [
			//Codename's `switchState(new FreeplayState())`, spelled with the class name so a
			//script can stay text. Short names are matched under `states.` too.
			{name: 'switchState', fn: function(stateName:String):Bool {
				if (stateName == null || stateName.trim().length < 1) return false;

				var cl:Dynamic = resolveClass(stateName.trim());
				if (cl == null) return false;

				var made:Dynamic = Type.createInstance(cl, []);
				//Any class can be resolved by name; only an FlxState can be switched to.
				if(!Std.isOfType(made, flixel.FlxState)) return false;

				FlxG.switchState(made);
				return true;
			}},
			{name: 'resetState', fn: function():Void FlxG.resetState()},
			{name: 'openSubState', fn: function(subState:Dynamic):Bool {
				if (subState == null || FlxG.state == null) return false;

				FlxG.state.openSubState(cast subState);
				return true;
			}},
			{name: 'closeSubState', fn: function():Bool {
				if (FlxG.state == null) return false;

				FlxG.state.closeSubState();
				return true;
			}},
			//Codename's createInstance builds one object and returns it. The Lua API already has a
			//createInstance that saves into a variable, so Lua keeps that one and only HScript and
			//Prism get this.
			{name: 'createInstance', fn: function(className:String, ?args:Array<Dynamic>):Dynamic {
				if (className == null) return null;

				var cl:Dynamic = resolveClass(className.trim());
				if (cl == null) return null;

				return Type.createInstance(cl, args == null ? [] : args);
			}},
			{name: 'screenCenter', fn: function(target:Dynamic, ?pos:String = 'xy'):Bool {
				var obj:FlxObject = asObject(target);
				if (obj == null) return false;

				switch (StringTools.trim(pos == null ? 'xy' : pos).toLowerCase())
				{
					case 'x': obj.screenCenter(X);
					case 'y': obj.screenCenter(Y);
					default: obj.screenCenter(XY);
				}
				return true;
			}}
		];
	}

	// --- V-Slice: Conductor time helpers, in milliseconds like the rest of the Lua API ---
	static function vslice():Array<{name:String, fn:Dynamic}>
	{
		return [
			{name: 'stepToTime', fn: function(step:Float):Float return Conductor.stepCrochet * step},
			{name: 'beatToTime', fn: function(beat:Float):Float return Conductor.crochet * beat},
			{name: 'timeToStep', fn: function(time:Float):Float return Conductor.stepCrochet == 0 ? 0 : time / Conductor.stepCrochet},
			{name: 'timeToBeat', fn: function(time:Float):Float return Conductor.crochet == 0 ? 0 : time / Conductor.crochet},
			{name: 'getCurrentStep', fn: function():Float return Conductor.getStep(Conductor.songPosition)},
			{name: 'getCurrentBeat', fn: function():Float return Conductor.getBeat(Conductor.songPosition)},
			{name: 'getSongPosition', fn: function():Float return Conductor.songPosition}
		];
	}

	/** Class by full path, then by the short name under `states.` and `backend.`. */
	static function resolveClass(className:String):Dynamic
	{
		var cl:Dynamic = Type.resolveClass(className);
		if (cl != null) return cl;

		for (prefix in ['states.', 'backend.', 'objects.'])
		{
			cl = Type.resolveClass(prefix + className);
			if (cl != null) return cl;
		}
		return null;
	}

	/** Accepts the object itself or a Lua tag, so both languages can call `screenCenter`. */
	static function asObject(target:Dynamic):FlxObject
	{
		if (target == null) return null;

		if (Std.isOfType(target, String))
			target = LuaUtils.getObjectDirectly(cast target);

		return Std.isOfType(target, FlxObject) ? cast target : null;
	}
}
