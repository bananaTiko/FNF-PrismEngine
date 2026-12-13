package backend;

import flixel.util.FlxAxes;
import openfl.geom.Matrix;

// PsychCamera handles followLerp based on elapsed
// and stops camera from snapping at higher framerates

class PsychCamera extends FlxCamera
{
	var camName:String;

	public var X:Int;
	public var Y:Int;

	// When true the camera snaps straight to the reset point instead of lerping there
	public var ForcePos:Bool = false;

	/**
	 * Visual offset added after the follow maths. A locked deadzone clamps the follow point
	 * inside the screen, so an offset given to the target would not move the view at all.
	 */
	public var followOffset:FlxPoint = FlxPoint.get();
	var followOffsetApplied:FlxPoint = FlxPoint.get();

	// Pixel stage view. The camera glides to the target with its own lerp and lands on a
	// grid, so 6x pixel art does not crawl between pixels while the camera moves.
	public var pixelFollow:Bool = false;
	public var pixelLerp:Float = 0.07;
	public var pixelOffset:FlxPoint = FlxPoint.get(600, 380);
	public var pixelGrid:Float = 12;
	var pixelScroll:FlxPoint = FlxPoint.get();
	var pixelScrollReady:Bool = false;

	/**
	 * Rotate and scale the view around the screen centre instead of the flash sprite corner.
	 * With the corner as pivot, an angle swings the whole view off screen. From the matrix script.
	 */
	public var centerTransform:Bool = true;
	var centerMatrix:Matrix = new Matrix();

	var resetActive:Bool = false;
	var resetTarget:FlxPoint = FlxPoint.get();
	var resetEpsilon:Float = 0.5;

	public function new(name:String = 'camera', X:Int = 0, Y:Int = 0, Width:Int = 0, Height:Int = 0, Zoom:Float = 0)
	{
		camName = name;
		this.X = X;
		this.Y = Y;
		super(X, Y, Width, Height, Zoom);
	}

	override public function update(elapsed:Float):Void
	{
		if (ForcePos)
		{
			scroll.set(resetTarget.x, resetTarget.y);
			pixelScroll.set(scroll.x, scroll.y);
			resetActive = false;
		}
		else
		{
			// follow the target, if there is one
			if (target != null && !resetActive)
			{
				if (pixelFollow) updatePixelFollow(elapsed);
				else updateFollowDelta(elapsed);
			}

			if (resetActive)
			{
				var mult:Float = 1 - Math.exp(-elapsed * followLerp / (1 / 60));
				scroll.x += (resetTarget.x - scroll.x) * mult;
				scroll.y += (resetTarget.y - scroll.y) * mult;
				if (Math.abs(scroll.x - resetTarget.x) <= resetEpsilon && Math.abs(scroll.y - resetTarget.y) <= resetEpsilon)
				{
					scroll.set(resetTarget.x, resetTarget.y);
					resetActive = false;
				}
			}
		}

		applyFollowOffset();
		updateScroll();
		updateFlash(elapsed);
		updateFade(elapsed);

		updateCameraFilters();

		updateFlashSpritePosition();
		updateShake(elapsed);

		if (centerTransform) applyCenterTransform();
	}

	/**
	 * Builds the camera's own matrix: move to the centre, scale, rotate, move back, then place
	 * it in screen space. This keeps the centre of the screen still while the view rotates.
	 */
	function applyCenterTransform():Void
	{
		if (canvas == null || flashSprite == null) return;

		var smX:Float = FlxG.scaleMode.scale.x;
		var smY:Float = FlxG.scaleMode.scale.y;
		var hw:Float = width * 0.5;
		var hh:Float = height * 0.5;

		// The flash sprite is re-placed from the scroll every frame, so take that base back off.
		var fsX:Float = flashSprite.x - hw * smX * initialZoom;
		var fsY:Float = flashSprite.y - hh * smY * initialZoom;

		var m:Matrix = centerMatrix;
		m.identity();
		m.translate(-hw, -hh);
		m.scale(scaleX, scaleY);
		m.rotate(angle * (Math.PI / 180));
		m.translate(hw, hh);
		m.translate(fsX, fsY);
		m.scale(smX, smY);

		canvas.transform.matrix = m;

		flashSprite.rotation = 0;
		flashSprite.x = hw * smX;
		flashSprite.y = hh * smY;
	}

