package debug;

import flixel.FlxG;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.system.System;

/**
	The FPS class provides an easy-to-use monitor to display
	the current frame rate of an OpenFL project
**/
class FPSCounter extends TextField
{
	/**
		The current frame rate, expressed using frames-per-second
	**/
	public var currentFPS(default, null):Int;

	/**
		The current memory usage (WARNING: this is NOT your total program memory usage, rather it shows the garbage collector memory)
	**/
	public var memoryMegas(get, never):Float;

	// The last second of frame timestamps as a ring buffer. Dropping an expired sample moves
	// the read cursor instead of shifting the array, so a steady frame costs one store and one
	// cursor bump; the array only ever wraps, it is never rebuilt.
	@:noCompletion private var times:Array<Float>;
	@:noCompletion private var capacity:Int = 0;
	@:noCompletion private var writeIndex:Int = 0;
	@:noCompletion private var readIndex:Int = 0;
	@:noCompletion private var frameCount:Int = 0;

	static inline var WINDOW_MS:Float = 1000;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0x000000)
	{
		super();

		this.x = x;
		this.y = y;

		currentFPS = 0;
		selectable = false;
		mouseEnabled = false;
		defaultTextFormat = new TextFormat("_sans", 14, color);
		autoSize = LEFT;
		multiline = true;
		text = "FPS: ";

		// One second of frames at the target rate, plus slack for a burst above it.
		capacity = FlxG.updateFramerate * 2 + 8;
		if(capacity < 32) capacity = 32;
		times = [];
		for (i in 0...capacity) times.push(0);
	}

	var deltaTimeout:Float = 0.0;

	// Event Handlers
	private override function __enterFrame(deltaTime:Float):Void
	{
		pushFrame(haxe.Timer.stamp() * 1000);

		// prevents the overlay from updating every frame, why would you need to anyways @crowplexus
		if (deltaTimeout < 50) {
			deltaTimeout += deltaTime;
			return;
		}

		currentFPS = frameCount < FlxG.updateFramerate ? frameCount : FlxG.updateFramerate;

		updateText();
		deltaTimeout = 0.0;
	}

	function pushFrame(now:Float):Void
	{
		if(frameCount == capacity)
		{
			if(times[readIndex] < now - WINDOW_MS)
			{
				// Full of expired samples: the oldest is overwritten, one cursor bump, no memmove.
				readIndex = (readIndex + 1) % capacity;
				frameCount--;
			}
			else
			{
				// Every sample is still inside the window, so the frame rate is higher than the
				// buffer was sized for (the frame rate option went up). Grow once for both.
				growWindow();
			}
		}

		times[writeIndex] = now;
		writeIndex = (writeIndex + 1) % capacity;
		frameCount++;

		// Anything that fell out of the one second window is dropped by advancing the read
		// cursor. Each sample is skipped once, so this stays O(1) amortised per frame.
		var oldestAllowed:Float = now - WINDOW_MS;
		while(frameCount > 0 && times[readIndex] < oldestAllowed)
		{
			readIndex = (readIndex + 1) % capacity;
			frameCount--;
		}
	}

	function growWindow():Void
	{
		var grown:Array<Float> = [];
		var i:Int = 0;
		while(i < frameCount)
		{
			grown.push(times[(readIndex + i) % capacity]);
			i++;
		}

		capacity *= 2;
		readIndex = 0;
		writeIndex = frameCount;
		while(grown.length < capacity) grown.push(0);
		times = grown;
	}

	public dynamic function updateText():Void { // so people can override it in hscript
		text = Language.getPhrase('debug_fps', 'FPS: {1}', [currentFPS])
		+ '\nMemory: ${flixel.util.FlxStringUtil.formatBytes(memoryMegas)}';

		textColor = 0xFFFFFFFF;
		if (currentFPS < FlxG.drawFramerate * 0.5)
			textColor = 0xFFFF0000;
	}

	inline function get_memoryMegas():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
}
