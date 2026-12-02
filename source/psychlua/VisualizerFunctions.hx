package psychlua;

#if LUA_ALLOWED
import flixel.FlxBasic;

import objects.GifSprite;
import objects.GifBackdrop;
import objects.visualizers.BarVisualizer;
import objects.visualizers.PolygonSpectogram;
import objects.visualizers.SpectogramSprite;

/**
 * Lua constructors for the spectrum visualizers and GIF art, so a chart or a mod can put them on
 * stage without an engine update.
 *
 * They are stored in `MusicBeatState.getVariables()` like every other Lua sprite, so `addLuaSprite`
 * (front or behind the characters), `removeLuaSprite`, `setObjectCamera`, `setProperty` and the
 * tween helpers all work on them. Visualizers follow `FlxG.sound.music`, which is what a mod wants
 * nine times out of ten; assign `sound` from HScript for anything else.
 *
 * ```lua
 * makeLuaBarVisualizer('bars', 40, 700, 16, 18, 200, 'WHITE')
 * addLuaSprite('bars', true) -- HUD camera, so it sits over the stage
 * ```
 */
class VisualizerFunctions
{
	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;

		Lua_helper.add_callback(lua, "makeLuaGifSprite", function(tag:String, image:String, ?x:Float = 0, ?y:Float = 0) {
			if(image == null || image.length < 1)
			{
				FunkinLua.luaTrace('makeLuaGifSprite: needs an image path (images/<$image>.gif)', false, false, FlxColor.RED);
				return false;
			}
			store(tag, new GifSprite(x, y, image));
			return true;
		});

		Lua_helper.add_callback(lua, "makeLuaGifBackdrop", function(tag:String, image:String, ?x:Float = 0, ?y:Float = 0,
				?scrollX:Float = 0, ?scrollY:Float = 0, ?scaleX:Float = 1, ?scaleY:Float = 1) {
			if(image == null || image.length < 1)
			{
				FunkinLua.luaTrace('makeLuaGifBackdrop: needs an image path (images/<$image>.gif)', false, false, FlxColor.RED);
				return false;
			}
			var backdrop:GifBackdrop = new GifBackdrop(image);
			backdrop.setPosition(x, y);
			// FlxBackdrop drifts by velocity, so these are a speed rather than a scroll factor.
			backdrop.velocity.set(scrollX, scrollY);
			if(scaleX != 1 || scaleY != 1)
			{
				backdrop.scale.set(scaleX, scaleY);
				backdrop.updateHitbox();
			}
			store(tag, backdrop);
			return true;
		});

		Lua_helper.add_callback(lua, "makeLuaBarVisualizer", function(tag:String, x:Float, y:Float, ?bands:Int = 16,
				?barWidth:Float = 20, ?barHeight:Float = 220, ?color:String = 'WHITE') {
			if(bands < 1) bands = 1;
			store(tag, new BarVisualizer(x, y, bands, barWidth, barHeight, CoolUtil.colorFromString(color)));
			return true;
		});

		Lua_helper.add_callback(lua, "makeLuaPolygonSpectogram", function(tag:String, x:Float, y:Float, ?bands:Int = 48,
				?width:Float = 400, ?height:Float = 120, ?color:String = 'WHITE') {
			if(bands < 1) bands = 1;
			store(tag, new PolygonSpectogram(x, y, bands, width, height, CoolUtil.colorFromString(color)));
			return true;
		});

		Lua_helper.add_callback(lua, "makeLuaSpectogramSprite", function(tag:String, x:Float, y:Float, ?samples:Int = 64,
				?width:Float = 400, ?height:Float = 100, ?color:String = 'WHITE', ?thickness:Float = 2) {
			// One segment per pair of points, so a single sample would draw nothing.
			if(samples < 2) samples = 2;
			store(tag, new SpectogramSprite(x, y, samples, width, height, thickness, CoolUtil.colorFromString(color)));
			return true;
		});
	}

	/**
	 * Puts `obj` under `tag`, replacing whatever was there. `LuaUtils.destroyObject` cannot be used
	 * here because it casts the stored object to FlxSprite, which would throw for a visualizer
	 * group; this handles both.
	 */
	static function store(tag:String, obj:FlxBasic):Void
	{
		tag = tag.replace('.', '');
		var variables:Map<String, Dynamic> = MusicBeatState.getVariables();
		var existing:Dynamic = variables.get(tag);

		if(existing != null)
		{
			if(Std.isOfType(existing, FlxBasic))
			{
				var old:FlxBasic = cast existing;
				LuaUtils.getTargetInstance().remove(old, true);
				old.destroy();
			}
			variables.remove(tag);
		}

		variables.set(tag, obj);
	}
}
#end
