package objects;

import backend.IconData;
import haxe.Json;

class HealthIcon extends FlxSprite
{
	public var sprTracker:FlxSprite;
	private var isPlayer:Bool = false;
	private var char:String = '';

	/**
	 * Optional `icons/<name>.json` (see `backend.IconData`). Null for every icon that does
	 * not ship one, which keeps the stock two-frame behaviour untouched.
	 */
	public var iconData:IconData = null;
	public var iconJsonPath:String = '';

	/**
	 * Settle styles for the beat punch, from PlusEngine's `HealthIconHud` (Old / NF / Codename).
	 * `Old` is the punch this engine always used, `Lerp` a slower settle with no overshoot, and
	 * `Spring` a damped spring that dips under 1 before it rests.
	 */
	public static var BOUNCE_MODES:Array<String> = ['Old', 'Lerp', 'Spring'];
	/** Scale the icon jumps to on every beat. */
	public static inline var BOUNCE_PUNCH:Float = 1.2;
	var bounceVelocity:Float = 0;

	// The parsed JSON, coped into plain values so the update loop never has to deal with
	// nullable typedef fields.
	var bopScaleX:Float = 0;
	var bopScaleY:Float = 0;
	var bopModulo:Int = 0;
	var bopSpeed:Float = 0;

	public function new(char:String = 'face', isPlayer:Bool = false, ?allowGPU:Bool = true)
	{
		super();
		this.isPlayer = isPlayer;
		changeIcon(char, allowGPU);
		scrollFactor.set();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (sprTracker != null)
			setPosition(sprTracker.x + sprTracker.width + 12, sprTracker.y - 30);

		if (iconData != null) updateFromIconData(elapsed);
	}

	private var iconOffsets:Array<Float> = [0, 0];
	/**
	 * Finds the icon for a character. Stage variants like `bf-car` or `mom-car` usually
	 * don't have their own art, so the suffix is dropped a piece at a time before falling
	 * back to the generic face.
	 */
	static function findIconImage(char:String):String
	{
		var candidate:String = char;
		while(candidate != null && candidate.length > 0)
		{
			var name:String = 'icons/' + candidate;
			if(Paths.fileExists('images/' + name + '.png', IMAGE)) return name;

			name = 'icons/icon-' + candidate; //Older versions of psych engine's support
			if(Paths.fileExists('images/' + name + '.png', IMAGE)) return name;

			var dash:Int = candidate.lastIndexOf('-');
			if(dash < 0) break;
			candidate = candidate.substr(0, dash);
		}
		return 'icons/icon-face'; //Prevents crash from missing icon
	}

	public function changeIcon(char:String, ?allowGPU:Bool = true) {
		if(this.char != char) {
			var name:String = findIconImage(char);
			
			var graphic = Paths.image(name, allowGPU);
			var iSize:Float = Math.round(graphic.width / graphic.height);
			loadGraphic(graphic, true, Math.floor(graphic.width / iSize), Math.floor(graphic.height));
			iconOffsets[0] = (width - 150) / iSize;
			iconOffsets[1] = (height - 150) / iSize;
			updateHitbox();

			animation.add(char, [for(i in 0...frames.frames.length) i], 0, false, isPlayer);
			animation.play(char);
			this.char = char;

			loadIconData(name, char);
			// With thresholds the icon is driven by health from the first frame, so start on
			// the lowest one instead of the stock frame 0.
			if(iconData != null && iconData.healthAnimations != null && iconData.healthAnimations.length > 0
				&& animation.getByName(iconData.healthAnimations[0].name) != null)
				animation.play(iconData.healthAnimations[0].name, true);

			if(char.endsWith('-pixel') || name.indexOf('-pixel') > -1)
				antialiasing = false;
			else
				antialiasing = ClientPrefs.data.antialiasing;
		}
	}

	/** Applies the beat punch. `PlayState.beatHit()` calls this instead of writing the scale. */
	public function bounce():Void
	{
		scale.set(BOUNCE_PUNCH, BOUNCE_PUNCH);
		bounceVelocity = 0;
		updateHitbox();
	}

