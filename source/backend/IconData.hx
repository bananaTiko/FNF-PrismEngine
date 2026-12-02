package backend;

/** One health threshold: the animation to show once the icon's health percent reaches `percent`. */
typedef IconHealthAnimation = {
	var name:String;
	var percent:Float;
}

/**
 * Optional `icons/<name>.json`, read next to a health icon's art.
 *
 * Everything is optional: a file can set only the bopping fields, only the health
 * thresholds, or both. A missing file (or field) leaves Psych's classic behaviour alone -
 * frame 0 normally, frame 1 once the player drops under 20% / the opponent goes over 80%.
 *
 * ```json
 * {
 * 	"bopScale": [1.15, 1.15],
 * 	"bopModulo": 2,
 * 	"speed": 9,
 * 	"healthAnimations": [
 * 		{"name": "normal", "percent": 0},
 * 		{"name": "losing", "percent": 20},
 * 		{"name": "winning", "percent": 80}
 * 	]
 * }
 * ```
 *
 * `name` is both the animation name and, through a small set of aliases plus the entry's
 * position, the frame of the icon sheet it plays: Psych icons are horizontal sheets of
 * "normal, losing, winning" frames.
 */
typedef IconData = {
	/** Pop size instead of the fixed 1.2 that PlayState applies on every beat. */
	@:optional var bopScale:Array<Float>;
	/** Pops once every N beats instead of every beat. */
	@:optional var bopModulo:Null<Int>;
	/** Extra settle speed on top of the lerp PlayState already runs. */
	@:optional var speed:Null<Float>;
	@:optional var healthAnimations:Array<IconHealthAnimation>;
}
