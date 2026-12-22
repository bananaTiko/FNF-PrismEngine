package objects.visualizers;

import backend.Conductor;
import flixel.FlxG;
import flixel.math.FlxMath;
#if sys
import lime.media.AudioSource;
import lime.utils.UInt8Array;
#end

/**
 * The FFT side of the visualizers in this folder: reads the decoded PCM of whichever song is
 * playing, runs a small radix-2 FFT and hands out smoothed 0..1 band levels that a bar, line
 * or polygon can draw.
 *
 * It does this itself instead of using `funkin.vis`, so the bars react with any version of that
 * haxelib (and with none installed). The newer `funkin.vis` only works on native with Lime's
 * miniaudio backend, which Lime 8.1.2 does not have: there every level came back 0 and the bars
 * stopped moving. This reads `AudioSource.buffer.data`, the same decoded PCM the old analyzer
 * used, which Lime 8.1.2 always keeps on native.
 *
 * When the PCM cannot be read (paused, HTML5, a future Flixel change) a beat driven wave takes
 * over, so the visualizer still moves with the music instead of freezing.
 */
class SpectrumSource
{
	public var sound(default, set):FlxSound;
	public var bandCount(default, null):Int;
	/** How quickly a band follows its target, 0..1 per frame. Lower is smoother. */
	public var smoothing:Float = 0.35;

	public var levels:Array<Float> = [];

	static inline var LN10:Float = 2.302585092994046;
	static inline var FFT_N:Int = 1024;
	static inline var HALF:Int = Std.int(FFT_N / 2);
	static inline var MIN_FREQ:Float = 50;
	static inline var MAX_FREQ:Float = 12000;
	static inline var MIN_DB:Float = -70;
	static inline var MAX_DB:Float = -8;

	#if sys
	var audioSource:AudioSource = null;
	var fftRe:Array<Float> = [];
	var fftIm:Array<Float> = [];
	var windowData:Array<Float> = [];
	#end

	var fakeTime:Float = 0;
	var beatPulse:Float = 0;
	var lastBeat:Int = -1;
	var warnedFallback:Bool = false;

	public function new(?sound:FlxSound, bandCount:Int = 16, smoothing:Float = 0.35)
	{
		//A caller asking for 0 bands would build an analyzer that can never produce a level
		if (bandCount < 1) bandCount = 1;
		this.bandCount = bandCount;
		this.smoothing = smoothing;
		for (i in 0...bandCount)
			levels.push(0.0);
		#if sys
		fftRe.resize(FFT_N);
		fftIm.resize(FFT_N);
		windowData.resize(FFT_N);
		for (i in 0...FFT_N)
			windowData[i] = 0.42 - 0.50 * Math.cos(2 * Math.PI * i / (FFT_N - 1)) + 0.08 * Math.cos(4 * Math.PI * i / (FFT_N - 1));
		#end
		this.sound = sound;
	}

	function set_sound(value:FlxSound):FlxSound
	{
		sound = value;
		#if sys
		audioSource = null; //a new track means a new channel
		#end
		return sound;
	}

	/** Forget the cached audio source, so the next update binds to the current one again. */
	public function reset():Void
	{
		#if sys
		audioSource = null;
		#end
	}

	/** Call once per frame. Returns `levels`, one value per band, lowest frequency first. */
	public function update(elapsed:Float):Array<Float>
	{
		var blend:Float = FlxMath.bound(smoothing, 0, 1);
		var track:FlxSound = sound != null ? sound : FlxG.sound.music;

		#if sys
		if (readSpectrum(track, blend))
			return levels;
		#end

		updateFallback(track, elapsed, blend);
		return levels;
	}

	public function destroy():Void
	{
		#if sys
		audioSource = null;
		#end
	}

