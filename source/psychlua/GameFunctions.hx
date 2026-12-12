package psychlua;

import objects.Character;
import flixel.FlxObject;

/**
 * Script functions that were missing next to their setters: score/combo getters, camera zoom and
 * angle, the "which camera is this on" query and a couple of audio/note questions.
 *
 * Both backends read the same list, so `getScore()` in a Lua script and `getScore()` in an HScript
 * or Prism script run the same code and return the same type. Adding a function here gives it to
 * every language at once.
 */
class GameFunctions
{
	public static function implement(funk:FunkinLua):Void
	{
		for (entry in list())
			Lua_helper.add_callback(funk.lua, entry.name, entry.fn);
	}

	public static function expose(hs:HScript):Void
	{
		for (entry in list())
			hs.defineGlobal(entry.name, entry.fn);
	}

	static function game():PlayState
		return PlayState.instance;

	/**
	 * The named camera, or null when there is no song running. `cameraFromString` reads
	 * `PlayState.instance` itself, so a menu script would crash there without this check.
	 */
	static function resolveCamera(name:String):FlxCamera
	{
		if (game() == null || name == null) return null;
		return LuaUtils.cameraFromString(name);
	}

	/** Character name the way the rest of the Lua API spells it. */
	static function character(name:String):Character
	{
		var g:PlayState = game();
		if (g == null || name == null) return null;

		return switch (name.toLowerCase().trim())
		{
			case 'boyfriend', 'bf', 'player': g.boyfriend;
			case 'dad', 'opponent', 'opp': g.dad;
			case 'gf', 'girlfriend': g.gf;
			default: null;
		}
	}

	public static function list():Array<{name:String, fn:Dynamic}>
	{
		return [
			// --- Score, the read side of addScore/setScore/addHits/setHits/addMisses/setMisses ---
			{name: 'getScore', fn: function():Int {
				var g:PlayState = game();
				return g == null ? 0 : g.songScore;
			}},
			{name: 'getHits', fn: function():Int {
				var g:PlayState = game();
				return g == null ? 0 : g.songHits;
			}},
			{name: 'getMisses', fn: function():Int {
				var g:PlayState = game();
				return g == null ? 0 : g.songMisses;
			}},
			{name: 'getCombo', fn: function():Int {
				var g:PlayState = game();
				return g == null ? 0 : g.combo;
			}},
			{name: 'getMaxCombo', fn: function():Int {
				var g:PlayState = game();
				return g == null ? 0 : g.maxCombo;
			}},

			// --- Song timing. getBPM follows the chart's BPM changes, not just the starting BPM ---
			{name: 'getBPM', fn: function():Float return Conductor.bpm},
			{name: 'getSongLength', fn: function():Float {
				var g:PlayState = game();
				return (g == null || g.inst == null) ? 0 : g.inst.length;
			}},
			{name: 'getNoteCount', fn: function():Int {
				var g:PlayState = game();
				return (g == null || g.notes == null) ? 0 : g.notes.members.length;
			}},

			// --- Cameras ---
			{name: 'getCameraZoom', fn: function(camera:String = 'camGame'):Float {
				var cam:FlxCamera = resolveCamera(camera);
				return cam == null ? 1 : cam.zoom;
			}},
			{name: 'setCameraZoom', fn: function(camera:String, zoom:Float = 1):Void {
				var cam:FlxCamera = resolveCamera(camera);
				if (cam != null) cam.zoom = zoom;
			}},
			{name: 'getCameraAngle', fn: function(camera:String = 'camGame'):Float {
				var cam:FlxCamera = resolveCamera(camera);
				return cam == null ? 0 : cam.angle;
			}},
			{name: 'setCameraAngle', fn: function(camera:String, angle:Float = 0):Void {
				var cam:FlxCamera = resolveCamera(camera);
				if (cam != null) cam.angle = angle;
			}},
			// Flixel has no stopShaking(), but a zero-intensity shake ends the current one.
			{name: 'cameraStopShake', fn: function(camera:String = 'camGame'):Void {
				var cam:FlxCamera = resolveCamera(camera);
				if (cam != null) cam.shake(0, 0);
			}},
			{name: 'getCameraFollowLerp', fn: function(camera:String = 'camGame'):Float {
				var cam:FlxCamera = resolveCamera(camera);
				return cam == null ? 0.1 : cam.followLerp;
			}},
			{name: 'setCameraFollowLerp', fn: function(camera:String, lerp:Float = 0.1):Void {
				var cam:FlxCamera = resolveCamera(camera);
				if (cam != null) cam.followLerp = lerp;
			}},

			// --- Characters ---
			{name: 'getCharacterAnim', fn: function(name:String):String {
				var char:Character = character(name);
				return char == null ? null : char.getAnimationName();
			}},
			{name: 'isCharacterSinging', fn:function(name:String):Bool {
				var char:Character = character(name);
				if (char == null) return false;
				var anim:String = char.getAnimationName();
				return anim != null && anim.startsWith('sing');
			}},

			// --- Objects ---
			{name: 'getObjectCamera', fn:function(tag:String):String {
				var g:PlayState = game();
				var obj:Dynamic = LuaUtils.getObjectDirectly(tag);
				if (g == null || obj == null || obj.cameras == null || obj.cameras.length < 1) return null;

				var cam:FlxCamera = obj.cameras[0];
				if (cam == g.camGame) return 'camGame';
				if (cam == g.camHUD) return 'camHUD';
				if (cam == g.camOther) return 'camOther';
				return null;
			}},
			{name: 'isObjectOnScreen', fn:function(tag:String, ?camera:String = null):Bool {
				var obj:Dynamic = LuaUtils.getObjectDirectly(tag);
				if (obj == null || !Std.isOfType(obj, FlxObject)) return false;

				var cam:FlxCamera = null;
				if (camera != null && camera.length > 0) cam = LuaUtils.cameraFromString(camera);
				return cast obj.isOnScreen(cam);
			}},

			// --- Audio ---
			{name: 'isSoundPlaying', fn:function(tag:String = ''):Bool {
				if (tag == null || tag.length < 1)
					return FlxG.sound.music != null && FlxG.sound.music.playing;

				var snd:FlxSound = MusicBeatState.getVariables().get(LuaUtils.formatVariable('sound_$tag'));
				return snd != null && snd.playing;
			}},

			// --- Misc ---
			{name: 'getMouseWheel', fn:function():Int return FlxG.mouse.wheel},
			{name: 'getCurrentMod', fn:function():String return Mods.currentModDirectory}
		];
	}
}
