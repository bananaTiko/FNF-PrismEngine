package objects;

import flixel.util.FlxAxes;
import flxgif.FlxGifBackdrop as BaseGifBackdrop;
import openfl.utils.AssetType;

#if sys
import haxe.io.Bytes;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * A `.gif` tiled across the screen as a scrolling background, loaded through `Paths` so mods and
 * week folders can ship one. Same decoding cost as `GifSprite`: one gif, however many tiles.
 *
 * ```haxe
 * var bg = new GifBackdrop('stages/neon', XY, 0.5, 0.5);
 * bg.scrollFactor.set(0.2, 0.2);
 * add(bg);
 * ```
 *
 * `repeatAxes` decides the tiling (default `XY`), the two floats are the scroll speed on each
 * axis, matching `FlxBackdrop`.
 */
class GifBackdrop extends BaseGifBackdrop
{
	/** The image path this backdrop was loaded from, without the `.gif`. */
	public var source(default, null):String;

	public function new(?image:String, ?repeatAxes:FlxAxes = XY, sX:Float = 0, sY:Float = 0)
	{
		super(null, repeatAxes, sX, sY);
		if (image != null) loadImage(image);
	}

	/** Loads `images/<image>.gif`. Returns this, so calls can be chained. */
	public function loadImage(image:String):GifBackdrop
	{
		source = image;

		#if sys
		var path:String = Paths.getPath('images/$image.gif', IMAGE);
		if (!FileSystem.exists(path))
		{
			FlxG.log.warn('GifBackdrop: no gif at "$path"');
			return this;
		}
		try { loadGif(File.getBytes(path)); }
		catch(e:Dynamic) FlxG.log.warn('GifBackdrop: could not decode "$path": $e');
		#else
		try { loadGif(Paths.getPath('images/$image.gif', IMAGE)); }
		catch(e:Dynamic) FlxG.log.warn('GifBackdrop: could not decode "$image": $e');
		#end

		updateHitbox();
		return this;
	}
}
