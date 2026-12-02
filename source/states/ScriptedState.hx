package states;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
#end

/**
 * A whole screen run from a `.hx` script instead of a class, so a mod can ship its own
 * title / menu / gallery / credits state without an engine build.
 *
 * Launch it with `startScriptedState('myMenu')` from Lua (args optional). The file lives at
 * `scripts/states/myMenu.hx` in the current mod, then the shared folder. The script gets
 * `state` and may define `new`, `create`, `update`, `stepHit`, `beatHit`, `onFocus`,
 * `onFocusLost` and `destroy`; every callback is optional.
 */
class ScriptedState extends MusicBeatState
{
	public static var instance:ScriptedState;

	public var scriptPath:String = null;
	public var scriptArgs:Array<Dynamic> = null;

	#if HSCRIPT_ALLOWED
	public var script:HScript = null;
	#end

	public static function start(name:String, ?args:Array<Dynamic> = null):Bool
	{
		var path:String = findScript('states', name);
		if (path == null) return false;

		FlxG.switchState(new ScriptedState(path, args));
		return true;
	}

	/** Shared lookup for scripted states, substates and anything else that lives in scripts/. */
	public static function findScript(folder:String, name:String):String
	{
		var rel:String = 'scripts/$folder/$name.hx';

		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(rel);
		if (FileSystem.exists(modPath)) return modPath;
		#end

		var shared:String = Paths.getSharedPath(rel);
		if (FileSystem.exists(shared)) return shared;
		return null;
	}

	public function new(path:String, ?args:Array<Dynamic> = null)
	{
		super();

		scriptPath = path;
		scriptArgs = args;
		instance = this;

		#if HSCRIPT_ALLOWED
		try
		{
			script = new HScript(null, path, null, false);
		}
		catch (e:Dynamic)
		{
			FlxG.log.warn('Scripted state "$path" failed to load: $e');
			script = null;
		}
		#end
	}

	override function create()
	{
		super.create();

		#if HSCRIPT_ALLOWED
		if (script == null) return;

		script.set('state', this);
		callScript('new', scriptArgs == null ? [] : scriptArgs);
		callScript('create', []);
		#end
	}

	override function update(elapsed:Float)
	{
		callScript('update', [elapsed]);
		super.update(elapsed);
	}

	override function beatHit()
	{
		callScript('beatHit', []);
		super.beatHit();
	}

	override function stepHit()
	{
		callScript('stepHit', []);
		super.stepHit();
	}

	override function onFocus()
	{
		callScript('onFocus', []);
		super.onFocus();
	}

	override function onFocusLost()
	{
		callScript('onFocusLost', []);
		super.onFocusLost();
	}

	override function destroy()
	{
		#if HSCRIPT_ALLOWED
		if (script != null)
		{
			callScript('destroy', []);
			script.destroy();
			script = null;
		}
		#end
		super.destroy();
	}

	function callScript(func:String, args:Array<Dynamic>):Void
	{
		#if HSCRIPT_ALLOWED
		if (script == null) return;

		try
		{
			if (script.exists(func)) script.call(func, args);
		}
		catch (e:Dynamic)
		{
			FlxG.log.warn('Scripted state callback "$func" failed: $e');
		}
		#end
	}
}