	/**
	 * Settles the icon back to 1 after a punch, in the style the player picked.
	 * Replaces the hardcoded exponential lerp that `PlayState.updateIconsScale()` used.
	 */
	public function updateBounce(elapsed:Float, rate:Float = 1):Void
	{
		var value:Float = scale.x;
		if (value == 1 && scale.y == 1) return;

		var mode:String = (ClientPrefs.data != null) ? ClientPrefs.data.healthIconBounce : 'Old';
		switch (mode)
		{
			case 'Lerp':
				//Halved settle speed, straight toward 1: no bounce back past it.
				value = FlxMath.lerp(1, value, Math.exp(-elapsed * 4 * rate));

			case 'Spring':
				//Damped spring: it overshoots under 1 once, then rests.
				bounceVelocity += (1 - value) * 140 * elapsed * rate;
				bounceVelocity *= Math.exp(-16 * elapsed * rate);
				value += bounceVelocity * elapsed * rate;
				if (Math.abs(value - 1) < 0.002 && Math.abs(bounceVelocity) < 0.02)
				{
					value = 1;
					bounceVelocity = 0;
				}

			default:
				value = FlxMath.lerp(1, value, Math.exp(-elapsed * 9 * rate));
		}

		//The exponential lerp never lands on exactly 1, so snap the last 0.2% in the two
		//plain modes. Without it the icon kept rebuilding its hitbox every frame for the
		//rest of the song. Spring decides for itself, since it has to keep its momentum.
		if (mode != 'Spring' && Math.abs(value - 1) < 0.002) value = 1;

		scale.set(value, value);
		updateHitbox();
	}

	public var autoAdjustOffset:Bool = true;
	override function updateHitbox()
	{
		super.updateHitbox();
		if(autoAdjustOffset)
		{
			offset.x = iconOffsets[0];
			offset.y = iconOffsets[1];
		}
	}

	public function getCharacter():String {
		return char;
	}

	/**
	 * Looks for the icon's JSON next to its art (`images/icons/icon-bf.json`), then for the
	 * v-slice style `images/icons/bf.json`. A malformed file only logs a warning and leaves
	 * the classic behaviour in place.
	 */
	function loadIconData(imageName:String, character:String):Void
	{
		iconData = null;
		iconJsonPath = '';
		bopScaleX = bopScaleY = 0;
		bopModulo = 0;
		bopSpeed = 0;

		var candidates:Array<String> = [imageName + '.json'];
		if('icons/$character' != imageName) candidates.push('icons/$character.json');

		for(candidate in candidates)
		{
			if(!Paths.fileExists('images/$candidate', TEXT)) continue;

			try
			{
				var path:String = Paths.getPath('images/$candidate', TEXT);
				#if MODS_ALLOWED
				var raw:String = File.getContent(path);
				#else
				var raw:String = Assets.getText(path);
				#end

				iconData = Json.parse(raw);
				iconJsonPath = candidate;
				break;
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Bad icon JSON "$candidate": $e');
			}
		}

		if(iconData != null) normaliseIconData();
	}

	function normaliseIconData():Void
	{
		if(iconData.bopScale != null && iconData.bopScale.length > 1)
		{
			bopScaleX = iconData.bopScale[0];
			bopScaleY = iconData.bopScale[1];
			if(bopScaleX <= 0) bopScaleX = 1;
			if(bopScaleY <= 0) bopScaleY = 1;
		}

		if(iconData.bopModulo != null) bopModulo = iconData.bopModulo;
		if(iconData.speed != null) bopSpeed = iconData.speed;
		if(bopSpeed < 0) bopSpeed = 0;

		if(iconData.healthAnimations == null) return;

		// Health has to be walked from the bottom up, whichever order the file used.
		iconData.healthAnimations.sort(function(a, b) return Reflect.compare(a.percent, b.percent));
		buildHealthAnimations();
	}

