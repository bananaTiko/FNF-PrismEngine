package backend.scoring;

/**
 * Registry for the pluggable scoring systems.
 *
 * One place maps the saved option value to a fresh system, so options, the
 * results readout and any future replay check all agree on the same four ids.
 */
class ScoreSystems
{
	/** Id used when nothing else is saved, and the fallback for unknown values. */
	public static inline var DEFAULT_ID:String = 'psych';

	/** Stable ids, index-aligned with `LABELS`. */
	public static var IDS(default, null):Array<String> = ['psych', 'wife3', 'osu', 'vslice'];

	/** Option labels, index-aligned with `IDS`. */
	public static var LABELS(default, null):Array<String> = ['Psych', 'Wife3', 'osu!mania', 'V-Slice'];

	/** @return A copy of the id list, for an options row. */
	public static function ids():Array<String>
	{
		return IDS.copy();
	}

	/** @return A copy of the label list, for an options row. */
	public static function labels():Array<String>
	{
		return LABELS.copy();
	}

	/**
	 * Turns a saved value into a known id. Accepts an id, a label, or the upstream
	 * `osu_mania` spelling.
	 *
	 * @param value The saved option value, possibly null.
	 * @return A known id, or `DEFAULT_ID`.
	 */
	public static function normalize(value:String):String
	{
		if (value == null || value.length == 0) return DEFAULT_ID;

		var byLabel:Int = LABELS.indexOf(value);
		if (byLabel >= 0) return IDS[byLabel];

		var byId:Int = IDS.indexOf(value);
		if (byId >= 0) return IDS[byId];

		if (value == 'osu_mania' || value == 'osu!mania') return 'osu';

		return DEFAULT_ID;
	}

	/**
	 * Builds a fresh system for a song.
	 *
	 * @param id The saved id or label.
	 * @return The new system; an unknown id gives Psych.
	 */
	public static function create(id:String):ScoreSystem
	{
		return switch (normalize(id))
		{
			case 'wife3': new Wife3Scoring();
			case 'osu': new OsuManiaScoring();
			case 'vslice': new VSliceScoring();
			default: new PsychScoring();
		}
	}
}
