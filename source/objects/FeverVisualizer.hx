package objects;

import backend.Fever;
import backend.Motion;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.utils.AssetType;

/**
 * Fever visualizer: rainbow audio spectrum bars hugging the left and right screen edges.
 *
 * Ported from Unknown-Engine (`UnknownTeam-CN/Unknown-Engine`, `source/objects/FeverVisualizer.hx`).
 * The look, the radix-2 FFT and the beat driven fallback are the same; the differences are
 * listed at the top of each block that changed.
 *
 * Bars tile the whole screen height and grow inwards. Each bar also owns a soft glow sprite
 * that is taller and longer than the bar itself, so neighbouring glows overlap and blend into
 * a blurred rainbow halo around the spectrum. Two wide edge halos add the ambient rainbow bleed.
 *
 * Real spectrum mode reads PCM straight from the currently playing FlxG.sound.music
 * AudioSource and runs a small radix-2 FFT every frame - no extra haxelib needed.
 * If the AudioSource cannot be reached (paused music, HTML5, future Flixel changes),
 * it silently falls back to a beat driven fake spectrum so the visuals never break.
 *
 * Optional art: `images/fever/halo.png`. When the file is absent (it is, by default) the halos
 * are generated at runtime, so nothing has to ship with the engine.
 */
class FeverVisualizer extends FlxSpriteGroup
{
	/** The one live visualizer. `Fever` uses it; scripts can reach it too. */
	public static var instance:FeverVisualizer = null;

	/** How many bars per side at full quality. They tile the whole screen height. */
	public static inline var BARS:Int = 48;
	/** Bars per side when `ClientPrefs.data.lowQuality` is on: a third of the sprites. */
	public static inline var BARS_LOW:Int = 16;
	/** Longest bar, as a fraction of the screen width. */
	public static inline var MAX_BAR_LEN_RATIO:Float = 0.26;

	// --- Look / feel knobs (tweak these freely) ---
	/** Opacity of the solid bars. Lower = softer. */
	public static inline var BAR_ALPHA:Float = 0.55;
	/** Opacity of the blurred halo behind each bar. */
	public static inline var GLOW_ALPHA:Float = 0.22;
	/** Opacity of the peak marker. */
	public static inline var PEAK_ALPHA:Float = 0.5;
	/** Opacity of the wide ambient halo bleeding in from the screen edges. */
	public static inline var HALO_ALPHA:Float = 0.16;
	/** How much taller the glow is than its bar (overlap == blur). */
	public static inline var GLOW_HEIGHT_SCALE:Float = 3.5;
	/** Horizontal stretch of the glow beyond the bar length. */
	public static inline var GLOW_LEN_SCALE:Float = 1.15;
	/** Extra glow length in pixels. */
	public static inline var GLOW_LEN_ADD:Float = 10;
	/** Width of the ambient edge halo, relative to the longest bar. */
	public static inline var HALO_LEN_SCALE:Float = 1.6;
	/** Rainbow flow speed, in degrees per second. */
	public static inline var COLOR_FLOW_SPEED:Float = 70;

	static inline var LN10:Float = 2.302585092994046;
	static inline var GLOW_TEX_W:Int = 24;

	/** Fever currently running - drives the fade in/out. */
	public var running:Bool = false;
	/** Game paused: no update, no fade, last drawn frame stays. */
	public var paused:Bool = false;
	/** True while we are reading real PCM data. */
	public var usingRealSpectrum(default, null):Bool = false;
	/** 0..1 fade amount. Applied directly to members: FlxSpriteGroup.alpha multiplies cumulatively. */
	public var fade(default, null):Float = 0;

	public var barValues:Array<Float> = [];
	public var barPeaks:Array<Float> = [];

