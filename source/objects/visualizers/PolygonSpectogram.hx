package objects.visualizers;

/**
 * A filled, mirrored spectrum: each band is a column centred on `y`, reaching `amplitude` pixels
 * up and down, so the silhouette reads as one solid polygon instead of separate bars.
 *
 * ```haxe
 * var blob = new PolygonSpectogram(0, 600, 48, 400, 120, FlxColor.WHITE);
 * add(blob);
 * ```
 *
 * Columns are `shapeWidth / bandCount` wide, so they touch; shrink `columnGap`/raise `bandCount`
 * if you can see seams between them.
 */
class PolygonSpectogram extends FlxSpriteGroup
{
	public var shapeWidth:Float = 400;
	public var amplitude:Float = 120;
	public var columnGap:Float = 1;

	public var spectrum:SpectrumSource;

	var columns:Array<FlxSprite> = [];

	public var sound(get, set):FlxSound;
	inline function get_sound() return spectrum.sound;
	inline function set_sound(value:FlxSound) return spectrum.sound = value;

	public function new(x:Float = 0, y:Float = 0, bandCount:Int = 48, shapeWidth:Float = 400, amplitude:Float = 120,
			color:FlxColor = 0xFFFFFFFF, columnGap:Float = 1)
	{
		super(x, y);

		if (bandCount < 1) bandCount = 1;
		this.shapeWidth = shapeWidth;
		this.amplitude = amplitude;
		this.columnGap = columnGap;

		var step:Float = shapeWidth / bandCount;
		for (i in 0...bandCount)
		{
			var column:FlxSprite = new FlxSprite();
			column.makeGraphic(1, 1, color);
			column.origin.set(0.5, 0.5); //grow both up and down from the centre line
			column.x = i * step + step * 0.5;
			column.scale.set(Math.max(0.001, step - columnGap), 0.001);
			column.antialiasing = false;
			column.active = false;
			columns.push(column);
			add(column);
		}

		spectrum = new SpectrumSource(null, bandCount);
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		var levels:Array<Float> = spectrum.update(elapsed);
		for (i in 0...columns.length)
		{
			var column:FlxSprite = columns[i];
			var value:Float = i < levels.length ? FlxMath.bound(levels[i], 0, 1) : 0.0;
			column.y = 0;
			column.scale.y = Math.max(0.001, 2 * amplitude * value);
		}
	}

	override function destroy():Void
	{
		spectrum.destroy();
		super.destroy();
	}
}
