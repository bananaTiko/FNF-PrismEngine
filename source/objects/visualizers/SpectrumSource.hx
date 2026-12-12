package objects.visualizers;

#if funkin.vis
import funkin.vis.dsp.SpectralAnalyzer;
#end

/**
 * The FFT side of the visualizers in this folder: one analyzer per audio source, handing out
 * smoothed 0..1 band levels that a bar, line or polygon can draw.
 *
 * `funkin.vis` only comes in with the base game files (`#if funkin.vis`), so without it every
 * level stays at 0 and the visualizers just render flat instead of failing to compile.
 */
class SpectrumSource
{
	public var sound(default, set):FlxSound;
	public var bandCount(default, null):Int;
	/** How quickly a band follows its target, 0..1 per frame. Lower is smoother. */
	public var smoothing:Float = 0.35;

	public var levels:Array<Float> = [];

	#if funkin.vis
	var analyzer:SpectralAnalyzer;
	//Whichever audio source the analyzer was built from. Flixel drops the channel on pause, seek
	//and track changes and disposes its source with it, so an analyzer kept across that reads
	//silence and the bars freeze. Tracking the source lets us rebuild against the live one.
	var analyzerSource:Dynamic;
	var raw:Array<Dynamic>;
	#end

	public function new(?sound:FlxSound, bandCount:Int = 16, smoothing:Float = 0.35)
	{
		//A caller asking for 0 bands would build an analyzer that can never produce a level
		if (bandCount < 1) bandCount = 1;
		this.bandCount = bandCount;
		this.smoothing = smoothing;
		for (i in 0...bandCount)
			levels.push(0.0);
		this.sound = sound;
	}

	function set_sound(value:FlxSound):FlxSound
	{
		sound = value;
		#if funkin.vis
		analyzerSource = null; //a new track means a new channel
		refreshAnalyzer();
		#end
		return sound;
	}

	/** Call once per frame. Returns `levels`, one value per band, lowest frequency first. */
	public function update(elapsed:Float):Array<Float>
	{
		#if funkin.vis
		refreshAnalyzer();

		if (analyzer == null)
		{
			fadeToZero();
			return levels;
		}

		raw = analyzer.getLevels(cast raw);
		var blend:Float = FlxMath.bound(smoothing, 0, 1);
		for (i in 0...bandCount)
		{
			var entry:Dynamic = i < raw.length ? raw[i] : null;
			var target:Float = (entry != null && entry.value != null) ? entry.value : 0.0;
			levels[i] = FlxMath.lerp(levels[i], target, blend);
		}
		#end
		return levels;
	}

	function fadeToZero():Void
	{
		for (i in 0...bandCount)
			levels[i] = FlxMath.lerp(levels[i], 0, 0.25);
	}

	public function destroy():Void
	{
		#if funkin.vis
		analyzer = null;
		analyzerSource = null;
		raw = null;
		#end
	}

	#if funkin.vis
	/** Rebuilds the analyzer when the music's channel (and with it, its audio source) changed. */
	function refreshAnalyzer():Void
	{
		var track:FlxSound = sound != null ? sound : FlxG.sound.music;
		var source:Dynamic = null;

		@:privateAccess
		{
			if (track != null && track._channel != null)
				source = track._channel.__audioSource;
		}

		if (source == null)
		{
			//Paused or between songs: the old source is gone, so the old analyzer is useless
			analyzer = null;
			analyzerSource = null;
			return;
		}
		if (analyzer != null && source == analyzerSource)
			return;

		analyzerSource = source;
		analyzer = new SpectralAnalyzer(cast source, bandCount, 0.1, 40);

		#if !web
		//The native path runs a real FFT every frame, unlike the browser's own analyzer node, so
		//keep the window small enough to stay cheap with the game running on top of it.
		analyzer.fftN = 512;
		#end
	}
	#end
}
