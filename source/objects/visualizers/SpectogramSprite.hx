package objects.visualizers;

/**
 * A waveform line: consecutive band levels become points, and each pair of points is drawn as a
 * line segment, so the whole thing reads as one continuous wave.
 *
 * ```haxe
 * var wave = new SpectogramSprite(0, 500, 64, 400, 100, 2, FlxColor.WHITE);
 * add(wave);
 * ```
 *
 * Unlike a raw PCM waveform this follows the frequency bands, so it is cheap and always matches
 * what the player hears (bass thumps are on the left, cymbals on the right). `amplitude` is how
 * far a fully loud band reaches above `y`; nothing is drawn below it.
 */
class SpectogramSprite extends FlxSpriteGroup
{
	public var lineWidth:Float = 400;
	public var amplitude:Float = 100;
	public var thickness:Float = 2;

	public var spectrum:SpectrumSource;

	var segments:Array<FlxSprite> = [];
	var points:Array<FlxPoint> = [];

	public var sound(get, set):FlxSound;
	inline function get_sound() return spectrum.sound;
	inline function set_sound(value:FlxSound) return spectrum.sound = value;

	public function new(x:Float = 0, y:Float = 0, sampleCount:Int = 64, lineWidth:Float = 400, amplitude:Float = 100,
			thickness:Float = 2, color:FlxColor = 0xFFFFFFFF)
	{
		super(x, y);

		if (sampleCount < 2) sampleCount = 2;
		this.lineWidth = lineWidth;
		this.amplitude = amplitude;
		this.thickness = thickness;

		//One segment per pair of points, so a run of `sampleCount` points needs `sampleCount - 1`.
		for (i in 0...sampleCount - 1)
		{
			var seg:FlxSprite = new FlxSprite();
			seg.makeGraphic(1, 1, color);
			seg.origin.set(0, 0.5); //rotate around the segment's start point
			seg.antialiasing = false;
			seg.active = false;
			segments.push(seg);
			add(seg);
		}
		for (i in 0...sampleCount)
			points.push(FlxPoint.get());

		spectrum = new SpectrumSource(null, sampleCount);
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		var levels:Array<Float> = spectrum.update(elapsed);
		var count:Int = points.length;

		for (i in 0...count)
		{
			var value:Float = i < levels.length ? FlxMath.bound(levels[i], 0, 1) : 0.0;
			points[i].set((i / (count - 1)) * lineWidth, -value * amplitude);
		}

		for (i in 0...segments.length)
		{
			var seg:FlxSprite = segments[i];
			var from:FlxPoint = points[i];
			var to:FlxPoint = points[i + 1];
			var dx:Float = to.x - from.x;
			var dy:Float = to.y - from.y;
			var length:Float = Math.max(0.001, Math.sqrt(dx * dx + dy * dy));

			seg.setPosition(from.x, from.y);
			seg.scale.set(length, thickness);
			seg.angle = Math.atan2(dy, dx) * 180 / Math.PI;
		}
	}

	override function destroy():Void
	{
		//The points come out of FlxPoint's pool, so hand them back instead of just dropping them
		for (point in points)
			if (point != null) point.put();
		points = [];

		spectrum.destroy();
		super.destroy();
	}
}
