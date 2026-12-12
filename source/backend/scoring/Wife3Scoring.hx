package backend.scoring;

/**
 * Etterna scoring: Wife3 points per tap, judged by the engine's own windows.
 *
 * Every tap earns `Wife3.wife3(|offset|, ts)` points on the max = 2 scale, a miss
 * costs 5.5 points, and a dropped hold costs 4.5. The displayed score is the wife
 * percent scaled to 1,000,000, as Etterna and the reference engine show it.
 *
 * Ported from `MeguminBOT/FNF-PsychEngine` `source/backend/scoring/Wife3Scoring.hx`.
 * The reference picks the timescale from a J1..J9 preference this engine does not
 * have yet, so the constructor takes it instead and defaults to J4 (1.0).
 */
class Wife3Scoring extends BaseScoreSystem
{
	var timescale:Float = 1.0;
	var points:Float = 0;
	var taps:Int = 0;

	public function new(?timescale:Float = 1.0)
	{
		super('wife3', 'Wife3');
		this.timescale = timescale <= 0 ? 1.0 : timescale;
	}

	override function resetRun():Void
	{
		points = 0;
		taps = 0;
	}

	override function onTap(rating:String, ratingMod:Float, diffMs:Float, combo:Int):Void
	{
		points += Wife3.wife3(absOffset(diffMs), timescale);
		taps++;
	}

	override function onMissHit(combo:Int):Void
	{
		points += Wife3.MISS_WEIGHT;
		taps++;
	}

	/** Unclamped wife fraction, which can go below zero on a bad run. */
	public function getRawAccuracy():Float
	{
		return taps == 0 ? -1 : points / (Wife3.MAX_POINTS * taps);
	}

	override function getScore():Int
	{
		var acc:Float = getRawAccuracy();
		if (acc <= 0) return 0;
		return Math.round(clamp01(acc) * 1000000);
	}

	override function getAccuracy():Float
	{
		// -1 means "nothing judged yet" to every caller. A bad run can push the wife
		// fraction below zero, and that is a real accuracy of 0, not missing data:
		// returning -1 there made the HUD fall back to the engine's own percentage.
		var acc:Float = getRawAccuracy();
		return taps == 0 ? -1 : clamp01(acc);
	}
}
