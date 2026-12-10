package backend.ui;

import backend.ClientPrefs;

import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;

import flixel.graphics.FlxGraphic;
import flixel.util.FlxColor;

/**
 * The dark widget skin, ported from Troll Engine's `flixel/flixel-ui/img` set.
 *
 * Troll ships those 17 PNGs as its flixel-ui theme: a 3px grey chrome, a tab
 * strip, and separate marks for checkboxes, radios, steppers and dropdowns.
 * This class is the whole port -- the art is copied unchanged into
 * `assets/embed/images/psych-ui/dark/`, and the pieces the engine's own widgets
 * need are composed here (a tick on a checkbox, a mark on a button, a 9-slice
 * background at any size) so no widget has to know about the atlas.
 *
 * Nothing is generated while `uiTheme` is not 'Dark': the widgets keep loading
 * their old art, and this class is never called.
 */
class PsychUITheme
{
	/** True when the player picked the dark atlas in Options -> Visuals. */
	public static var DARK(get, never):Bool;

	static inline function get_DARK():Bool
	{
		return ClientPrefs.data != null && ClientPrefs.data.uiTheme == 'Dark';
	}

	/** Built graphics, keyed by name and size: resizing a box rebuilds once per size. */
	static var cache:Map<String, FlxGraphic> = new Map<String, FlxGraphic>();

	/** Bitmap of one atlas file, already loaded through the asset system. */
	static function art(name:String):BitmapData
	{
		var graphic:FlxGraphic = Paths.image('psych-ui/dark/$name', 'embed');
		return graphic.bitmap;
	}

	static function cached(key:String, bitmap:BitmapData):FlxGraphic
	{
		var found:FlxGraphic = cache.get(key);
		if (found != null)
			return found;

		found = FlxGraphic.fromBitmapData(bitmap, false, 'psych-ui-dark-$key');
		found.persist = true;
		cache.set(key, found);
		return found;
	}

	// ------------------------------------------------------------------ widgets

	/** Two 16x16 frames: empty box, then the same box with the tick. */
	public static function checkboxGraphic():FlxGraphic
	{
		return cached('checkbox', markedFrames(art('check_box'), art('check_mark'), 16, 16));
	}

	/** Two 16x16 frames: empty circle, then the same circle with the dot. */
	public static function radioGraphic():FlxGraphic
	{
		return cached('radio', markedFrames(art('radio'), art('radio_dot'), 16, 16));
	}

	/** Two 16x16 frames: the +/- mark on an idle button, then on a pressed one. */
	public static function stepperGraphic(plus:Bool):FlxGraphic
	{
		return cached(plus ? 'stepper_plus' : 'stepper_minus',
			buttonFrames(plus ? art('plus_mark') : art('minus_mark'), 16));
	}

	/** Two 20x20 frames for the dropdown button, idle and pressed. */
	public static function dropdownGraphic():FlxGraphic
	{
		return cached('dropdown', buttonFrames(art('dropdown_mark'), 20));
	}

	/**
	 * Two 24x18 frames for a radio-group scroll arrow.
	 * The atlas has no arrow, so the dropdown mark is used: flipped for "up",
	 * and nudged one pixel down for the pressed frame.
	 */
	public static function arrowGraphic(up:Bool):FlxGraphic
	{
		var key:String = up ? 'arrow_up' : 'arrow_down';
		var found:FlxGraphic = cache.get(key);
		if (found != null)
			return found;

		var mark:BitmapData = art('dropdown_mark');
		var out:BitmapData = new BitmapData(48, 18, true, 0);
		for (i in 0...2)
		{
			var cell:BitmapData = new BitmapData(24, 18, true, 0);
			var wid:Float = 16;
			var hei:Float = wid * (mark.height / mark.width);
			var x:Float = (24 - wid) * 0.5;
			var y:Float = (18 - hei) * 0.5 + (i == 1 ? 1 : 0);
			var matrix:Matrix = new Matrix(wid / mark.width, 0, 0, (up ? -1 : 1) * (hei / mark.height), x, up ? y + hei : y);
			cell.draw(mark, matrix);
			out.draw(cell, new Matrix(1, 0, 0, 1, 24 * i, 0));
			cell.dispose();
		}
		return cached(key, out);
	}

	/** Window background for a UI box, as a 9-slice chrome at the given size. */
	public static function chrome(width:Int, height:Int):FlxGraphic
	{
		return cached('chrome-${width}x$height', nineSlice(art('chrome'), width, height, 3));
	}

	/** One tab strip, selected (lighter) or not, as a 9-slice at the given size. */
	public static function tab(width:Int, height:Int, selected:Bool):FlxGraphic
	{
		var name:String = selected ? 'tab_over' : 'tab';
		return cached('$name-${width}x$height', nineSlice(art(name), width, height, 4));
	}