	/**
	 * Pixel stage follow: ease the scroll towards the target, then round it to the grid.
	 * `pixelLerp` is the amount the script used per 60 FPS frame, so it becomes an
	 * exponential step here to look the same at any framerate.
	 */
	function updatePixelFollow(elapsed:Float):Void
	{
		if (!pixelScrollReady)
		{
			pixelScroll.set(scroll.x, scroll.y);
			pixelScrollReady = true;
		}

		var targetX:Float = target.x + targetOffset.x - pixelOffset.x;
		var targetY:Float = target.y + targetOffset.y - pixelOffset.y;

		var step:Float = 1 - Math.exp(-elapsed * 60 * Math.max(pixelLerp, 0));
		pixelScroll.x += (targetX - pixelScroll.x) * step;
		pixelScroll.y += (targetY - pixelScroll.y) * step;

		var grid:Float = Math.max(pixelGrid, 1);
		scroll.x = Math.round(pixelScroll.x / grid) * grid;
		scroll.y = Math.round(pixelScroll.y / grid) * grid;
	}

	/**
	 * Takes last frame's offset off the scroll, then adds the new one. The follow maths
	 * above always works on the offset-free scroll, so the offset cannot pile up.
	 */
	function applyFollowOffset():Void
	{
		if (followOffsetApplied.x != 0 || followOffsetApplied.y != 0)
		{
			scroll.x -= followOffsetApplied.x;
			scroll.y -= followOffsetApplied.y;
		}

		followOffsetApplied.set(followOffset.x, followOffset.y);

		if (followOffsetApplied.x != 0 || followOffsetApplied.y != 0)
		{
			scroll.x += followOffsetApplied.x;
			scroll.y += followOffsetApplied.y;
		}
	}

	// What the flash sprite's filter chain was last built from. OpenFL's `filters` setter has
	// no equality check: it clones every filter and marks the display object render-dirty, so
	// assigning it rebuilds the whole chain (and its render target) again. Doing that every
	// frame is both a per-frame allocation and a full-screen filter pass per camera, so only
	// touch the chain when what it should hold actually changes.
	var appliedFilters:Array<openfl.filters.BitmapFilter> = null;
	var appliedFiltersLength:Int = -1;
	var appliedFiltersEnabled:Bool = false;
	var appliedColorblind:String = null;
	var appliedColorblindStrength:Float = -1;
	var filtersApplied:Bool = false;

	/**
	 * Camera filters plus the colourblind filter, which is a display option rather than part of
	 * the stage, so it has to survive whatever a stage puts in `filters`.
	 */
	function updateCameraFilters():Void
	{
		var base:Array<openfl.filters.BitmapFilter> = (filtersEnabled ? filters : null);
		var baseLength:Int = (base == null) ? -1 : base.length;
		var colorblindMode:String = ClientPrefs.data.colorblind;
		var colorblindStrength:Float = ClientPrefs.data.colorblindStrength;

		var unchanged:Bool = filtersApplied && base == appliedFilters && baseLength == appliedFiltersLength
			&& filtersEnabled == appliedFiltersEnabled && colorblindMode == appliedColorblind
			&& colorblindStrength == appliedColorblindStrength;

		//The array can stay the same object while one slot is replaced, for example when a
		//script swaps a stage's shader, so the entries are compared as well.
		if (unchanged && base != null)
		{
			for (i in 0...baseLength)
			{
				if (base[i] != appliedFilters[i])
				{
					unchanged = false;
					break;
				}
			}
		}

		if (unchanged) return;

		filtersApplied = true;
		appliedFilters = base;
		appliedFiltersLength = baseLength;
		appliedFiltersEnabled = filtersEnabled;
		appliedColorblind = colorblindMode;
		appliedColorblindStrength = colorblindStrength;

		var colorblind:openfl.filters.BitmapFilter = shaders.ColorblindShader.filterFor(colorblindMode, colorblindStrength);

		if (colorblind != null)
		{
			var list:Array<openfl.filters.BitmapFilter> = base != null ? base.copy() : [];
			list.push(colorblind);
			flashSprite.filters = list;
			return;
		}

		flashSprite.filters = base;
	}