	var barCount:Int = BARS;
	var leftBars:Array<FlxSprite> = [];
	var rightBars:Array<FlxSprite> = [];
	var leftGlows:Array<FlxSprite> = [];
	var rightGlows:Array<FlxSprite> = [];
	var leftPeaks:Array<FlxSprite> = [];
	var rightPeaks:Array<FlxSprite> = [];
	var leftHalo:FlxSprite;
	var rightHalo:FlxSprite;

	var glowTexLeft:FlxGraphic;
	var glowTexRight:FlxGraphic;
	/** Optional `images/fever/halo.png`. Null means the generated ramp is used. */
	var artHalo:FlxGraphic = null;
	var haloBaseW:Float = GLOW_TEX_W;
	var haloBaseH:Float = 1;

	#if sys
	var audioSource:lime.media.AudioSource = null;
	#end

	var fftSize:Int = 1024;
	var fftRe:Array<Float> = [];
	var fftIm:Array<Float> = [];
	var windowData:Array<Float> = [];

	var minFreq:Float = 60;
	var maxFreq:Float = 12000;
	// Normalised amplitude is ~0.42 for a full scale sine (Blackman mean gain), i.e. about -7.5 dB.
	var minDb:Float = -70;
	var maxDb:Float = -8;

	var barThickness:Float = 0;
	var maxBarLen:Float = 0;
	var graphicHeight:Int = 1;
	/** Screen size the layout was last built or re-tiled for. */
	var layoutHeight:Int = 0;
	var layoutWidth:Int = 0;

	var fakeTime:Float = 0;
	var beatPulse:Float = 0;
	var lastBeat:Int = -1;

	var colorFlow:Float = 0;
	var warnedFallback:Bool = false;
	var avgEnergy:Float = 0;

	public function new()
	{
		super();
		instance = this;

		// Low-end devices draw this many sprites every frame, so drop the bar count rather
		// than the look. Upstream always used 48; this is the one perf change.
		barCount = (ClientPrefs.data != null && ClientPrefs.data.lowQuality) ? BARS_LOW : BARS;
		if (barCount < 1) barCount = 1;

		for (i in 0...barCount)
		{
			barValues.push(0);
			barPeaks.push(0);
		}

		buildWindow();
		computeLayout(); // must run before the textures, they are sized from it
		buildGlowTextures();
		buildBars();
		bindMusic();

		fade = 0;
		visible = false;
	}

	function computeLayout():Void
	{
		barThickness = FlxG.height / barCount;
		maxBarLen = FlxG.width * MAX_BAR_LEN_RATIO;
		graphicHeight = Std.int(barThickness) + 1;
		if (graphicHeight < 1) graphicHeight = 1;
		layoutHeight = Std.int(FlxG.height);
		layoutWidth = Std.int(FlxG.width);
	}

	/**
	 * Re-tiles the sprites that already exist after the window changed size. The textures keep
	 * the height they were built with, so only the row step and the vertical scale move: no new
	 * sprites, no new bitmaps.
	 */
	function rescaleLayout():Void
	{
		barThickness = FlxG.height / barCount;
		maxBarLen = FlxG.width * MAX_BAR_LEN_RATIO;
		layoutHeight = Std.int(FlxG.height);
		layoutWidth = Std.int(FlxG.width);

		var barScaleY:Float = barThickness / graphicHeight;
		var glowThickness:Float = barThickness * GLOW_HEIGHT_SCALE;
		var glowScaleY:Float = glowThickness / graphicHeight;

		for (i in 0...barCount)
		{
			var y:Float = i * barThickness;
			var glowY:Float = y - (glowThickness - barThickness) * 0.5;

			leftBars[i].y = rightBars[i].y = y;
			leftPeaks[i].y = rightPeaks[i].y = y;
			leftGlows[i].y = rightGlows[i].y = glowY;

			leftBars[i].scale.y = rightBars[i].scale.y = barScaleY;
			leftPeaks[i].scale.y = rightPeaks[i].scale.y = barScaleY;
			leftGlows[i].scale.y = rightGlows[i].scale.y = glowScaleY;
		}
	}