	// ------------------------------------------------------------------ helpers

	/** Two cells side by side, the second with `mark` drawn over `base`. */
	static function markedFrames(base:BitmapData, mark:BitmapData, cellW:Int, cellH:Int):BitmapData
	{
		var out:BitmapData = new BitmapData(cellW * 2, cellH, true, 0);
		for (i in 0...2)
		{
			var offsetX:Float = (cellW - base.width) * 0.5;
			var offsetY:Float = (cellH - base.height) * 0.5;
			out.draw(base, new Matrix(1, 0, 0, 1, cellW * i + offsetX, offsetY));

			if (i == 1)
				out.draw(mark, new Matrix(1, 0, 0, 1, cellW + (cellW - mark.width) * 0.5, (cellH - mark.height) * 0.5));
		}
		return out;
	}

	/**
	 * Two cells of `cell` px: `mark` centred on the atlas button's idle frame,
	 * then on its pressed frame. `button.png` is three 18px states stacked, so the
	 * last one is the pressed look.
	 */
	static function buttonFrames(mark:BitmapData, cell:Int):BitmapData
	{
		var button:BitmapData = art('button');
		var frameHeight:Int = Std.int(button.height / 3);
		var out:BitmapData = new BitmapData(cell * 2, cell, true, 0);

		for (i in 0...2)
		{
			var source:Rectangle = new Rectangle(0, frameHeight * (i == 1 ? 2 : 0), button.width, frameHeight);
			var face:BitmapData = scaledRegion(button, source, cell, cell);
			out.draw(face, new Matrix(1, 0, 0, 1, cell * i, 0));
			face.dispose();

			var nudge:Float = (i == 1 ? 1 : 0);
			out.draw(mark, new Matrix(1, 0, 0, 1,
				cell * i + (cell - mark.width) * 0.5,
				(cell - mark.height) * 0.5 + nudge));
		}
		return out;
	}

	/** One source rectangle scaled into a new bitmap. */
	static function scaledRegion(source:BitmapData, region:Rectangle, width:Int, height:Int):BitmapData
	{
		var crop:BitmapData = new BitmapData(Std.int(region.width), Std.int(region.height), true, 0);
		crop.copyPixels(source, region, new Point(0, 0));

		var out:BitmapData = new BitmapData(Std.int(Math.max(1, width)), Std.int(Math.max(1, height)), true, 0);
		out.draw(crop, new Matrix(out.width / crop.width, 0, 0, out.height / crop.height));
		crop.dispose();
		return out;
	}

	/** Nine-slice `source` into `width` x `height`, keeping the border `slice` px. */
	static function nineSlice(source:BitmapData, width:Int, height:Int, slice:Int):BitmapData
	{
		var border:Int = Std.int(Math.min(slice, Math.min(source.width, source.height) / 2));
		var wid:Int = Std.int(Math.max(width, border * 2 + 1));
		var hei:Int = Std.int(Math.max(height, border * 2 + 1));

		var out:BitmapData = new BitmapData(wid, hei, true, 0);
		var srcW:Float = source.width;
		var srcH:Float = source.height;

		// corners keep their size, edges and centre stretch
		drawRegion(out, source, new Rectangle(0, 0, border, border), 0, 0, border, border);
		drawRegion(out, source, new Rectangle(srcW - border, 0, border, border), wid - border, 0, border, border);
		drawRegion(out, source, new Rectangle(0, srcH - border, border, border), 0, hei - border, border, border);
		drawRegion(out, source, new Rectangle(srcW - border, srcH - border, border, border), wid - border, hei - border, border, border);

		drawRegion(out, source, new Rectangle(border, 0, srcW - border * 2, border), border, 0, wid - border * 2, border);
		drawRegion(out, source, new Rectangle(border, srcH - border, srcW - border * 2, border), border, hei - border, wid - border * 2, border);
		drawRegion(out, source, new Rectangle(0, border, border, srcH - border * 2), 0, border, border, hei - border * 2);
		drawRegion(out, source, new Rectangle(srcW - border, border, border, srcH - border * 2), wid - border, border, border, hei - border * 2);

		drawRegion(out, source, new Rectangle(border, border, srcW - border * 2, srcH - border * 2),
			border, border, wid - border * 2, hei - border * 2);

		return out;
	}

	static function drawRegion(target:BitmapData, source:BitmapData, region:Rectangle,
		x:Float, y:Float, width:Float, height:Float):Void
	{
		if (width <= 0 || height <= 0 || region.width <= 0 || region.height <= 0)
			return;

		var piece:BitmapData = new BitmapData(Std.int(region.width), Std.int(region.height), true, 0);
		piece.copyPixels(source, region, new Point(0, 0));
		target.draw(piece, new Matrix(width / piece.width, 0, 0, height / piece.height, x, y));
		piece.dispose();
	}
}
