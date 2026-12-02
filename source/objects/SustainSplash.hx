package objects;

import flixel.math.FlxRect;
import openfl.display.BitmapData;

/**
 * The splash that sits on a receptor while its hold is being sung.
 *
 * With `noteSplashes/holdSplash` sparrow art (the `start` / `hold` / `end` frame prefixes this
 * feature uses) the atlas animation plays, drawn clipped to the receptor's own slot so art
 * larger than a receptor cannot spill into the neighbouring lanes. Without that art it falls
 * back to a generated soft glow, so holds still read as splashing without shipping new images.
 * `ClientPrefs.data.susSplashAlpha` drives the opacity, and the splash disappears as soon as
 * its receptor leaves the `static` frame (hold dropped or released early).
 */
class SustainSplash extends FlxSprite
{
	/** Only worth a log line once, however many holds a chart spawns. */
	static var warnedMissingArt:Bool = false;

	public var strumNote:StrumNote;
	public var hasArt(default, null):Bool = false;
	public var finished(default, null):Bool = false;

	var holdTimer:FlxTimer;

	public function new()
	{
		super();

		var atlas = Paths.getSparrowAtlas('noteSplashes/holdSplash');
		if (atlas != null)
		{
			frames = atlas;
			if (hasPrefix('start') && hasPrefix('hold'))
			{
				animation.addByPrefix('start', 'start', 16, false);
				animation.addByPrefix('hold', 'hold', 20, true);
				if (hasPrefix('end'))
					animation.addByPrefix('end', 'end', 24, false);
				hasArt = true;
				antialiasing = ClientPrefs.data.antialiasing;
			}
		}

		if (!hasArt)
		{
			if (atlas != null && !warnedMissingArt)
			{
				warnedMissingArt = true;
				FlxG.log.warn('noteSplashes/holdSplash has no "start"/"hold" frames, using the generated hold glow instead');
			}
			frames = null;
			loadGraphic(makeGlow(64));
			antialiasing = true;
		}
	}

	/** A soft round glow. A 1px dot scaled up would just be a rectangle. */
	static function makeGlow(size:Int):BitmapData
	{
		var bmd:BitmapData = new BitmapData(size, size, true, 0x00000000);
		var half:Float = size / 2;

		for (y in 0...size)
		{
			for (x in 0...size)
			{
				var dx:Float = (x - half + 0.5) / half;
				var dy:Float = (y - half + 0.5) / half;
				var dist:Float = Math.sqrt(dx * dx + dy * dy);
				if (dist >= 1) continue;

				var falloff:Float = (1 - dist) * (1 - dist);
				var alpha:Int = Std.int(255 * falloff);
				bmd.setPixel32(x, y, (alpha << 24) | 0xFFFFFF);
			}
		}
		return bmd;
	}

	function hasPrefix(prefix:String):Bool
	{
		var found = [];
		@:privateAccess animation.findByPrefix(found, prefix);
		return found.length > 0;
	}

	/**
	 * Pins the splash to `strum` and schedules it to end when `note`'s tail does.
	 * `note` may be the head note or any of its sustain pieces.
	 */
	public function setupSusSplash(strum:StrumNote, note:Note, playbackRate:Float = 1):Void
	{
		strumNote = strum;
		finished = false;
		visible = true;
		clipRect = null;
		alpha = ClientPrefs.data.susSplashAlpha;
		// The sprite is recycled: a leftover kill() callback from the last `end` would end
		// this splash as soon as its own `start` animation finished.
		animation.finishCallback = null;

		if (holdTimer != null)
		{
			holdTimer.cancel();
			holdTimer = null;
		}

		var head:Note = (note.isSustainNote && note.parent != null) ? note.parent : note;
		var endTime:Float = head.strumTime + head.sustainLength;
		var seconds:Float = (endTime - Conductor.songPosition) / 1000 / (playbackRate <= 0 ? 1 : playbackRate);
		if (seconds < 0.05) seconds = 0.05;

		if (strum != null)
		{
			if (strum.rgbShader != null) color = strum.rgbShader.r;

			if (hasArt)
			{
				setPosition(strum.x, strum.y);
				// Stay inside the lane slot: splash art is drawn at the receptor's scale, but a
				// mod could point this at a bigger sheet.
				clipRect = new FlxRect(0, 0, Math.min(frameWidth, strum.width), Math.min(frameHeight, strum.height));
				animation.finishCallback = function(name:String) {
					if (name == 'start') playAnim('hold');
				};
				playAnim('start');
			}
			else
			{
				setGraphicSize(Std.int(strum.width * 1.15), Std.int(strum.height * 1.15));
				updateHitbox();
				setPosition(strum.x + (strum.width - width) * 0.5, strum.y + (strum.height - height) * 0.5);
			}
		}

		holdTimer = new FlxTimer().start(seconds, function(_) endSplash());
	}

	function playAnim(name:String):Void
	{
		if (animation.exists(name)) animation.play(name, true);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (strumNote != null && !finished)
		{
			alpha = ClientPrefs.data.susSplashAlpha * strumNote.alpha;

			// The receptor only leaves `static` while it is held, so this is what catches a
			// hold that was dropped before its tail ran out.
			var strumAnim = strumNote.animation.curAnim;
			if (strumAnim != null && strumAnim.name == 'static') stopSplash();
		}
	}

	/** Ends the splash now, e.g. the hold was dropped mid-note. */
	public function stopSplash():Void
	{
		endSplash();
	}

	function endSplash():Void
	{
		if (finished) return;
		finished = true;

		if (holdTimer != null)
		{
			holdTimer.cancel();
			holdTimer = null;
		}
		clipRect = null;

		if (hasArt && animation.exists('end'))
		{
			animation.finishCallback = function(_) kill();
			playAnim('end');
			return;
		}

		FlxTween.tween(this, {alpha: 0}, 0.15, {onComplete: function(_) kill()});
	}

	override function destroy()
	{
		if (holdTimer != null)
		{
			holdTimer.cancel();
			holdTimer = null;
		}
		strumNote = null;
		super.destroy();
	}
}