	function buildHealthAnimations():Void
	{
		var frameCount:Int = (frames != null && frames.frames != null) ? frames.frames.length : 0;
		if(frameCount <= 0) return;

		for(i in 0...iconData.healthAnimations.length)
		{
			var entry = iconData.healthAnimations[i];
			if(entry == null || entry.name == null || entry.name.length == 0) continue;
			if(animation.getByName(entry.name) != null) continue;

			// One frame per animation on purpose: PlayState still writes `curFrame` on the
			// current animation every frame, and on a single-frame animation that write
			// clamps back to frame 0 instead of jumping to the wrong icon.
			animation.add(entry.name, [resolveFrameIndex(entry.name, i, frameCount)], 0, false);
		}
	}

	/**
	 * Psych icon sheets are "normal, losing, winning" left to right, so the usual names are
	 * matched to those frames and anything else falls back to its position in the list.
	 */
	static function resolveFrameIndex(name:String, index:Int, frameCount:Int):Int
	{
		switch(name.toLowerCase())
		{
			case 'normal', 'idle', 'neutral', 'default':
				return 0;
			case 'losing', 'lose', 'hurt', 'sad':
				return frameCount > 1 ? 1 : 0;
			case 'winning', 'win', 'happy', 'angry':
				return frameCount > 2 ? 2 : frameCount - 1;
		}
		return Std.int(Math.min(index, frameCount - 1));
	}

	function updateFromIconData(elapsed:Float):Void
	{
		updateBop(elapsed);

		var bar:Bar = (PlayState.instance != null) ? PlayState.instance.healthBar : null;
		if(bar == null || iconData.healthAnimations == null || iconData.healthAnimations.length == 0) return;

		// The player icon reads the bar as-is; the opponent's health is its mirror.
		var percent:Float = isPlayer ? bar.percent : (100 - bar.percent);

		var index:Int = 0;
		while(index + 1 < iconData.healthAnimations.length && percent >= iconData.healthAnimations[index + 1].percent) index++;
		while(index > 0 && percent < iconData.healthAnimations[index].percent) index--;

		var target:String = iconData.healthAnimations[index].name;
		if(animation.name != target && animation.getByName(target) != null) animation.play(target, true);
	}

	/**
	 * PlayState pops both icons to 1.2 on every beat and lerps them back on its own, so a
	 * JSON that wants a smaller pop, a slower cadence or a faster settle is applied as a
	 * correction here rather than by changing the PlayState that cannot be reached.
	 */
	function updateBop(elapsed:Float):Void
	{
		var changed:Bool = false;

		// PlayState's own beat counter is private, and Conductor is what feeds it anyway.
		var beat:Int = (Conductor.crochet > 0) ? Std.int(Conductor.songPosition / Conductor.crochet) : 0;
		if(bopModulo > 0 && beat % bopModulo != 0)
		{
			if(scale.x > 1 || scale.y > 1)
			{
				scale.set(1, 1);
				changed = true;
			}
		}
		else if(bopScaleX > 0 && (scale.x > bopScaleX || scale.y > bopScaleY))
		{
			scale.set(Math.min(scale.x, bopScaleX), Math.min(scale.y, bopScaleY));
			changed = true;
		}

		if(bopSpeed > 0)
		{
			//The exponential lerp never reaches 1, so snap it. Without the snap the icon
			//rebuilt its hitbox every frame for the whole song.
			var mult:Float = Math.exp(-elapsed * bopSpeed);
			var nx:Float = FlxMath.lerp(1, scale.x, mult);
			var ny:Float = FlxMath.lerp(1, scale.y, mult);
			if(Math.abs(nx - 1) < 0.002) nx = 1;
			if(Math.abs(ny - 1) < 0.002) ny = 1;
			if(nx != scale.x || ny != scale.y)
			{
				scale.set(nx, ny);
				changed = true;
			}
		}

		if(changed) updateHitbox();
	}
}
