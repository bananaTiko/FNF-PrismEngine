package objects.visualizers;

/**
 * Spectrum bars for whichever song is playing: one bar per frequency band, bass on the left,
 * growing upwards from the group's baseline.
 *
 * ```haxe
 * var bars = new BarVisualizer(60, 700, 16, 20, 220, FlxColor.WHITE);
 * add(bars); //plays whatever is in FlxG.sound.music; set `bars.sound` for another track
 * ```
 *
 * The tallest a bar reaches is `barHeight`, so it occupies `y - barHeight` to `y`.
 */
class BarVisualizer extends FlxSpriteGroup
{
	public var barWidth:Float = 20;
	public var barHeight:Float = 220;
	public var barGap:Float = 6;

	public var spectrum:SpectrumSource;

	var bars:Array<FlxSprite> = [];

	public var sound(get, set):FlxSound;
	inline function get_sound() return spectrum.sound;
	inline function set_sound(value:FlxSound) return spectrum.sound = value;

	public function new(x:Float = 0, y:Float = 0, bandCount:Int = 16, barWidth:Float = 20, barHeight:Float = 220,
			color:FlxColor = 0xFFFFFFFF, barGap:Float = 6)
	{
		super(x, y);

		if (bandCount < 1) bandCount = 1;
		this.barWidth = barWidth;
		this.barHeight = barHeight;
		this.barGap = barGap;
		spectrum = new SpectrumSource(null, bandCount);

		for (i in 0...bandCount)
		{
			var bar:FlxSprite = new FlxSprite();
			//A single pixel scaled per frame costs one tiny texture for the whole visualizer.
			bar.makeGraphic(1, 1, color);
			bar.origin.set(0, 1); //grow upwards from the baseline
			bar.x = i * (barWidth + barGap);
			bar.y = barHeight;
			bar.scale.set(barWidth, 0.001);
			bar.antialiasing = false;
			bar.active = false;
			bars.push(bar);
			add(bar);
		}
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		var levels:Array<Float> = spectrum.update(elapsed);
		for (i in 0...bars.length)
		{
			var bar:FlxSprite = bars[i];
			var value:Float = i < levels.length ? levels[i] : 0.0;
			bar.y = barHeight;
			bar.scale.set(barWidth, Math.max(0.001, barHeight * FlxMath.bound(value, 0, 1)));
		}
	}

	override function destroy():Void
	{
		spectrum.destroy();
		super.destroy();
	}
}
