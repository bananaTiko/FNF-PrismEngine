package backend.scoring;

/**
 * Etterna's Wife3 tap curve.
 *
 * Full points inside the "ridiculous" window, an error-function falloff to the zero
 * point, then a straight line down to the miss weight at the boo bound. Points are on
 * Etterna's internal max = 2 scale, so a percent is the sum over `MAX_POINTS * taps`.
 *
 * Ported from `MeguminBOT/FNF-PsychEngine` `source/backend/scoring/Wife3.hx`, which
 * follows Etterna (MIT, github.com/etternagame/etterna) and its `Wife.h`.
 */
class Wife3
{
	/** Value of one perfect tap. */
	public static inline var MAX_POINTS:Float = 2.0;

	/** Points for a missed note. */
	public static inline var MISS_WEIGHT:Float = -5.5;

	/** Points for dropping a held sustain. */
	public static inline var HOLD_DROP_WEIGHT:Float = -4.5;

	/** Judge timescales J1..J9. Index 3 is J4, the competitive standard. */
	public static var JUDGE_TS(default, null):Array<Float> = [1.50, 1.33, 1.16, 1.00, 0.84, 0.66, 0.50, 0.33, 0.20];

	/** Timescale for a judge number in 1..9, clamped. J4 gives 1.0. */
	public static function judgeTimescale(judge:Int):Float
	{
		if (judge < 1) judge = 1;
		if (judge > 9) judge = 9;
		return JUDGE_TS[judge - 1];
	}

	/**
	 * The curve itself.
	 *
	 * @param maxms Absolute offset in ms.
	 * @param ts Judge timescale, 1.0 at J4.
	 * @return Points on the max = 2 scale, down to `MISS_WEIGHT`.
	 */
	public static function wife3(maxms:Float, ts:Float):Float
	{
		if (ts <= 0) ts = 1.0;

		var ridic:Float = 5.0 * ts;
		if (maxms <= ridic) return MAX_POINTS;

		var tsPow:Float = Math.pow(ts, 0.75);
		var zero:Float = 65.0 * tsPow;
		var dev:Float = 22.7 * tsPow;
		if (maxms <= zero) return MAX_POINTS * erf((zero - maxms) / dev);

		var maxBoo:Float = 180.0 * ts;
		if (maxms <= maxBoo) return (maxms - zero) * MISS_WEIGHT / (maxBoo - zero);

		return MISS_WEIGHT;
	}

	/**
	 * Error function, to about 1.5e-7. Etterna uses its maths library here; this keeps
	 * the class free of dependencies.
	 */
	public static function erf(x:Float):Float
	{
		var sign:Float = x < 0 ? -1 : 1;
		var ax:Float = x < 0 ? -x : x;
		var t:Float = 1 / (1 + 0.3275911 * ax);
		var poly:Float = ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t;
		return sign * (1 - poly * Math.exp(-ax * ax));
	}
}
