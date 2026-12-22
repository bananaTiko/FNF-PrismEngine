package flxanimate;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flxanimate.animate.FlxElement;
import flxanimate.animate.FlxKeyFrame;
import flxanimate.animate.FlxLayer;
import flxanimate.animate.FlxSymbol;
import flxanimate.data.AnimationData;
import flxanimate.data.AnimationData.SymbolT;
import flxanimate.frames.FlxAnimateFrames;
import flxanimate.FlxAnimate as OriginalFlxAnimate;
import objects.SpriteElement;

import openfl.geom.ColorTransform;

class PsychFlxAnimate extends OriginalFlxAnimate
{
	public function loadAtlasEx(img:FlxGraphicAsset, pathOrStr:String = null, myJson:Dynamic = null)
	{
		// Both the spritemap data and the animation data are needed; Paths can end up with
		// neither, and reading a null string took the whole song down.
		if (pathOrStr == null)
		{
			trace('loadAtlasEx: no spritemap data, the atlas was not loaded.');
			return;
		}

		var animJson:AnimAtlas = null;
		var parsedAnim:Dynamic = null;
		if(myJson is String)
		{
			// The parameter is Dynamic, and a String method called on a Dynamic value has no
			// function pointer on C++ ("Null Function Pointer"). Take the text out as a String
			// first, then work with it.
			var animText:String = cast myJson;
			// The suffix has to come from the JSON itself: this used to test pathOrStr, so passing
			// the animation JSON here read the JSON text as a file name.
			var trimmed:String = animText.trim();
			trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

			if(trimmed == '.json') animText = File.getContent(animText); //is a path
			parsedAnim = haxe.Json.parse(_removeBOM(animText));
		}
		else parsedAnim = myJson;
		fixSymbolElements(parsedAnim);
		animJson = cast parsedAnim;

		var isXml:Null<Bool> = null;
		var myData:Dynamic = pathOrStr;

		var trimmed:String = pathOrStr.trim();
		trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

		if(trimmed == '.json') //Path is json
		{
			myData = File.getContent(pathOrStr);
			isXml = false;
		}
		else if (trimmed.substr(1) == '.xml') //Path is xml
		{
			myData = File.getContent(pathOrStr);
			isXml = true;
		}
		myData = _removeBOM(myData);

		// Automatic if everything else fails
		switch(isXml)
		{
			case true:
				myData = Xml.parse(myData);
			case false:
				myData = haxe.Json.parse(myData);
			case null:
				try
				{
					myData = haxe.Json.parse(myData);
					isXml = false;
					//trace('JSON parsed successfully!');
				}
				catch(e)
				{
					myData = Xml.parse(myData);
					isXml = true;
					//trace('XML parsed successfully!');
				}
		}

		anim._loadAtlas(animJson);
		if(!isXml) frames = FlxAnimateFrames.fromSpriteMap(cast myData, img);
		else frames = FlxAnimateFrames.fromSparrow(cast myData, img);
		origin = anim.curInstance.symbol.transformationPoint;
	}

