package debug;

/**
 * Opt-in script hot reloading, ported from ALE-Psych's `core/debug/HotReloading.hx`.
 *
 * That version watches files on a thread and resets the whole scripted state on a change. This
 * one keeps the same 100 ms mtime check, but a change rebuilds the one script that owns the
 * file: `watch()` takes the script's own rebuild callback, so the other scripts, the song and
 * its objects keep running.
 *
 * Nothing is watched until a script registers itself, and nothing fires while `enabled` is
 * false. The frame owner calls `setEnabled()` (from the `scriptHotReload` pref) and `poll()`.
 */
class HotReload
{
	/** Off until the player turns it on; the pref is `ClientPrefs.data.scriptHotReload`. */
	public static var enabled:Bool = false;

	static inline var INTERVAL:Float = 0.1;

	#if sys
	static var entries:Map<String, Entry> = new Map();
	static var elapsed:Float = 0;
	#end

	/**
	 * Registers a file. `rebuild` runs when its mtime changes. `owner` is the script that asked,
	 * so one script can drop its watch without removing another script's watch on the same file.
	 * A file that does not exist yet is not registered; the caller tries again on its next load.
	 */
	public static function watch(path:String, rebuild:Void->Void, ?owner:Dynamic):Void
	{
		#if sys
		if(path == null || path.length < 1 || rebuild == null) return;
		var key:String = normalise(path);
		if(!isFile(key)) return;
		entries.set(key, {time: mtime(key), rebuild: rebuild, owner: owner, label: key.substr(key.lastIndexOf('/') + 1)});
		#end
	}

	public static function unwatch(path:String, ?owner:Dynamic):Void
	{
		#if sys
		if(path == null || path.length < 1) return;
		var key:String = normalise(path);
		var entry:Entry = entries.get(key);
		if(entry == null) return;
		//A script that shares the file with a newer one leaves the newer watch alone.
		if(owner != null && entry.owner != owner) return;
		entries.remove(key);
		#end
	}

	/** Turning it on starts from the files' current time, so the last edit before the switch is ignored. */
	public static function setEnabled(value:Bool):Void
	{
		#if sys
		if(value != enabled) rebaseline();
		if(!value) elapsed = 0;
		#end
		enabled = value;
	}

	/**
	 * Call once per frame from the state that owns the song. `elapsedSeconds` is the frame delta;
	 * without it the class reads `FlxG.elapsed`. Paused songs and the intro countdown are skipped.
	 */
	public static function poll(elapsedSeconds:Float = 0):Void
	{
		if(!enabled) return;
		#if sys
		var play = PlayState.instance;
		if(play != null && (play.paused || play.startingSong)) return;

		var delta:Float = elapsedSeconds;
		if(delta <= 0) delta = FlxG.elapsed;
		if(delta <= 0 || delta > 1) delta = 0.016;

		elapsed += delta;
		if(elapsed < INTERVAL) return;
		elapsed = 0;

		//Collect first, rebuild after: a rebuild registers scripts, which edits the map.
		var due:Array<Entry> = [];
		for (key in entries.keys())
		{
			var entry:Entry = entries.get(key);
			if(entry == null) continue;

			var now:Float = mtime(key);
			if(now < 0) continue; //File is gone: keep the script and keep the last time.
			if(entry.time < 0)
			{
				entry.time = now; //First sighting after a delete/recreate is not an edit.
				continue;
			}
			if(now == entry.time) continue;

			entry.time = now;
			due.push(entry);
		}

		for (entry in due)
		{
			try {
				entry.rebuild();
				trace('hot reload: ' + entry.label);
			} catch(e:Dynamic) {
				trace('hot reload failed: ' + entry.label + ' - ' + e);
			}
		}
		#end
	}

	/** Forgets every file. Use when the scripts themselves are gone (state switch, song restart). */
	public static function clear():Void
	{
		#if sys
		entries.clear();
		elapsed = 0;
		#end
	}

	#if sys
	static function rebaseline():Void
	{
		for (key in entries.keys())
		{
			var entry:Entry = entries.get(key);
			if(entry != null) entry.time = mtime(key);
		}
	}

	static inline function normalise(path:String):String
		return path.replace('\\', '/');

	static function isFile(path:String):Bool
	{
		try {
			return FileSystem.exists(path) && !FileSystem.isDirectory(path);
		} catch(e:Dynamic) return false;
	}

	static function mtime(path:String):Float
	{
		try {
			if(!isFile(path)) return -1;
			return FileSystem.stat(path).mtime.getTime();
		} catch(e:Dynamic) return -1;
	}
	#end
}

#if sys
private typedef Entry = {time:Float, rebuild:Void->Void, owner:Dynamic, label:String};
#end
