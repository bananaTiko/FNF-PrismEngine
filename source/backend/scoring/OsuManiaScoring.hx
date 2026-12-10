package backend.scoring;

/**
 * osu!mania scoring, from the current osu! (lazer) `ManiaScoreProcessor`:
 *
 *     score = 150000 * comboProgress + 850000 * pow(acc, 2 + 2 * acc)
 *
 * with the logarithmic combo multiplier `clamp(log4(combo + 1), 0.5, log4(400))`
 * applied to each hit's base value. Base values are 305 / 300 / 200 / 100 / 50 / 0.
 *
 * The tap's judgement comes from its offset through the OD hit windows, so the
 * system judges its own timing even though the popup art still comes from the
 * engine rating. Windows use lazer's three-point difficulty range, floored and
 * offset by 0.5 ms, at `od` (0..10).
 *
 * Ported from `MeguminBOT/FNF-PsychEngine` `source/backend/scoring/OsuManiaScoring.hx`.
 * The reference reads `ClientPrefs.osuOD`; this class takes the OD in the
 * constructor instead, defaulting to 8, and the caller can pass a pref later.
 */
class OsuManiaScoring extends BaseScoreSystem
{
	static var BASE_VALUES:Array<Int> = [305, 300, 200, 100, 50, 0];
	static var RANGE_LO:Array<Float> = [22.4, 64.0, 97.0, 127.0, 151.0, 188.0];
	static var RANGE_MID:Array<Float> = [19.4, 49.0, 82.0, 112.0, 136.0, 173.0];
	static var RANGE_HI:Array<Float> = [13.9, 34.0, 67.0, 97.0, 121.0, 158.0];

	static inline var MAX_BASE:Float = 305.0;
	static inline var COMBO_BASE:Float = 4.0;

	var windows:Array<Float> = [19.5, 49.5, 82.5, 112.5, 136.5, 173.5];
	var comboCapLog:Float = 0;

	var baseSum:Float = 0;
	var maxBaseSum:Float = 0;
	var comboPortion:Float = 0;
	var maxComboPortion:Float = 0;
	var combo:Int = 0;
	var idealCombo:Int = 0;

	public function new(?od:Float = 8.0)
	{
		super('osu', 'osu!mania');
		if (od < 0) od = 0;
		if (od > 10) od = 10;

		for (i in 0...windows.length)
			windows[i] = Math.floor(difficultyRange(od, RANGE_LO[i], RANGE_MID[i], RANGE_HI[i])) + 0.5;

		comboCapLog = Math.log(400) / Math.log(COMBO_BASE);
	}

	/** osu!'s three-point range: mid at difficulty 5, lerped to lo and hi at the ends. */
	static inline function difficultyRange(difficulty:Float, lo:Float, mid:Float, hi:Float):Float
	{
		return difficulty > 5 ? mid + (hi - mid) * (difficulty - 5) / 5 : mid - (mid - lo) * (5 - difficulty) / 5;
	}

	inline function comboMultiplier(value:Int):Float
	{
		var m:Float = Math.log(value + 1) / Math.log(COMBO_BASE);
		return m < 0.5 ? 0.5 : (m > comboCapLog ? comboCapLog : m);
	}

	/** Index into `BASE_VALUES` for an absolute offset. */
	function judge(absMs:Float):Int
	{
		for (i in 0...5)
			if (absMs <= windows[i]) return i;
		return 5;
	}

	/** Folds one judged object into the score state. */
	function apply(base:Float, breaksCombo:Bool):Void
	{
		baseSum += base;
		maxBaseSum += MAX_BASE;

		if (breaksCombo)
			combo = 0;
		else
		{
			combo++;
			comboPortion += base * comboMultiplier(combo);
		}

		idealCombo++;
		maxComboPortion += MAX_BASE * comboMultiplier(idealCombo);
	}

	override function resetRun():Void
	{
		baseSum = 0;
		maxBaseSum = 0;
		comboPortion = 0;
		maxComboPortion = 0;
		combo = 0;
		idealCombo = 0;
	}

	override function onTap(rating:String, ratingMod:Float, diffMs:Float, combo:Int):Void
	{
		var idx:Int = judge(absOffset(diffMs));
		apply(BASE_VALUES[idx], idx == 5);
	}

	override function onMissHit(combo:Int):Void
	{
		apply(0, true);
	}

	override function getScore():Int
	{
		if (maxBaseSum <= 0) return 0;

		var acc:Float = baseSum / maxBaseSum;
		var comboProgress:Float = maxComboPortion > 0 ? comboPortion / maxComboPortion : 0;
		return Math.round(150000 * comboProgress + 850000 * Math.pow(acc, 2 + 2 * acc));
	}

	override function getAccuracy():Float
	{
		if (maxBaseSum <= 0) return -1;
		return clamp01(baseSum / maxBaseSum);
	}
}