	/**
	 * Every stage, event and script shake goes through here, so the reduced-motion
	 * switch cannot be skipped by one of them. `OnComplete` still runs when the
	 * shake is dropped, because a script may be waiting on it.
	 */
	override public function shake(Intensity:Float = 0.05, Duration:Float = 0.5, ?OnComplete:Void->Void, Force:Bool = true, ?Axes:FlxAxes):Void
	{
		if (!Motion.shake())
		{
			if (OnComplete != null) OnComplete();
			return;
		}

		super.shake(Intensity, Duration, OnComplete, Force, Axes);
	}

	override public function snapToTarget():Void
	{
		if (pixelFollow && target != null)
		{
			pixelScroll.set(target.x + targetOffset.x - pixelOffset.x, target.y + targetOffset.y - pixelOffset.y);
			var grid:Float = Math.max(pixelGrid, 1);
			scroll.x = Math.round(pixelScroll.x / grid) * grid;
			scroll.y = Math.round(pixelScroll.y / grid) * grid;
			pixelScrollReady = true;
			return;
		}

		super.snapToTarget();
		pixelScroll.set(scroll.x, scroll.y);
		pixelScrollReady = true;
	}

	public inline function resetToPoint(p:FlxPoint):Void
	{
		resetTo(p.x, p.y);
	}

	public inline function resetTo(x:Float, y:Float):Void
	{
		resetTarget.set(x, y);
		pixelScrollReady = false;
		if (ForcePos)
		{
			scroll.set(resetTarget.x, resetTarget.y);
			resetActive = false;
		}
		else
		{
			resetActive = true;
		}
	}

	/**
	 * Sends the camera back to the position it was created with.
	 */
	public inline function GoZero():Void
	{
		resetTo(X, Y);
	}

	public function updateFollowDelta(?elapsed:Float = 0):Void
	{
		// Either follow the object closely,
		// or double check our deadzone and update accordingly.
		if (deadzone == null)
		{
			target.getMidpoint(_point);
			_point.addPoint(targetOffset);
			_scrollTarget.set(_point.x - width * 0.5, _point.y - height * 0.5);
		}
		else
		{
			var edge:Float;
			var targetX:Float = target.x + targetOffset.x;
			var targetY:Float = target.y + targetOffset.y;

			if (style == SCREEN_BY_SCREEN)
			{
				if (targetX >= viewRight)
				{
					_scrollTarget.x += viewWidth;
				}
				else if (targetX + target.width < viewLeft)
				{
					_scrollTarget.x -= viewWidth;
				}

				if (targetY >= viewBottom)
				{
					_scrollTarget.y += viewHeight;
				}
				else if (targetY + target.height < viewTop)
				{
					_scrollTarget.y -= viewHeight;
				}
				
				// without this we see weird behavior when switching to SCREEN_BY_SCREEN at arbitrary scroll positions
				bindScrollPos(_scrollTarget);
			}
			else
			{
				edge = targetX - deadzone.x;
				if (_scrollTarget.x > edge)
				{
					_scrollTarget.x = edge;
				}
				edge = targetX + target.width - deadzone.x - deadzone.width;
				if (_scrollTarget.x < edge)
				{
					_scrollTarget.x = edge;
				}

				edge = targetY - deadzone.y;
				if (_scrollTarget.y > edge)
				{
					_scrollTarget.y = edge;
				}
				edge = targetY + target.height - deadzone.y - deadzone.height;
				if (_scrollTarget.y < edge)
				{
					_scrollTarget.y = edge;
				}
			}

			if ((target is FlxSprite))
			{
				if (_lastTargetPosition == null)
				{
					_lastTargetPosition = FlxPoint.get(target.x, target.y); // Creates this point.
				}
				_scrollTarget.x += (target.x - _lastTargetPosition.x) * followLead.x;
				_scrollTarget.y += (target.y - _lastTargetPosition.y) * followLead.y;

				_lastTargetPosition.x = target.x;
				_lastTargetPosition.y = target.y;
			}
		}

		var mult:Float = 1 - Math.exp(-elapsed * followLerp / (1/60));
		scroll.x += (_scrollTarget.x - scroll.x) * mult;
		scroll.y += (_scrollTarget.y - scroll.y) * mult;
		//trace('lerp on this frame: $mult');
	}

	override function set_followLerp(value:Float)
	{
		return followLerp = value;
	}
}
