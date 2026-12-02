package debug;

import flixel.FlxG;
import flixel.util.FlxColor;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
#end

/**
 * One place for Lua/HScript errors to land.
 *
 * Every report goes into `ScriptErrorOverlay` (which folds repeats and expires on its own) and
 * into the F1 script console log. A native popup is shown at most once per distinct error, so a
 * script failing every frame cannot bury the game in dialogs.
 *
 * HScript errors already funnel through `Iris.error`, which `Main` replaces with its own console
 * printer. `installIrisHook` wraps whatever is installed there instead of replacing it.
 */
class ScriptErrorHandler
{
	static inline var MAX_TRACKED:Int = 256;

	static var seen:Map<String, Int> = [];
	static var seenCount:Int = 0;
	static var initialized:Bool = false;

	public static function init():Void
	{
		if (initialized) return;
		initialized = true;

		//The strip is about the song/menu that just ended, so clear it, but keep `seen` so a
		//script that breaks on every song does not pop a dialog on every song.
		FlxG.signals.preStateSwitch.add(function() ScriptErrorOverlay.clear());
	}

	public static function report(title:String, message:String, popup:Bool = false):Void
	{
		init();
		installIrisHook();

		if (title == null) title = 'Script error';
		if (message == null) message = 'unknown error';

		var key:String = '$title|$message';
		var first:Bool = !seen.exists(key);
		if (first && seenCount >= MAX_TRACKED)
		{
			seen.clear();
			seenCount = 0;
		}

		var count:Int = first ? 1 : seen.get(key) + 1;
		if (first) seenCount++;
		seen.set(key, count);

		var line:String = '$title: $message';
		ScriptErrorOverlay.push(line);

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (PlayState.instance != null)
		{
			var log = states.PlayState.instance.scriptLog;
			log.push({text: line, color: FlxColor.RED});
			if (log.length > 100) log.shift();
		}
		#end

		if (!first) return;

		trace(line);

		if (popup)
		{
			#if windows
			lime.app.Application.current.window.alert(message, title);
			#else
			FlxG.log.warn(line);
			#end
		}
	}

	/** Routes `Iris.error` through this handler, keeping whatever Main installed underneath. */
	public static function installIrisHook():Bool
	{
		#if HSCRIPT_ALLOWED
		if (irisHooked) return true;
		irisHooked = true;

		var previous:Dynamic = Iris.error;
		Iris.error = function(x:Dynamic, ?pos:haxe.PosInfos)
		{
			var file:String = pos != null ? pos.fileName : 'script';
			report('HScript error', '$file: $x');
			if (previous != null) Reflect.callMethod(null, previous, [x, pos]);
		};
		#end

		return true;
	}

	#if HSCRIPT_ALLOWED
	static var irisHooked:Bool = false;
	#end

	/** Forgets every tracked error and clears the strip. */
	public static function reset():Void
	{
		seen.clear();
		seenCount = 0;
		ScriptErrorOverlay.clear();
	}
}