	/**
	 * Builds a soft ramp texture: opaque at the screen edge, fading to nothing towards the
	 * middle of the screen. Squared falloff, so it reads as a blur rather than a hard block.
	 */
	function buildGlowTextures():Void
	{
		artHalo = loadArtHalo();
		glowTexLeft = makeRampTexture(true);
		glowTexRight = makeRampTexture(false);
	}

	/**
	 * Optional art. Missing, unreadable or unloadable all end in `null`, and the generated
	 * ramp is used instead - no error is printed, so a mod that ships no `images/fever/`
	 * looks the same as the stock build.
	 */
	function loadArtHalo():FlxGraphic
	{
		try
		{
			if (Paths.fileExists('images/fever/halo.png', AssetType.IMAGE))
				return Paths.image('fever/halo');
		}
		catch (e:Dynamic) {}
		return null;
	}

	function makeRampTexture(brightAtLeft:Bool):FlxGraphic
	{
		var bd:BitmapData = new BitmapData(GLOW_TEX_W, graphicHeight, true, 0x00000000);
		for (x in 0...GLOW_TEX_W)
		{
			var t:Float = x / (GLOW_TEX_W - 1);
			if (!brightAtLeft) t = 1 - t;
			var a:Float = (1 - t) * (1 - t);
			var argb:Int = (Std.int(a * 255) << 24) | 0x00FFFFFF;
			for (y in 0...graphicHeight)
				bd.setPixel32(x, y, argb);
		}
		return FlxGraphic.fromBitmapData(bd, true);
	}

	function buildBars():Void
	{
		// Every sprite starts plain white; the rainbow comes from the per-frame `color` tint.
		// The bar and peak textures are shared by every sprite instead of one bitmap each.
		var barTex:FlxGraphic = FlxGraphic.fromBitmapData(new BitmapData(1, graphicHeight, true, 0xFFFFFFFF), true);
		var peakTex:FlxGraphic = FlxGraphic.fromBitmapData(new BitmapData(2, graphicHeight, true, 0xFFFFFFFF), true);

		var yScale:Float = barThickness / graphicHeight;
		var glowThickness:Float = barThickness * GLOW_HEIGHT_SCALE;
		var glowYScale:Float = glowThickness / graphicHeight;

		for (i in 0...barCount)
		{
			var y:Float = i * barThickness;

			var left:FlxSprite = makeBar(0, y, yScale, barTex);
			add(left);
			leftBars.push(left);

			var right:FlxSprite = makeBar(FlxG.width, y, yScale, barTex);
			add(right);
			rightBars.push(right);

			// Glow sits behind the bar, centered vertically, so it spills over its neighbours.
			var glowY:Float = y - (glowThickness - barThickness) * 0.5;

			var leftGlow:FlxSprite = makeGlow(0, glowY, glowYScale, glowTexLeft);
			add(leftGlow);
			leftGlows.push(leftGlow);

			var rightGlow:FlxSprite = makeGlow(FlxG.width, glowY, glowYScale, glowTexRight);
			add(rightGlow);
			rightGlows.push(rightGlow);

			var leftPeak:FlxSprite = makePeak(0, y, yScale, peakTex);
			add(leftPeak);
			leftPeaks.push(leftPeak);

			var rightPeak:FlxSprite = makePeak(FlxG.width, y, yScale, peakTex);
			add(rightPeak);
			rightPeaks.push(rightPeak);
		}

		// Ambient edge halos: one wide rainbow ramp per side, covering the full screen height.
		if (artHalo != null)
		{
			haloBaseW = artHalo.width;
			haloBaseH = artHalo.height;
			if (haloBaseW <= 0) haloBaseW = GLOW_TEX_W;
			if (haloBaseH <= 0) haloBaseH = graphicHeight;

			leftHalo = makeHalo(0, artHalo);
			add(leftHalo);
			rightHalo = makeHalo(FlxG.width, artHalo);
			rightHalo.flipX = true;
			add(rightHalo);
		}
		else
		{
			haloBaseW = GLOW_TEX_W;
			haloBaseH = graphicHeight;

			leftHalo = makeHalo(0, glowTexLeft);
			add(leftHalo);
			rightHalo = makeHalo(FlxG.width, glowTexRight);
			add(rightHalo);
		}
	}

