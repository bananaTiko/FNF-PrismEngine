package backend;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.math.FlxMath;
import openfl.geom.Matrix;

/**
 * Haxe port of raltyro's camera template for Psych Engine Lua modcharts.
 *
 * It does three things for one camera:
 *  - fades a shake out instead of stopping it dead, and adds angle and skew to it,
 *  - rotates, scales and skews the view around an anchor point (the centre by default),
 *  - can move the scroll for the shake instead of the view.
 *
 * The Lua used `FlxG.signals.postUpdate`, because it had to run after the camera moved.
 * In Haxe, call `early()` at the start of the camera update (before the follow maths) and
 * `update(elapsed)` at the end. See the class doc on `PsychCamera` usage below.
 *
 * The Lua fields `spriteScale`, `offset`, `clipSkew`, `transform` and `visible` were never
 * changed by the template, so they are left out here.
 */
@:access(flixel.FlxCamera)
class CameraShake
{
	// Settings, same names as the Lua `config` table. These are shared by all cameras.
	public static var betterShake:Bool = true;

	/** 0 to 1. More hardness adds a fast, sharp shake on top of the smooth one. */
	public static var betterShakeHardness:Float = 0.5;

	public static var betterShakeFadeTime:Float = 0.1;

	/** true: the shake moves the scroll of the game camera, not the view. */
	public static var useScrollForShake:Bool = false;

	/**
	 * Off by default. Menus, editors and cutscenes keep flixel's normal camera, so only the
	 * cameras that send true here get the matrix and the fading shake.
	 */
	public var enabled:Bool = false;

	public var cam:FlxCamera;

	/**
	 * The object the game camera follows (PlayState.camFollow). When it is set, the scroll
	 * shake moves this object instead of the scroll, because the follow maths rewrites the
	 * scroll every frame anyway.
	 */
	public var followObject:FlxObject;

	public var anchorX:Float = 0.5;
	public var anchorY:Float = 0.5;

	public var skewX:Float = 0;
	public var skewY:Float = 0;

	public var viewOffsetX:Float = 0;
	public var viewOffsetY:Float = 0;

	public var scrollOffsetX:Float = 0;
	public var scrollOffsetY:Float = 0;

	/** When true the view ignores the game window scale. */
	public var ignoreScaleMode:Bool = false;

	// Read from the camera every frame.
	public var zoom:Float = 1;
	public var angle:Float = 0;
	public var width:Float = 1280;
	public var height:Float = 720;
	public var scaleX:Float = 1;
	public var scaleY:Float = 1;

	// Shake state, same names as the Lua.
	public var fxShakeIntensity:Float = 0;
	public var fxShakeDuration:Float = -1000;
	public var fxShakeI:Float = -999999;

	var lastScrollOffsetX:Float = 0;
	var lastScrollOffsetY:Float = 0;
	var offsetApplied:Bool = false;

	var mat:Matrix = new Matrix();

	public function new(cam:FlxCamera, ?followObject:FlxObject)
	{
		this.cam = cam;
		this.followObject = followObject;
	}

	/**
	 * Points this shake at another camera or follow object. Any offset still on the old one
	 * is taken back first, so the new one does not start with a stale shake.
	 */
	public function bind(newCam:FlxCamera, ?newFollowObject:FlxObject):Void
	{
		reset();
		cam = newCam;
		followObject = newFollowObject;
	}

	/** Stops all shake and takes back the scroll offset. */
	public function reset():Void
	{
		undoOffset();
		fxShakeIntensity = 0;
		fxShakeDuration = -1000;
		fxShakeI = -999999;
		skewX = 0;
		skewY = 0;
		viewOffsetX = 0;
		viewOffsetY = 0;
		scrollOffsetX = 0;
		scrollOffsetY = 0;
	}

	/** Call first in the camera update, so last frame's scroll shake is taken back off. */
	public function early():Void
	{
		// Always runs, so turning `enabled` off mid shake still takes its offset back off.
		undoOffset();
	}

	/** Takes last frame's scroll offset back off, once. Safe to call when none is on. */
	function undoOffset():Void
	{
		if (!offsetApplied) return;
		offsetApplied = false;

		if (followObject != null)
		{
			followObject.x -= lastScrollOffsetX;
			followObject.y -= lastScrollOffsetY;
		}
		else if (cam != null)
		{
			cam.scroll.x -= lastScrollOffsetX;
			cam.scroll.y -= lastScrollOffsetY;
		}

		lastScrollOffsetX = 0;
		lastScrollOffsetY = 0;
	}

