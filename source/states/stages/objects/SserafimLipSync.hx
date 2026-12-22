package states.stages.objects;

import flixel.FlxSprite;
import objects.Character;
import objects.FlxAtlasSprite;

/**
 * One of Spaghetti's lip-sync mouths.
 *
 * V-Slice puts these inside the character atlas: each pose has a `mouth` symbol where the mouth goes, and the sprite is drawn
 * on that symbol's coordinates (see `objects.SpriteElement`), so it needs no position of its own on the stage. What's left is
 * the small per-pose offset and angle the character's script gives the mouth, and the frame the song is on.
 */
class SserafimLipSync extends FlxAtlasSprite
{
	public var character:Character;
	public var singing:Bool = false;

	// animation name -> [offsetX, offsetY, angle], V-Slice's `SserafimLipSyncPose`
	final offsets:Map<String, Array<Float>>;
	var posedFor:String = null;

	public function new(character:Character, path:String, offsets:Map<String, Array<Float>>, ?alpha:Float = 1.0, ?flip:Bool = false)
	{
		super(0, 0, path);
		this.character = character;
		this.offsets = offsets;
		this.alpha = alpha;
		if (flip) flipX = true;
	}

	/** The pose the character is on decides where the mouth sits on its face, and how it's turned. */
	public function applyPose(anim:String):Void
	{
		if (anim == posedFor) return;
		posedFor = anim;

		// V-Slice applies an offset when the animation name is in its map; misses use the
		// same numbers as their hit pose (`singUPmiss` -> `singUP`), and anything else
		// falls back to the idle numbers.
		var lip:Array<Float> = null;
		if (anim != null)
		{
			if (offsets.exists(anim)) lip = offsets.get(anim);
			else if (anim.indexOf('miss') >= 0) lip = offsets.get(StringTools.replace(anim, 'miss', ''));
		}
		if (lip == null) lip = offsets.get('idle');
		if (lip == null || lip.length < 3) return;

		// V-Slice puts these on the sprite's offset, not its position: the sprite is drawn
		// on the atlas' mouth symbol, and the offset nudges it onto the face.
		offset.set(lip[0], lip[1]);
		angle = lip[2];
	}

	/** V-Slice flaps the mouth at 24fps straight from the song clock. */
	public function advance():Void
	{
		if (anim == null || anim.curInstance == null || anim.curSymbol == null) return;
		var frameCount:Int = Std.int(Math.max(anim.length, 1));
		if (frameCount <= 1)
		{
			anim.curFrame = 0;
			return;
		}
		//the song clock starts at 0, which would ask for frame -1
		var frame:Int = singing ? Std.int(Conductor.songPosition / 1000 * 24) - 1 : 0;
		if (frame < 0) frame = 0;
		// Loop the flap instead of clamping on the last frame once the song passes it.
		anim.curFrame = frame % frameCount;
	}
}