	function makeBar(x:Float, y:Float, yScale:Float, tex:FlxGraphic):FlxSprite
	{
		var bar:FlxSprite = new FlxSprite(x, y);
		bar.loadGraphic(tex);
		bar.origin.set(0, 0);
		bar.scale.y = yScale; // squashed back so the bars tile the screen without seams
		bar.alpha = 0;
		return bar;
	}

	function makeGlow(x:Float, y:Float, yScale:Float, tex:FlxGraphic):FlxSprite
	{
		var glow:FlxSprite = new FlxSprite(x, y);
		glow.loadGraphic(tex);
		glow.origin.set(0, 0);
		glow.scale.y = yScale;
		glow.alpha = 0;
		return glow;
	}

	function makePeak(x:Float, y:Float, yScale:Float, tex:FlxGraphic):FlxSprite
	{
		var peak:FlxSprite = new FlxSprite(x, y);
		peak.loadGraphic(tex);
		peak.origin.set(0, 0);
		peak.scale.y = yScale;
		peak.alpha = 0;
		return peak;
	}

	function makeHalo(x:Float, tex:FlxGraphic):FlxSprite
	{
		var halo:FlxSprite = new FlxSprite(x, 0);
		halo.loadGraphic(tex);
		halo.origin.set(0, 0);
		halo.alpha = 0;
		return halo;
	}

	function buildWindow():Void
	{
		windowData.resize(fftSize);
		fftRe.resize(fftSize);
		fftIm.resize(fftSize);
		for (i in 0...fftSize)
			windowData[i] = 0.42 - 0.50 * Math.cos(2 * Math.PI * i / (fftSize - 1)) + 0.08 * Math.cos(4 * Math.PI * i / (fftSize - 1));
	}

	public function bindMusic():Void
	{
		#if sys
		try
		{
			var music = FlxG.sound.music;
			if (music == null) return;
			// @:privateAccess must sit on the expression itself; flixel keeps _channel internal.
			var chan = @:privateAccess music._channel;
			if (chan == null) return;
			var src = @:privateAccess chan.__audioSource;
			if (src == null || src.buffer == null || src.buffer.data == null) return;
			audioSource = src;
			usingRealSpectrum = true;
		}
		catch (e:Dynamic)
		{
			audioSource = null;
			usingRealSpectrum = false;
		}
		#end
	}

	/** Logs once when the real spectrum is dropped, so the cause is visible in the console. */
	function fallback(reason:String):Void
	{
		if (usingRealSpectrum && !warnedFallback)
		{
			warnedFallback = true;
			FlxG.log.warn('FeverVisualizer: real spectrum unavailable ($reason) - using beat driven fallback.');
		}
		usingRealSpectrum = false;
	}

	/** Kept for charts/scripts that used the upstream beat hook. The update loop detects beats too. */
	public function onBeat():Void
	{
		beatPulse = 1;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// The visualizer is the one object guaranteed to update every frame, so it drives the
		// state machine. `Fever.tick` only reads state, so PlayState may call it as well.
		if (!paused)
			Fever.tick(elapsed);

		var wanted:Float = running ? 1 : 0;
		if (!paused)
		{
			fade = FlxMath.lerp(fade, wanted, FlxMath.bound(elapsed * 6, 0, 1));
			detectBeat();
		}
		visible = (fade > 0.01);

		if (!visible || paused)
			return;

		//The layout is built once in `new()`, so a resize would leave the rows at the old thickness.
		if (Std.int(FlxG.height) != layoutHeight || Std.int(FlxG.width) != layoutWidth)
			rescaleLayout();

		// Reduced motion stops the decorative rainbow flow; the bars still follow the music,
		// because the level is information and not decoration.
		if (!Motion.reduced())
		{
			colorFlow += elapsed * COLOR_FLOW_SPEED;
			if (colorFlow >= 360) colorFlow -= 360;
		}

		#if sys
		if (usingRealSpectrum)
			sampleSpectrum(elapsed);
		else
			sampleFake(elapsed);
		#else
		sampleFake(elapsed);
		#end

		applyToBars(elapsed);
	}

