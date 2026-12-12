package objects;

import flxgif.FlxGifSprite as BaseGifSprite;
import openfl.utils.AssetType;

#if sys
import haxe.io.Bytes;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * A `.gif` played as a normal sprite, loaded the way every other image here is: the current mod
 * first, then the week's own folder, then `shared`.
 *
 * ```haxe
 * var gif = new GifSprite(200, 300, 'cutscenes/dance'); //images/cutscenes/dance.gif
 * add(gif);
 * ```
 *
 * Frames are decoded once on load and then kept in memory, so keep gif size and length sane: a
 * 500x500 gif is 250k pixels per frame times however many frames it has.
 */
class GifSprite extends BaseGifSprite
{
	/** The image path this sprite was loaded from, without the `.gif`. */
	public var source(default, null):String;

	public function new(x:Float = 0, y:Float = 0, ?image:String)
	{
		super(x, y);
		if (image != null) loadImage(image);
	}

	/** Loads `images/<image>.gif`. Returns this, so calls can be chained. */
	public function loadImage(image:String):GifSprite
	{
		source = image;

		#if sys
		var path:String = Paths.getPath('images/$image.gif', IMAGE);
		if (!FileSystem.exists(path))
		{
			FlxG.log.warn('GifSprite: no gif at "$path"');
			return this;
		}
		try { loadGif(File.getBytes(path)); }
		catch(e:Dynamic) FlxG.log.warn('GifSprite: could not decode "$path": $e');
		#else
		//On the web the gif is a bundled asset, and FlxGifSprite resolves the key itself.
		try { loadGif(Paths.getPath('images/$image.gif', IMAGE)); }
		catch(e:Dynamic) FlxG.log.warn('GifSprite: could not decode "$image": $e');
		#end

		updateHitbox();
		return this;
	}
}
