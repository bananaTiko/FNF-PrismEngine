package backend.scoring;

/**
 * One scoring rule set: how a judged tap becomes points, and how those points
 * become a score and an accuracy.
 *
 * Judging (hit windows, popup art, judgements) stays where it is in `PlayState`;
 * a system is told about a hit that already has a rating. This keeps `ratingsData`,
 * `Conductor.judgeNote` and every script that reads them untouched, while the
 * player can still pick a different scoring rule in Options.
 *
 * A system is built per song through `ScoreSystems.create()` and never shared, so
 * no state leaks between runs.
 */
interface ScoreSystem
{
	/** Stable save key, for example `'psych'`. */
	public var id(default, null):String;

	/** Name for the options row and any future results screen. */
	public var label(default, null):String;

	/** Clears every counter for a new song. */
	public function reset():Void;

	/**
	 * Folds one tap or one miss into the running state.
	 *
	 * @param rating The engine rating name: `sick`, `good`, `bad`, `shit`.
	 * @param ratingMod The rating's accuracy weight, 0..1.
	 * @param diffMs The signed hit offset in ms, already divided by the playback rate. Negative is early.
	 * @param combo The combo before this hit, as `PlayState.combo` holds it.
	 * @param miss True for a miss, which has no offset.
	 */
	public function onHit(rating:String, ratingMod:Float, diffMs:Float, combo:Int, miss:Bool):Void;

	/** @return The running score. */
	public function getScore():Int;

	/** @return Accuracy in 0..1, or -1 when nothing was judged yet. */
	public function getAccuracy():Float;

	/** @return Mean signed offset in ms over the taps that carried one, 0 when unknown. */
	public function getErrorMs():Float;
}
