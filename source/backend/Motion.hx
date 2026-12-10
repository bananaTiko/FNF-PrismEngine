package backend;

/**
 * One place every cosmetic movement asks about before it plays.
 *
 * Before this class the "reduce motion" idea lived in each site: camera zooms
 * checked `camZooms`, shakes checked `screenShake`, menu tweens checked nothing.
 * A stage or a mod could then shake the screen with every option switched off.
 * `reducedMotion` is the master switch, and the older options still refine it,
 * so existing saves behave the same until the new row is turned on.
 */
class Motion
{
	/** True when the player asked for a still game. Safe before the save is loaded. */
	public static inline function reduced():Bool
	{
		return ClientPrefs.data != null && ClientPrefs.data.reducedMotion == true;
	}

	/** Camera zooms (beat bops) are allowed. */
	public static inline function zooms():Bool
	{
		return !reduced() && ClientPrefs.data.camZooms;
	}

	/** Screen and camera shakes are allowed. */
	public static inline function shake():Bool
	{
		return !reduced() && ClientPrefs.data.screenShake;
	}

	/** Menu sliders, flickers and other decorative tweens are allowed. */
	public static inline function tweens():Bool
	{
		return !reduced();
	}

	/**
	 * Multiplier for a movement amount. Use it where an amount is passed in,
	 * so the call sites keep their tuning and reduce to nothing here.
	 */
	public static function amount(value:Float):Float
	{
		return reduced() ? 0 : value;
	}

	/** Duration for a decorative tween: 0 when motion is reduced, so it snaps. */
	public static function duration(value:Float):Float
	{
		return reduced() ? 0 : value;
	}
}