	#if sys
	/** Fills `levels` from the track's live PCM. Returns false when no PCM can be read. */
	function readSpectrum(track:FlxSound, blend:Float):Bool
	{
		if (track == null)
			return false;

		try
		{
			@:privateAccess
			{
				if (track._channel != null)
					audioSource = track._channel.__audioSource;
				else
					audioSource = null;
			}

			if (audioSource == null || audioSource.buffer == null || audioSource.buffer.data == null)
				return false;

			var buffer = audioSource.buffer;
			var bitsPerSample:Int = buffer.bitsPerSample;
			var bytesPerSample:Int = Std.int(bitsPerSample / 8);
			var channels:Int = buffer.channels;
			var bytesPerFrame:Int = bytesPerSample * channels;
			if (bytesPerFrame <= 0 || buffer.sampleRate <= 0)
				return false;

			var data:UInt8Array = buffer.data;
			var totalFrames:Int = Std.int(data.length / bytesPerFrame);
			if (totalFrames <= 0)
				return false;

			var startFrame:Int = Std.int((track.time / 1000.0) * buffer.sampleRate);
			if (startFrame < 0) startFrame = 0;
			if (startFrame >= totalFrames)
				return false;

			for (i in 0...FFT_N)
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

			// Radix-2 FFT, in place.
			var j:Int = 0;
			var nMinusOne:Int = FFT_N - 1;
			for (i in 0...nMinusOne)
			{
				if (i < j)
				{
					var tr:Float = fftRe[i]; fftRe[i] = fftRe[j]; fftRe[j] = tr;
					var ti:Float = fftIm[i]; fftIm[i] = fftIm[j]; fftIm[j] = ti;
				}
				var k:Int = HALF;
				while (k <= j)
				{
					j -= k;
					k = Std.int(k / 2);
				}
				j += k;
			}

			var len:Int = 2;
			while (len <= FFT_N)
			{
				var ang:Float = -2 * Math.PI / len;
				var halfLen:Int = Std.int(len / 2);
				var blockCount:Int = Std.int(FFT_N / len);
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

			// Map bins onto logarithmically spaced bands. The maths matches FeverVisualizer's.
			var ampNorm:Float = 2.0 / FFT_N;
			var ratio:Float = MAX_FREQ / MIN_FREQ;
			var dbRange:Float = MAX_DB - MIN_DB;
			var sampleRate:Float = buffer.sampleRate;

			for (i in 0...bandCount)
			{
				var freqLo:Float = MIN_FREQ * Math.pow(ratio, i / bandCount);
				var freqHi:Float = MIN_FREQ * Math.pow(ratio, (i + 1) / bandCount);
				var binLo:Int = Std.int(freqLo * FFT_N / sampleRate);
				var binHi:Int = Std.int(freqHi * FFT_N / sampleRate) + 1;
				if (binLo < 1) binLo = 1;
				if (binHi > HALF) binHi = HALF;
				if (binHi <= binLo) binHi = binLo + 1;

				var power:Float = 0;
				var b:Int = binLo;
				while (b < binHi && b < HALF)
				{
					var p:Float = fftRe[b] * fftRe[b] + fftIm[b] * fftIm[b];
					if (p > power) power = p;
					b++;
				}

				var amp:Float = Math.sqrt(power) * ampNorm;
				var db:Float = 20 * Math.log(amp + 1e-9) / LN10;
				var value:Float = (db - MIN_DB) / dbRange;
				if (value < 0) value = 0;
				else if (value > 1) value = 1;
				value *= value; // extra contrast so quiet bands stay low

				levels[i] = FlxMath.lerp(levels[i], value, blend);
			}
			return true;
		}
		catch (e:Dynamic)
		{
			if (!warnedFallback)
			{
				warnedFallback = true;
				FlxG.log.warn('SpectrumSource: cannot read PCM (' + Std.string(e) + ') - using beat driven fallback.');
			}
			return false;
		}
	}

	static function readSample(data:UInt8Array, byteOffset:Int, bitsPerSample:Int):Float
	{
		// Manual little-endian byte assembly: lime's UInt8Array has no getInt16/getInt32 helpers on native.
		switch (bitsPerSample)
		{
			case 16:
				if (byteOffset + 1 >= data.length) return 0;
				var raw:Int = data[byteOffset] | (data[byteOffset + 1] << 8);
				if (raw > 32767) raw -= 65536;
				return raw / 32767.0;

			case 24:
				if (byteOffset + 2 >= data.length) return 0;
				var raw24:Int = data[byteOffset] | (data[byteOffset + 1] << 8) | (data[byteOffset + 2] << 16);
				if (raw24 > 8388607) raw24 -= 16777216;
				return raw24 / 8388607.0;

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

	/** Beat driven shape used when the PCM is unavailable (or on targets without PCM access). */
	function updateFallback(track:FlxSound, elapsed:Float, blend:Float):Void
	{
		var beat:Int = Conductor.crochet > 0 ? Std.int(Math.max(Conductor.songPosition, 0) / Conductor.crochet) : -1;
		if (beat != lastBeat)
		{
			lastBeat = beat;
			beatPulse = 1;
		}
		beatPulse = Math.max(0, beatPulse - elapsed * 2.5);

		var playing:Bool = track != null && track.playing;
		if (playing)
			fakeTime += elapsed;

		for (i in 0...bandCount)
		{
			var target:Float = 0;
			if (playing)
			{
				var phase:Float = fakeTime * (2.0 + i * 0.25) + i * 0.7;
				var wave:Float = Math.sin(phase) * 0.5 + 0.5;
				var energy:Float = Math.pow(1 - i / bandCount, 1.2);
				target = energy * (0.35 + wave * 0.45) * (0.5 + beatPulse * 0.5);
			}
			levels[i] = FlxMath.lerp(levels[i], target, blend);
		}
	}
}
