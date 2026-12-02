package substates;

import states.ScriptedState;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
#end

/**
 * A substate run from a `.hx` script, so a mod can open its own menu over the song (or any
 * state) without an engine build.
 *
 * Open it with `openScriptedSubstate('myMenu')` from Lua. The file lives at
 * `scripts/substates/myMenu.hx` in the current mod, then the shared folder, and may define
 * `new`, `create`, `update`, `stepHit`, `beatHit`, `onFocus`, `onFocusLost` and `destroy`.
 */
class ScriptedSubState extends MusicBeatSubstate
{
	public static var instance:ScriptedSubState;

	public var scriptPath:String = null;
	public var scriptArgs:Array<Dynamic> = null;

	#if HSCRIPT_ALLOWED
	public var script:HScript = null;
	#end

	public static function open(name:String, ?args:Array<Dynamic> = null):Bool
	{
		var path:String = ScriptedState.findScript('substates', name);
		if (path == null) return false;

		FlxG.state.openSubState(new ScriptedSubState(path, args));
		return true;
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
			FlxG.log.warn('Scripted substate "$path" failed to load: $e');
			script = null;
		}
		#end
	}

	override function create()
	{
		super.create();

		#if HSCRIPT_ALLOWED
		if (script == null) return;

		script.set('substate', this);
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
			FlxG.log.warn('Scripted substate callback "$func" failed: $e');
		}
		#end
	}
}