	/** Call last in the camera update, after the scroll, shake and fade steps. */
	public function update(elapsed:Float):Void
	{
		if (!enabled || cam == null || cam.canvas == null || cam.flashSprite == null) return;

		// If `early()` was skipped, take the old offset off here instead of adding a second one.
		undoOffset();

		var smX:Float = ignoreScaleMode ? 1 : FlxG.scaleMode.scale.x;
		var smY:Float = ignoreScaleMode ? 1 : FlxG.scaleMode.scale.y;
		var initialZoom:Float = cam.initialZoom;

		zoom = cam.zoom;
		angle = cam.angle;
		width = cam.width;
		height = cam.height;
		scaleX = cam.scaleX;
		scaleY = cam.scaleY;

		// The camera's own x/y is already carried by the flash sprite, which flixel puts
		// at `x * scale + _flashOffset`. Only the shake offsets go into the matrix.
		viewOffsetX = 0;
		viewOffsetY = 0;
		skewX = 0;
		skewY = 0;

		// A fade time of 0 would divide by zero below, so keep a small positive step.
		var fade:Float = Math.max(betterShakeFadeTime, 0.001);

		// The fade target is `cool`: -fadeTime with better shake, 0 without it.
		var cool:Float = betterShake ? -fade : 0;

		fxShakeDuration = fxShakeDuration > cool ? fxShakeDuration - elapsed : cool;

		// A normal camera shake hands its strength to this script, then flixel's shake stops.
		if (cam._fxShakeIntensity > 0 && cam._fxShakeDuration > 0)
		{
			fxShakeIntensity = cam._fxShakeIntensity;
			fxShakeDuration = cam._fxShakeDuration;
			cam._fxShakeIntensity = 0;
		}

		scrollOffsetX = 0;
		scrollOffsetY = 0;

		if (fxShakeDuration > cool)
		{
			var sX:Float = fxShakeIntensity * width;
			var sY:Float = fxShakeIntensity * height;

			var rX:Float = 0;
			var rY:Float = 0;
			var rAngle:Float = 0;
			var rSkewX:Float = 0;
			var rSkewY:Float = 0;

			if (betterShake)
			{
				var w:Float = (fxShakeDuration / fade) + 1;
				var ww:Float = FlxMath.bound(w, 0, 1) * (-betterShakeHardness + 1);
				var www:Float = FlxMath.bound(w, 0, 1) * betterShakeHardness;

				fxShakeI += FlxMath.bound((fxShakeIntensity * 7) + 0.75, 0, 10) * elapsed * FlxMath.bound(w, 0, 1.5);

				rX = Math.cos(fxShakeI * 97) * sX * ww;
				rY = Math.sin(fxShakeI * 86) * sY * ww;
				rAngle = Math.sin(fxShakeI * 62) * FlxMath.bound(fxShakeIntensity * 66, -60, 60) * ww;
				rSkewX = Math.cos(fxShakeI * 54) * FlxMath.bound(fxShakeIntensity * 12, -4, 4) * ww;
				rSkewY = Math.sin(fxShakeI * 51) * FlxMath.bound(fxShakeIntensity * 12, -1.5, 1.5) * ww;

				if (betterShakeHardness > 0)
				{
					rX += Math.cos(fxShakeI * 165) * sX * www;
					rY += Math.cos(fxShakeI * 132) * sY * www;
					rAngle += Math.sin(fxShakeI * 111) * FlxMath.bound(fxShakeIntensity * 66, -60, 60) * www;
					rSkewX += Math.sin(fxShakeI * 123) * FlxMath.bound(fxShakeIntensity * 12, -4, 4) * www;
					rSkewY += Math.cos(fxShakeI * 101) * FlxMath.bound(fxShakeIntensity * 12, -1.5, 1.5) * www;
				}
			}
			else
			{
				rX = FlxG.random.float(-sX, sX);
				rY = FlxG.random.float(-sY, sY);
			}

			if (useScrollForShake && followObject != null)
			{
				scrollOffsetX = rX;
				scrollOffsetY = rY;
			}
			else
			{
				viewOffsetX += rX * zoom;
				viewOffsetY += rY * zoom;
			}

			angle += rAngle;
			skewX += rSkewX;
			skewY += rSkewY;
		}
		else
		{
			// The shake is over, so do not keep its strength for the next one.
			fxShakeIntensity = 0;
		}

		// Build the canvas matrix: anchor in, scale, angle, skew, anchor out, offset, screen scale.
		var aW:Float = width * anchorX;
		var aH:Float = height * anchorY;

		mat.identity();
		mat.translate(-aW, -aH);
		mat.scale(scaleX, scaleY);
		mat.rotate(angle * (Math.PI / 180));
		matrixSkew(mat, skewX, skewY);
		// flixel aligns the canvas with `_scrollRect` at -0.5 * width * initialZoom and the
		// flash sprite at +0.5 * width * smX * initialZoom, so the matching matrix anchor is
		// scaled by initialZoom too.
		mat.translate(aW * initialZoom, aH * initialZoom);
		mat.translate(viewOffsetX, viewOffsetY);
		mat.scale(smX, smY);

		cam.canvas.transform.matrix = mat;

		// The matrix carries the angle around the anchor now, so keep flixel's flash sprite
		// rotation at zero. Do not move the flash sprite or rewrite `_flashOffset`: zeroing
		// its x/y shifts the whole picture off its place (the top-left corner at 1280x720
		// and on scaled windows), and a changed offset also breaks the scroll clip.
		cam.flashSprite.rotation = 0;

		lastScrollOffsetX = scrollOffsetX;
		lastScrollOffsetY = scrollOffsetY;

		if (scrollOffsetX != 0 || scrollOffsetY != 0)
		{
			if (followObject != null)
			{
				followObject.x += scrollOffsetX;
				followObject.y += scrollOffsetY;
			}
			else
			{
				cam.scroll.x += scrollOffsetX;
				cam.scroll.y += scrollOffsetY;
			}
			offsetApplied = true;
		}
	}

	/**
	 * The Lua `matrix.skew`: leans the x axis by `y` degrees and the y axis by `x` degrees.
	 * OpenFL has no skew for a Matrix, so this copies the Lua maths.
	 */
	static function matrixSkew(m:Matrix, x:Float, y:Float):Void
	{
		var skb:Float = Math.tan(y * (Math.PI / 180));
		var skc:Float = Math.tan(x * (Math.PI / 180));

		m.b = m.a * skb + m.b;
		m.c = m.c + m.d * skc;

		// Use the translation as it was before the skew. The Lua used the new `ty` for `tx`,
		// which mixed the two axes.
		var tx:Float = m.tx;
		var ty:Float = m.ty;

		m.ty = tx * skb + ty;
		m.tx = tx + ty * skc;
	}
}
