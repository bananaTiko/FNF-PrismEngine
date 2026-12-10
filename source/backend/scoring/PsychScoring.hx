package backend.scoring;

/**
 * The classic Psych rule set, and the default: 350 / 200 / 100 / 50 points per
 * rating, -10 per miss, and accuracy as the summed rating weights over the judged
 * taps.
 *
 * This mirrors `PlayState.popUpScore()` and `PlayState.RecalculateRating()` as they
 * stood before this class existed, so a save that never touched the new option plays
 * exactly as before. Ported from the Psych baseline; the shape follows
 * `MeguminBOT/FNF-PsychEngine` `source/backend/scoring/PsychScoring.hx`.
 */
class PsychScoring extends BaseScoreSystem
{
	static var POINTS:Map<String, Int> = ['sick' => 350, 'good' => 200, 'bad' => 100, 'shit' => 50];
	static inline var MISS_POINTS:Int = -10;

	var score:Int = 0;
	var weightSum:Float = 0;

	public function new()
	{
		super('psych', 'Psych');
	}

	override function resetRun():Void
	{
		score = 0;
		weightSum = 0;
	}

	override function onTap(rating:String, ratingMod:Float, diffMs:Float, combo:Int):Void
	{
		score += POINTS.exists(rating) ? POINTS[rating] : 50;
		weightSum += ratingMod;
	}

	override function onMissHit(combo:Int):Void
	{
		score += MISS_POINTS;
		// A miss adds nothing to the weight sum, but it does count in the denominator.
	}

	override function getScore():Int
	{
		// Not clamped: Psych has always let a bad run go below zero, and the HUD shows it.
		return score;
	}

	override function getAccuracy():Float
	{
		if (judged == 0) return -1;
		return clamp01(weightSum / judged);
	}
}