	override function draw()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		super.draw();
	}

	override function destroy()
	{
		try
		{
			super.destroy();
		}
		catch(e:haxe.Exception)
		{
			// The atlas can be half-built when a load failed, so every part of it is checked.
			if (anim != null)
			{
				anim.curInstance = FlxDestroyUtil.destroy(anim.curInstance);
				anim.stageInstance = FlxDestroyUtil.destroy(anim.stageInstance);
				//anim.metadata = FlxDestroyUtil.destroy(anim.metadata);
				if (anim.metadata != null)
					anim.metadata.destroy();
				anim.symbolDictionary = null;
			}
		}
	}

	function _removeBOM(str:String) //Removes BOM byte order indicator
	{
		if (str.charCodeAt(0) == 0xFEFF) str = str.substr(1); //myData = myData.substr(2);
		return str;
	}

	/**
	 * flxanimate 4.0.0's `FlxElement.fromJSON` reads `SI.bitmap.POS` and `SI.bitmap.N` for
	 * every symbol instance, and its newer loader also checks `SI.ASI`. Adobe Animate's
	 * atlas format (the one V-Slice and P-Slice ship) has no such fields on a symbol
	 * instance: on C++ the read of `.POS` on the missing `bitmap` throws "Null Object
	 * Reference" and the whole atlas stops loading. Give symbol instances those empty
	 * values, so a symbol element is just a symbol with no bitmap of its own.
	 */
	static function fixSymbolElements(anim:Dynamic):Void
	{
		if(anim == null) return;

		var an:Dynamic = Reflect.field(anim, 'AN');
		if(an != null)
		{
			fixAtlasElement(Reflect.field(an, 'STI'));
			fixAtlasTimeline(Reflect.field(an, 'TL'));
		}

		var sd:Dynamic = Reflect.field(anim, 'SD');
		if(sd == null) return;
		var list:Dynamic = Reflect.field(sd, 'S');
		if(list == null || !Std.isOfType(list, Array)) return;
		for (symbol in (cast list : Array<Dynamic>))
		{
			if(symbol == null) continue;
			fixAtlasTimeline(Reflect.field(symbol, 'TL'));
		}
	}

	static function fixAtlasTimeline(timeline:Dynamic):Void
	{
		if(timeline == null) return;
		var layers:Dynamic = Reflect.field(timeline, 'L');
		if(layers == null || !Std.isOfType(layers, Array)) return;
		for (layer in (cast layers : Array<Dynamic>))
		{
			if(layer == null) continue;
			var frames:Dynamic = Reflect.field(layer, 'FR');
			if(frames == null || !Std.isOfType(frames, Array)) continue;
			for (frame in (cast frames : Array<Dynamic>))
			{
				if(frame == null) continue;
				var elements:Dynamic = Reflect.field(frame, 'E');
				if(elements == null || !Std.isOfType(elements, Array)) continue;
				for (element in (cast elements : Array<Dynamic>))
					fixAtlasElement(element);
			}
		}
	}

	static function fixAtlasElement(element:Dynamic):Void
	{
		if(element == null) return;
		var si:Dynamic = Reflect.field(element, 'SI');
		if(si == null) return;

		var bitmap:Dynamic = Reflect.field(si, 'bitmap');
		if(bitmap == null)
		{
			bitmap = {N: null, POS: {x: 0.0, y: 0.0}};
			Reflect.setField(si, 'bitmap', bitmap);
		}
		else
		{
			if(Reflect.field(bitmap, 'N') == null) Reflect.setField(bitmap, 'N', null);
			if(Reflect.field(bitmap, 'POS') == null) Reflect.setField(bitmap, 'POS', {x: 0.0, y: 0.0});
		}
		if(Reflect.field(si, 'ASI') == null) Reflect.setField(si, 'ASI', {});
		if(Reflect.field(si, 'IN') == null) Reflect.setField(si, 'IN', '');
		if(Reflect.field(si, 'TRP') == null) Reflect.setField(si, 'TRP', {x: 0.0, y: 0.0});
	}

	public function pauseAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.pause();
	}
	public function resumeAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.play();
	}

	// ------------------------------------------------------------------------------------------
	// Sprites put inside of the atlas (V-Slice's `animate.internal.elements.FlxSpriteElement`)
	// ------------------------------------------------------------------------------------------

	/**
	 * Every keyframe of the symbols whose name has this in it, for things to be put on them: see `objects.SpriteElement`.
	 */
	public function getFramesWithKeyword(keyword:String):Array<FlxKeyFrame>
	{
		var found:Array<FlxKeyFrame> = [];
		if(anim == null || anim.symbolDictionary == null || keyword == null || keyword.length < 1) return found;

		for (name => symbol in anim.symbolDictionary)
		{
			if(symbol == null || symbol.timeline == null || name.indexOf(keyword) < 0) continue;

			for (layer in symbol.timeline.getList())
			{
				@:privateAccess
				for (keyFrame in layer._keyframes)
					found.push(keyFrame);
			}
		}
		return found;
	}

	/** Puts a sprite on those frames, to be drawn wherever they show up: V-Slice's `FlxSpriteElement`. */
	public function addPlacedSprite(frames:Array<FlxKeyFrame>, sprite:FlxSprite):Void
	{
		if(frames == null || frames.length < 1 || sprite == null) return;

		var element:SpriteElement = new SpriteElement(sprite);
		for (frame in frames)
		{
			if(frame == null) continue;
			@:privateAccess frame._elements.push(element);
		}
	}

	/**
	 * The area a timeline of the atlas takes, on its own coordinates. It's the box V-Slice gives to a sprite that's playing it:
	 * the sprite's position is the corner of that box, and when flipped the art is mirrored inside of it.
	 *
	 * @param matrix   Something the timeline is seen through, like the placement of the animation that plays it.
	 * @param frame    Only this frame of it.
	 */
	public function getTimelineBounds(symbolName:String, ?matrix:FlxMatrix, ?frame:Null<Int>):FlxRect
	{
		var result:FlxRect = FlxRect.get();
		var symbol:FlxSymbol = (anim != null && anim.symbolDictionary != null) ? anim.symbolDictionary.get(symbolName) : null;
		if(symbol == null) return result;

		var seenThrough:FlxMatrix = new FlxMatrix();
		if(matrix != null) seenThrough.copyFrom(matrix);

		var bounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		if(frame != null) addFrameBounds(symbolName, frame, seenThrough, bounds, 0);
		else
		{
			for (i in 0...symbol.length)
				addFrameBounds(symbolName, i, seenThrough, bounds, 0);
		}

		if(bounds[0] > bounds[2] || bounds[1] > bounds[3]) return result; //nothing on it
		return result.set(bounds[0], bounds[1], bounds[2] - bounds[0], bounds[3] - bounds[1]);
	}

	/**
	 * The box the current pose takes in the sprite's own coordinates: x/y is the top-left corner of the art
	 * relative to the sprite position, not just how big it is. flxanimate draws the atlas' limbs at these
	 * coordinates, so a sprite placed by its pose size also has to subtract x/y to put the art on target.
	 */
	public function getCurrentPoseBounds():FlxRect
	{
		if(anim == null || anim.curInstance == null || anim.curInstance.symbol == null || anim.symbolDictionary == null) return FlxRect.get();

		var seenThrough:FlxMatrix = new FlxMatrix();
		if(anim.curInstance.matrix != null) seenThrough.copyFrom(anim.curInstance.matrix);
		seenThrough.translate(anim.curInstance.x, anim.curInstance.y);

		var box:FlxRect = getTimelineBounds(anim.curInstance.symbol.name, seenThrough, anim.curFrame);
		if(box.width < 1 || box.height < 1) return box;
		if(flipX) box.x = -(box.x + box.width);
		if(flipY) box.y = -(box.y + box.height);
		return box;
	}

	var _wholeBox:FlxRect = null;

	/**
	 * The box of the atlas' main timeline, as it is on the file. Kept after the first time, not to be changed.
	 */
	public function getWholeBox():FlxRect
	{
		if(_wholeBox == null)
			_wholeBox = (anim != null && anim.stageInstance != null && anim.stageInstance.symbol != null) ? getTimelineBounds(anim.stageInstance.symbol.name) : FlxRect.get();
		return _wholeBox;
	}

	/**
	 * The box V-Slice uses as a character's origin (`characterOrigin`: half the width, the full height), in the
	 * coordinates of the symbol the sprite is drawing. V-Slice always measures the atlas' whole main timeline,
	 * so an animation played from one of the atlas' own symbols (Kazuha's and Sakura's `idle`) sees that same box
	 * moved by wherever the main timeline puts the symbol.
	 */
	public function getStageOriginBox():FlxRect
	{
		var result:FlxRect = FlxRect.get();
		if(anim == null || anim.stageInstance == null || anim.stageInstance.symbol == null || anim.symbolDictionary == null || frames == null) return result;

		var mainName:String = anim.stageInstance.symbol.name;
		var whole:FlxRect = getWholeBox();
		if(whole.width < 1 || whole.height < 1) return result;
		result.copyFrom(whole);

		var drawnName:String = (anim.curInstance != null && anim.curInstance.symbol != null) ? anim.curInstance.symbol.name : mainName;
		if(drawnName == mainName) return result;

		var placement:FlxMatrix = symbolPlacement(mainName, drawnName);
		if(placement == null) return getTimelineBounds(drawnName);
		var inverse:FlxMatrix = new FlxMatrix();
		inverse.copyFrom(placement);
		if(inverse.a * inverse.d - inverse.b * inverse.c == 0) return getTimelineBounds(drawnName);
		inverse.invert();

		var corners:Array<Array<Float>> = [[result.x, result.y], [result.x + result.width, result.y], [result.x, result.y + result.height], [result.x + result.width, result.y + result.height]];
		var minX:Float = Math.POSITIVE_INFINITY;
		var minY:Float = Math.POSITIVE_INFINITY;
		var maxX:Float = Math.NEGATIVE_INFINITY;
		var maxY:Float = Math.NEGATIVE_INFINITY;
		for(corner in corners)
		{
			var x:Float = inverse.a * corner[0] + inverse.c * corner[1] + inverse.tx;
			var y:Float = inverse.b * corner[0] + inverse.d * corner[1] + inverse.ty;
			if(x < minX) minX = x;
			if(y < minY) minY = y;
			if(x > maxX) maxX = x;
			if(y > maxY) maxY = y;
		}
		return result.set(minX, minY, maxX - minX, maxY - minY);
	}

	// Where the main timeline puts one of the atlas' symbols: the matrix of the first element that shows it.
	function symbolPlacement(mainName:String, symbolName:String):FlxMatrix
	{
		var main:FlxSymbol = anim.symbolDictionary.get(mainName);
		if(main == null || main.timeline == null) return null;

		for(layer in main.timeline.getList())
		{
			if(layer == null) continue;
			@:privateAccess
			for(keyFrame in layer._keyframes)
			{
				if(keyFrame == null) continue;
				for(element in keyFrame.getList())
				{
					if(element == null || element.symbol == null || element.symbol.name != symbolName) continue;
					var result:FlxMatrix = new FlxMatrix();
					if(element.matrix != null) result.copyFrom(element.matrix);
					return result;
				}
			}
		}
		return null;
	}

	// Adds what a symbol shows on one of its frames to the bounds, seen through a matrix
	function addFrameBounds(symbolName:String, frame:Int, matrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		var symbol:FlxSymbol = anim.symbolDictionary.get(symbolName);
		if(symbol == null || symbol.timeline == null || depth > 30) return;

		for (layer in symbol.timeline.getList())
		{
			if(layer == null || (layer.type != null && layer.type.match(Clipper))) continue; //masks aren't drawn

			var layerBounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
			addLayerBounds(layer, frame, matrix, layerBounds, depth);
			if(layerBounds[0] > layerBounds[2] || layerBounds[1] > layerBounds[3]) continue;

			if(layerBounds[0] < bounds[0]) bounds[0] = layerBounds[0];
			if(layerBounds[1] < bounds[1]) bounds[1] = layerBounds[1];
			if(layerBounds[2] > bounds[2]) bounds[2] = layerBounds[2];
			if(layerBounds[3] > bounds[3]) bounds[3] = layerBounds[3];
		}
	}

	// What one layer of a symbol shows on a frame
	function addLayerBounds(layer:FlxLayer, frame:Int, matrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		var keyFrame:FlxKeyFrame = null;
		@:privateAccess
		for (candidate in layer._keyframes)
		{
			if(candidate.index <= frame && frame < candidate.index + candidate.duration)
			{
				keyFrame = candidate;
				break;
			}
		}
		if(keyFrame == null) return;

		for (element in keyFrame.getList())
		{
			if(element == null || !element.visible) continue;

			var elementMatrix:FlxMatrix = new FlxMatrix();
			if(element.matrix != null) elementMatrix.copyFrom(element.matrix);
			elementMatrix.concat(matrix);

			if(element.bitmap != null)
			{
				var limb = (frames != null) ? frames.getByName(element.bitmap) : null;
				if(limb == null) continue;

				// The ones rotated on the image are drawn the right way up
				var rotated:Bool = (limb.angle != FlxFrameAngle.ANGLE_0);
				var limbWidth:Float = rotated ? limb.frame.height : limb.frame.width;
				var limbHeight:Float = rotated ? limb.frame.width : limb.frame.height;
				for (corner in [[0.0, 0.0], [limbWidth, 0.0], [0.0, limbHeight], [limbWidth, limbHeight]])
				{
					var pointX:Float = corner[0] * elementMatrix.a + corner[1] * elementMatrix.c + elementMatrix.tx;
					var pointY:Float = corner[0] * elementMatrix.b + corner[1] * elementMatrix.d + elementMatrix.ty;
					if(pointX < bounds[0]) bounds[0] = pointX;
					if(pointY < bounds[1]) bounds[1] = pointY;
					if(pointX > bounds[2]) bounds[2] = pointX;
					if(pointY > bounds[3]) bounds[3] = pointY;
				}
				continue;
			}

			if(element.symbol == null || element.symbol.name == null) continue;

			var child:FlxSymbol = anim.symbolDictionary.get(element.symbol.name);
			if(child == null) continue;

			var childFrame:Int = childFrameOf(element, child.length, frame - keyFrame.index);
			addFrameBounds(element.symbol.name, childFrame, elementMatrix, bounds, depth + 1);
		}
	}

	// The frame of a symbol that's shown on the given frame of its parent
	static function childFrameOf(element:FlxElement, length:Int, passed:Int):Int
	{
		if(element.symbol == null) return 0;
		if(element.symbol.type == SymbolT.MovieClip || element.symbol.type == SymbolT.Button) return 0;

		var first:Int = element.symbol.firstFrame;
		if(length < 1) return 0;
		return (first + passed) % length;
	}

	override function parseElement(instance:FlxElement, m:FlxMatrix, colorFilter:ColorTransform, ?filterInstance:{?instance:FlxElement} = null,
		?cameras:Array<FlxCamera> = null, ?scrollFactor:FlxPoint = null)
	{
		var placed:SpriteElement = Std.downcast(instance, SpriteElement);
		if(placed == null)
		{
			super.parseElement(instance, m, colorFilter, filterInstance, cameras, scrollFactor);
			return;
		}

		if(placed.visible && placed.sprite != null) drawPlacedSprite(placed, m, colorFilter, filterInstance != null, (cameras != null) ? cameras : this.cameras);
	}

	/**
	 * Draws a sprite that was put on one of the atlas' frames, as part of the atlas: on the coordinates of the symbol the frame
	 * is of (`parent` takes those to where the symbol is being drawn), and from there like any sprite is drawn on the screen.
	 * Its corner is at its position minus its offset, it's scaled and turned around its origin and mirrored inside of its own size.
	 *
	 * The details are V-Slice's (flixel-animate's `FlxSpriteElement`): the sprite isn't made part of the symbol, it draws itself as
	 * it would anywhere else, only somewhere else and turned.
	 * - Its position is taken through everything the symbol went through to where that ends up on the screen.
	 * - Its angle gets the angle the symbol ends up with added to it. It isn't scaled, skewed or mirrored by the symbol or by the
	 *   atlas: a mirrored symbol counts as one turned around, and the scripts of the characters whose mouth is on a mirrored face
	 *   turn it by about 180 degrees to have it upright again.
	 * - A texture atlas counts as a sprite the size of its whole timeline, with its corner where that area starts, and its origin is
	 *   the middle of the first image of its spritesheet (what the sprite had as a frame when it was loaded).
	 */
	function drawPlacedSprite(placed:SpriteElement, parent:FlxMatrix, color:ColorTransform, filterin:Bool, cameras:Array<FlxCamera>):Void
	{
		var sprite:FlxSprite = Std.downcast(placed.sprite, FlxSprite);
		if(sprite == null || !sprite.visible || sprite.alpha <= 0) return;

		// the atlas it shows, when it's one
		var inner:PsychFlxAnimate = Std.downcast(sprite, PsychFlxAnimate);
		if(inner == this) return;

		var boxX:Float = 0;
		var boxY:Float = 0;
		var boxWidth:Float = sprite.frameWidth;
		var boxHeight:Float = sprite.frameHeight;
		var pivotX:Float = sprite.origin.x;
		var pivotY:Float = sprite.origin.y;
		var innerSymbol:String = null;
		if(inner != null)
		{
			if(inner.anim == null || inner.anim.curInstance == null || inner.anim.curInstance.symbol == null || inner.anim.stageInstance == null) return;

			innerSymbol = inner.anim.curInstance.symbol.name;
			var box:FlxRect = inner.getWholeBox();
			boxX = box.x;
			boxY = box.y;
			boxWidth = box.width;
			boxHeight = box.height;

			pivotX = boxWidth * 0.5;
			pivotY = boxHeight * 0.5;
			var first = (inner.frames != null && inner.frames.frames != null) ? inner.frames.frames[0] : null;
			if(first != null && first.frame != null)
			{
				var turned:Bool = (first.angle != FlxFrameAngle.ANGLE_0);
				pivotX = (turned ? first.frame.height : first.frame.width) * 0.5;
				pivotY = (turned ? first.frame.width : first.frame.height) * 0.5;
			}
		}
		else if(sprite.frame == null) return;

		// What the atlas still does to everything it draws after `parent` (see `drawLimb()`): scaled and turned around its origin.
		// The sprite has to come out as if none of that was done to it, so it's undone here beforehand
		var own:FlxMatrix = new FlxMatrix();
		if(!filterin)
		{
			own.scale(scale.x, scale.y);
			if(bakedRotationAngle <= 0 && angle != 0) own.rotate(angle * Math.PI / 180);
		}

		var whole:FlxMatrix = new FlxMatrix();
		whole.copyFrom(parent);
		whole.tx = whole.ty = 0;
		whole.concat(own);
		var symbolAngle:Float = Math.atan2(whole.b, whole.a);

		var undone:FlxMatrix = new FlxMatrix();
		undone.copyFrom(own);
		if(undone.a * undone.d - undone.b * undone.c == 0) return;
		undone.invert();

		var local:FlxMatrix = new FlxMatrix();
		local.translate(-boxX, -boxY);
		if(sprite.flipX)
		{
			local.scale(-1, 1);
			local.translate(boxWidth, 0);
		}
		if(sprite.flipY)
		{
			local.scale(1, -1);
			local.translate(0, boxHeight);
		}
		local.translate(-pivotX, -pivotY);
		local.scale(sprite.scale.x, sprite.scale.y);
		local.rotate(sprite.angle * Math.PI / 180 + symbolAngle);
		local.translate(pivotX - sprite.offset.x, pivotY - sprite.offset.y);
		local.concat(undone);
		local.translate(parent.a * sprite.x + parent.c * sprite.y + parent.tx, parent.b * sprite.x + parent.d * sprite.y + parent.ty);

		var tinted:ColorTransform = color;
		if(sprite.alpha < 1)
		{
			tinted = new ColorTransform(color.redMultiplier, color.greenMultiplier, color.blueMultiplier, color.alphaMultiplier * sprite.alpha,
				color.redOffset, color.greenOffset, color.blueOffset, color.alphaOffset);
		}

		if(inner == null)
		{
			drawLimb(sprite.frame, local, tinted, filterin, null, null, cameras);
			return;
		}

		var instanceMatrix:FlxMatrix = inner.anim.curInstance.matrix;
		if(instanceMatrix != null)
		{
			var placedWhole:FlxMatrix = new FlxMatrix();
			placedWhole.copyFrom(instanceMatrix);
			placedWhole.concat(local);
			local = placedWhole;
		}
		drawOtherTimeline(inner, innerSymbol, inner.anim.curFrame, local, tinted, filterin, cameras, 0);
	}

	// What a symbol of another atlas shows on one of its frames, drawn by this one (where, how and with what this one is drawn).
	function drawOtherTimeline(other:PsychFlxAnimate, symbolName:String, frame:Int, matrix:FlxMatrix, color:ColorTransform, filterin:Bool,
		cameras:Array<FlxCamera>, depth:Int):Void
	{
		var symbol:FlxSymbol = other.anim.symbolDictionary.get(symbolName);
		if(symbol == null || depth > 30) return;

		// (the layers of a timeline are listed from the front one to the back one)
		var layers = symbol.timeline.getList();
		var index:Int = layers.length;
		while(--index >= 0)
		{
			var layer:FlxLayer = layers[index];
			if(layer == null || (layer.type != null && layer.type.match(Clipper))) continue;

			var keyFrame:FlxKeyFrame = null;
			@:privateAccess
			for (candidate in layer._keyframes)
			{
				if(candidate.index <= frame && frame < candidate.index + candidate.duration)
				{
					keyFrame = candidate;
					break;
				}
			}
			if(keyFrame == null) continue;

			for (element in keyFrame.getList())
			{
				if(element == null || !element.visible) continue;

				var elementMatrix:FlxMatrix = new FlxMatrix();
				if(element.matrix != null) elementMatrix.copyFrom(element.matrix);
				elementMatrix.concat(matrix);

				if(element.bitmap != null)
				{
					var limb = (other.frames != null) ? other.frames.getByName(element.bitmap) : null;
					if(limb != null) drawLimb(limb, elementMatrix, color, filterin, null, null, cameras);
					continue;
				}

				if(element.symbol == null || element.symbol.name == null) continue;

				var child:FlxSymbol = other.anim.symbolDictionary.get(element.symbol.name);
				if(child == null) continue;

				var childFrame:Int = childFrameOf(element, child.length, frame - keyFrame.index);
				drawOtherTimeline(other, element.symbol.name, childFrame, elementMatrix, color, filterin, cameras, depth + 1);
			}
		}
	}
}