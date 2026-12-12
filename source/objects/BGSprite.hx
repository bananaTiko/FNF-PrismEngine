package objects;

class BGSprite extends FlxSprite
{
	private var idleAnim:String;
	public function new(image:String, x:Float = 0, y:Float = 0, ?scrollX:Float = 1, ?scrollY:Float = 1, ?animArray:Array<String> = null, ?loop:Bool = false) {
		super(x, y);

		if (animArray != null) {
			frames = Paths.getSparrowAtlas(image);
			for (i in 0...animArray.length) {
				var anim:String = animArray[i];
				//addByPrefix throws when the atlas has no frames with that prefix, which used to
				//crash the whole stage on one missing animation
				var added:Bool = true;
				try { animation.addByPrefix(anim, anim, 24, loop); }
				catch(e:Dynamic) {
					FlxG.log.warn('BGSprite: no "$anim" frames in $image');
					added = false;
				}
				if(added && idleAnim == null) {
					idleAnim = anim;
					animation.play(anim);
				}
			}
		} else {
			if(image != null) {
				loadGraphic(Paths.image(image));
			}
			active = false;
		}
		scrollFactor.set(scrollX, scrollY);
		antialiasing = ClientPrefs.data.antialiasing;
	}

	public function dance(?forceplay:Bool = false) {
		if(idleAnim != null) {
			animation.play(idleAnim, forceplay);
		}
	}

	/**
	 * Turns this background into a pixel art sprite (used by the ported erect stages).
	 */
	public function makePixel():Void
	{
		scale.set(PlayState.daPixelZoom, PlayState.daPixelZoom);
		updateHitbox();
		antialiasing = false;
	}
}