	/**
	 * Beat detection without a PlayState hook: BPM changes are already in `Conductor`, so the
	 * visualizer can work out the beat itself, which keeps the parent wiring to four calls.
	 */
	function detectBeat():Void
	{
		var beat:Int = Conductor.getBeatRounded(Conductor.songPosition);
		if (beat != lastBeat)
		{
			lastBeat = beat;
			beatPulse = 1;
		}
	}

	/** Fake spectrum: bass heavy shape driven by the beat, so it still reads as "music". */
	function sampleFake(elapsed:Float):Void
	{
		// Reduced motion freezes the travelling wave, so the fallback only breathes with the beat.
		if (!Motion.reduced()) fakeTime += elapsed;
		beatPulse = Math.max(0, beatPulse - elapsed * 2.5);

		for (i in 0...barCount)
		{
			var phase:Float = fakeTime * (2.0 + i * 0.25) + i * 0.7;
			var wave:Float = Math.sin(phase) * 0.5 + 0.5;
			var energy:Float = Math.pow(1 - i / barCount, 1.2);
			var target:Float = energy * (0.35 + wave * 0.45) * (0.5 + beatPulse * 0.5);

			barValues[i] = FlxMath.lerp(barValues[i], target, FlxMath.bound(elapsed * 12, 0, 1));
			barPeaks[i] = Math.max(barValues[i], barPeaks[i] - elapsed * 0.5);
		}
	}

