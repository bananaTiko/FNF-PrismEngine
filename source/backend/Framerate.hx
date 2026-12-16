package backend;

/**
 * Turns the framerate settings into flixel's two rates.
 *
 * "VSync" runs at the monitor's refresh rate, "Unlimited" removes the cap, and "Limited" uses the
 * number from the Graphics menu (30-360). The boot path in ClientPrefs and the menu's onChange both
 * go through apply(), so a saved setting and a freshly changed one behave the same way.
 *
 * The window is created with VSync on (see Project.xml), so frames are presented on the monitor's
 * vertical blank instead of being paced by a timer alone. That keeps scrolling, camera moves and
 * menu tweens smooth; the rates below keep flixel's update and draw steps matched to the chosen
 * target on top of it.
 */
class Framerate
{
	public static inline var MIN:Int = 30;
	public static inline var MAX:Int = 360;

	/**
	 * The rate "Unlimited" asks for. Flixel divides by the draw rate to work out how long a frame
	 * may take, so 0 is not an option; a thousand is past any display and simply lets the machine
	 * draw as often as it can keep up with.
	 */
	public static inline var UNCAPPED:Int = 1000;

	public static function refreshRate():Int
	{
		var rate:Int = 0;
		try
		{
			if(FlxG.stage != null && FlxG.stage.application != null && FlxG.stage.application.window != null)
			{
				var window = FlxG.stage.application.window;
				//The current mode of the display the window sits on is the rate the monitor
				//really shows; window.displayMode can report 0 while the window is not fullscreen.
				if(window.display != null && window.display.currentMode != null)
					rate = window.display.currentMode.refreshRate;
				if(rate <= 0)
					rate = window.displayMode.refreshRate;
			}
		}
		catch (e:Dynamic) {}
		return rate > 0 ? rate : 60;
	}

	/** The rate the current settings ask for. */
	public static function target():Int
	{
		switch (ClientPrefs.data.framerateMode)
		{
			case 'Unlimited': return UNCAPPED;
			case 'VSync': return refreshRate();
			default: return Std.int(FlxMath.bound(ClientPrefs.data.framerate, MIN, MAX));
		}
	}

	public static function apply():Void
	{
		if(FlxG.game == null) return;

		var rate:Int = target();
		if(FlxG.updateFramerate == rate && FlxG.drawFramerate == rate) return;

		// Raising the update rate before the draw rate, and lowering the draw rate before the
		// update rate, keeps flixel's "update should not be slower than draw" warning quiet.
		if(rate > FlxG.drawFramerate)
		{
			FlxG.updateFramerate = rate;
			FlxG.drawFramerate = rate;
		}
		else
		{
			FlxG.drawFramerate = rate;
			FlxG.updateFramerate = rate;
		}
	}
}
