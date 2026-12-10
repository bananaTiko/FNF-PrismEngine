package backend.scoring;

/**
 * Shared bookkeeping for the four scoring systems: how many taps were judged,
 * how many misses there were, and the running signed offset for the error readout.
 *
 * Subclasses only describe how a tap scores and how a miss scores; the counting
 * rules stay in one place so the systems cannot drift apart.
 */
class BaseScoreSystem implements ScoreSystem
{
	public var id(default, null):String;
	public var label(default, null):String;

	/** Taps and misses that fed the score, which is the accuracy denominator. */
	var judged:Int = 0;

	/** Misses, dropped holds and ghost taps. */
	var misses:Int = 0;

	var errorSum:Float = 0;
	var errorCount:Int = 0;

	function new(id:String, label:String)
	{
		this.id = id;
		this.label = label;
	}

	public function reset():Void
	{
		judged = 0;
		misses = 0;
		errorSum = 0;
		errorCount = 0;
		resetRun();
	}

	/** Clears the subclass counters. Called by `reset()`. */
	function resetRun():Void {}

	public function onHit(rating:String, ratingMod:Float, diffMs:Float, combo:Int, miss:Bool):Void
	{
		judged++;

		if (miss)
		{
			misses++;
			onMissHit(combo);
			return;
		}

		errorSum += diffMs;
		errorCount++;
		onTap(rating, ratingMod, diffMs, combo);
	}

	/** One counted tap. */
	function onTap(rating:String, ratingMod:Float, diffMs:Float, combo:Int):Void {}

	/** One counted miss. */
	function onMissHit(combo:Int):Void {}

	public function getScore():Int
	{
		return 0;
	}

	public function getAccuracy():Float
	{
		return judged == 0 ? -1 : 0;
	}

	public function getErrorMs():Float
	{
		return errorCount == 0 ? 0 : errorSum / errorCount;
	}

	/** Clamps a fraction to 0..1. Instance method: Haxe does not inherit statics. */
	inline function clamp01(value:Float):Float
	{
		return value < 0 ? 0 : (value > 1 ? 1 : value);
	}

	/** Absolute offset, rate-normalised by the caller. */
	inline function absOffset(diffMs:Float):Float
	{
		return diffMs < 0 ? -diffMs : diffMs;
	}
}