	#if sys
	function sampleSpectrum(elapsed:Float):Void
	{
		try
		{
			var music = FlxG.sound.music;
			if (music == null || audioSource == null)
			{
				fallback('no music / audio source');
				return;
			}

			var buffer = audioSource.buffer;
			if (buffer == null || buffer.data == null)
			{
				fallback('no decoded buffer');
				return;
			}

			var bitsPerSample:Int = buffer.bitsPerSample;
			var bytesPerSample:Int = Std.int(bitsPerSample / 8);
			var channels:Int = buffer.channels;
			var bytesPerFrame:Int = bytesPerSample * channels;
			if (bytesPerFrame <= 0 || buffer.sampleRate <= 0)
			{
				fallback('unsupported audio format');
				return;
			}

			var data = buffer.data;
			var totalFrames:Int = Std.int(data.length / bytesPerFrame);
			if (totalFrames <= 0)
			{
				fallback('empty buffer');
				return;
			}

			var startFrame:Int = Std.int((music.time / 1000) * buffer.sampleRate);
			if (startFrame < 0) startFrame = 0;

			var n:Int = fftSize;
			for (i in 0...n)
			{
				var frame:Int = startFrame + i;
				var value:Float = 0;
				if (frame < totalFrames)
				{
					var offset:Int = frame * bytesPerFrame;
					for (c in 0...channels)
						value += readSample(data, offset + c * bytesPerSample, bitsPerSample);
					value /= channels;
				}
				fftRe[i] = value * windowData[i];
				fftIm[i] = 0;
			}

			// Radix-2 FFT (in place).
			var nMinusOne:Int = n - 1;
			var j:Int = 0;
			for (i in 0...nMinusOne)
			{
				if (i < j)
				{
					var tr:Float = fftRe[i]; fftRe[i] = fftRe[j]; fftRe[j] = tr;
					var ti:Float = fftIm[i]; fftIm[i] = fftIm[j]; fftIm[j] = ti;
				}
				var k:Int = Std.int(n / 2);
				while (k <= j)
				{
					j -= k;
					k = Std.int(k / 2);
				}
				j += k;
			}

			var half:Int = Std.int(n / 2);
			var len:Int = 2;
			while (len <= n)
			{
				var ang:Float = -2 * Math.PI / len;
				var halfLen:Int = Std.int(len / 2);
				var blockCount:Int = Std.int(n / len);
				for (b in 0...blockCount)
				{
					for (i2 in 0...halfLen)
					{
						var w:Float = ang * i2;
						var wr:Float = Math.cos(w);
						var wi:Float = Math.sin(w);
						var a:Int = b * len + i2;
						var c2:Int = a + halfLen;
						var tr2:Float = fftRe[c2] * wr - fftIm[c2] * wi;
						var ti2:Float = fftRe[c2] * wi + fftIm[c2] * wr;
						fftRe[c2] = fftRe[a] - tr2;
						fftIm[c2] = fftIm[a] - ti2;
						fftRe[a] += tr2;
						fftIm[a] += ti2;
					}
				}
				len = len * 2;
			}

			// Map bins onto logarithmically spaced bars.
			var ampNorm:Float = 2.0 / n; // a full scale sine peaks at ~0.42 after this
			var ratio:Float = maxFreq / minFreq;
			var dbRange:Float = maxDb - minDb;

			for (i in 0...barCount)
			{
				var freqLo:Float = minFreq * Math.pow(ratio, i / barCount);
				var freqHi:Float = minFreq * Math.pow(ratio, (i + 1) / barCount);
				var binLo:Int = Std.int(freqLo * n / buffer.sampleRate);
				var binHi:Int = Std.int(freqHi * n / buffer.sampleRate) + 1;
				if (binLo < 1) binLo = 1;
				if (binHi > half) binHi = half;
				if (binHi <= binLo) binHi = binLo + 1;

				var power:Float = 0;
				var b:Int = binLo;
				while (b < binHi && b < fftRe.length)
				{
					var p:Float = fftRe[b] * fftRe[b] + fftIm[b] * fftIm[b];
					if (p > power) power = p;
					b++;
				}

				// sqrt(power) -> amplitude -> dB. (Using the raw power here is what made every bar pin to max.)
				var amp:Float = Math.sqrt(power) * ampNorm;
				var db:Float = 20 * Math.log(amp + 1e-9) / LN10;
				var value:Float = (db - minDb) / dbRange;
				if (value < 0) value = 0;
				else if (value > 1) value = 1;
				value *= value; // square for extra contrast so quiet bars stay low

				// Snap up instantly, decay smoothly.
				var last:Float = barValues[i];
				if (value < last)
					value = last + (value - last) * FlxMath.bound(elapsed * 12, 0, 1);

				barValues[i] = value;
				barPeaks[i] = Math.max(value, barPeaks[i] - elapsed * 0.5);
			}
		}
		catch (e:Dynamic)
		{
			fallback('exception:' + Std.string(e));
		}
	}

	function readSample(data:lime.utils.UInt8Array, byteOffset:Int, bitsPerSample:Int):Float
	{
		// Manual little-endian byte assembly: lime's UInt8Array has no getInt16/getInt32 instance helpers on native targets.
		switch (bitsPerSample)
		{
			case 16:
				if (byteOffset + 1 >= data.length) return 0;
				var raw:Int = data[byteOffset] | (data[byteOffset + 1] << 8);
				if (raw > 32767) raw -= 65536;
				return raw / 32767.0;

			case 32:
				if (byteOffset + 3 >= data.length) return 0;
				var value:Float = data[byteOffset]
					+ (data[byteOffset + 1] * 256)
					+ (data[byteOffset + 2] * 65536)
					+ (data[byteOffset + 3] * 16777216);
				if (value > 2147483647) value -= 4294967296;
				return value / 2147483647.0;

			case 8:
				if (byteOffset >= data.length) return 0;
				return (data[byteOffset] - 128) / 128.0;
		}
		return 0;
	}
	#end

