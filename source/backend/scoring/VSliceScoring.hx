package backend.scoring;

/**
 * V-Slice (Funkin') PBOT1 scoring.
 *
 * Each tap scores the sigmoid of its offset: 500 points inside 5 ms, then
 * `500 * (1 - 1 / (1 + e^(-0.080 * (|offset| - 54.99)))) + 9` truncated to an int,
 * and a miss costs 100. Accuracy is V-Slice "completion":
 * `clamp((sick + good - misses) / judged, 0, 1)`.
 *
 * Ported from `MeguminBOT/FNF-PsychEngine` `source/backend/scoring/VSliceScoring.hx`,
 * which follows FunkinCrew/Funkin `funkin/play/scoring/Scoring.hx`.
 */
class VSliceScoring extends BaseScoreSystem
{
	static inline var SICK_MS:Float = 45.0;
	static inline var GOOD_MS:Float = 90.0;
	static inline var BAD_MS:Float = 135.0;
	static inline var SHIT_MS:Float = 160.0;

	static inline var MAX_SCORE:Int = 500;
	static inline var MIN_SCORE:Float = 9.0;
	static inline var MISS_SCORE:Int = -100;
	static inline var PERFECT_THRESHOLD:Float = 5.0;
	static inline var SCORING_OFFSET:Float = 54.99;
	static inline var SCORING_SLOPE:Float = 0.080;

	var score:Int = 0;
	var taps:Int = 0;
	var missesHere:Int = 0;
	var sicks:Int = 0;
	var goods:Int = 0;

	public function new()
	{
		super('vslice', 'V-Slice');
	}

	override function resetRun():Void
	{
		score = 0;
		taps = 0;
		missesHere = 0;
		sicks = 0;
		goods = 0;
	}

	/** PBOT1 tap score for an absolute offset. */
	public static function scoreNote(absMs:Float):Int
	{
		if (absMs > SHIT_MS) return MISS_SCORE;
		if (absMs < PERFECT_THRESHOLD) return MAX_SCORE;

		var factor:Float = 1.0 - (1.0 / (1.0 + Math.exp(-SCORING_SLOPE * (absMs - SCORING_OFFSET))));
		return Std.int(MAX_SCORE * factor + MIN_SCORE);
	}

	override function onTap(rating:String, ratingMod:Float, diffMs:Float, combo:Int):Void
	{
		var abs:Float = absOffset(diffMs);
		score += scoreNote(abs);
		taps++;

		if (abs <= SICK_MS)
			sicks++;
		else if (abs <= GOOD_MS)
			goods++;
	}

	override function onMissHit(combo:Int):Void
	{
		score += MISS_SCORE;
		taps++;
		missesHere++;
	}

	override function getScore():Int
	{
		return score < 0 ? 0 : score;
	}

	override function getAccuracy():Float
	{
		if (taps == 0) return -1;
		return clamp01((sicks + goods - missesHere) / taps);
	}
}