	function applyToBars(elapsed:Float):Void
	{
		var energySum:Float = 0;

		for (i in 0...barCount)
		{
			var value:Float = barValues[i];
			var len:Float = value * maxBarLen;
			var peakLen:Float = barPeaks[i] * maxBarLen;
			var glowLen:Float = len * GLOW_LEN_SCALE + GLOW_LEN_ADD;

			// Dynamic rainbow: hue spread along the bars and flowing over time, brightness follows the level.
			var hue:Float = (i / barCount) * 360 + colorFlow;
			hue = hue - Math.floor(hue / 360) * 360;
			var col:FlxColor = FlxColor.fromHSB(hue, 0.85, 0.55 + value * 0.45);
			var glowCol:FlxColor = FlxColor.fromHSB(hue, 0.95, 1.0);

			var left:FlxSprite = leftBars[i];
			left.scale.x = len;
			left.x = 0;
			left.color = col;
			left.alpha = fade * BAR_ALPHA;

			var right:FlxSprite = rightBars[i];
			right.scale.x = len;
			right.x = FlxG.width - len;
			right.color = col;
			right.alpha = fade * BAR_ALPHA;

			var glowAlpha:Float = fade * GLOW_ALPHA * (0.25 + value * 0.75);

			var leftGlow:FlxSprite = leftGlows[i];
			leftGlow.scale.x = glowLen / GLOW_TEX_W;
			leftGlow.x = 0;
			leftGlow.color = glowCol;
			leftGlow.alpha = glowAlpha;

			var rightGlow:FlxSprite = rightGlows[i];
			rightGlow.scale.x = glowLen / GLOW_TEX_W;
			rightGlow.x = FlxG.width - glowLen;
			rightGlow.color = glowCol;
			rightGlow.alpha = glowAlpha;

			var leftPeak:FlxSprite = leftPeaks[i];
			leftPeak.x = Math.max(0, Math.min(peakLen, FlxG.width - 2) - 2);
			leftPeak.color = glowCol;
			leftPeak.alpha = barPeaks[i] > 0.02 ? fade * PEAK_ALPHA : 0;

			var rightPeak:FlxSprite = rightPeaks[i];
			rightPeak.x = FlxG.width - Math.min(peakLen, FlxG.width - 2);
			rightPeak.color = glowCol;
			rightPeak.alpha = leftPeak.alpha;

			energySum += value;
		}

		// Ambient halos pulse with the overall level and flow through the rainbow.
		avgEnergy = energySum / barCount;
		var haloLen:Float = maxBarLen * HALO_LEN_SCALE;
		var haloCol:FlxColor = FlxColor.fromHSB(colorFlow, 0.9, 1.0);
		var haloAlpha:Float = fade * HALO_ALPHA * (0.3 + avgEnergy * 0.7);

		leftHalo.scale.x = haloLen / haloBaseW;
		leftHalo.scale.y = FlxG.height / haloBaseH;
		leftHalo.x = 0;
		leftHalo.color = haloCol;
		leftHalo.alpha = haloAlpha;

		rightHalo.scale.x = haloLen / haloBaseW;
		rightHalo.scale.y = FlxG.height / haloBaseH;
		rightHalo.x = FlxG.width - haloLen;
		rightHalo.color = haloCol;
		rightHalo.alpha = haloAlpha;
	}

	/** Stops drawing and lets the audio source go. Called by `Fever.detach` and on state destroy. */
	public function destroySoft():Void
	{
		#if sys
		audioSource = null;
		#end
		running = false;
		paused = false;
		fade = 0;
		visible = false;
		if (instance == this) instance = null;
	}
}
