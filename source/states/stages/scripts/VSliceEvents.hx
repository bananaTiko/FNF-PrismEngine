package states.stages.scripts;

/**
 * Port of P-Slice's `mikolka.stages.scripts.VSliceEvents`.
 *
 * Handles the V-Slice style events that aren't part of vanilla Psych:
 * "Vslice Scroll Speed", "Set Camera Bopping", "Target Camera" and "Zoom Camera".
 * Add it to a stage with `new VSliceEvents();` in `create()`.
 */
class VSliceEvents extends BaseStage
{
	var zoomTween:FlxTween;
	var camTween:FlxTween;

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		#if js
		// I hate you JS part 2
		value1 = Std.string(value1);
		value2 = Std.string(value2);
		#end

		// `game` is untyped on BaseStage. Reading and writing PlayState properties through a
		// Dynamic throws "Invalid field" on C++ (songSpeed and camZooming* are get/set
		// properties), so every field goes through a typed reference instead.
		var ps:states.PlayState = cast game;
		if (ps == null) return;

		switch (eventName)
		{
			case 'Vslice Scroll Speed':
				if (ps.songSpeedType != "constant")
				{
					if (flValue1 == null) flValue1 = 1;
					if (flValue2 == null) flValue2 = 0;

					var newValue:Float = ClientPrefs.getGameplaySetting('scrollspeed', 1.0) * flValue1;
					// a tween from an earlier event would keep writing its own target over this one
					if (ps.songSpeedTween != null)
					{
						ps.songSpeedTween.cancel();
						ps.songSpeedTween = null;
					}
					if (flValue2 <= 0)
					{
						ps.songSpeed = newValue;
					}
					else
					{
						// Tween a plain box and copy the value in: songSpeed is a setter, and a
						// property tween would go through the same Dynamic path that fails on C++.
						var speedBox = {value: ps.songSpeed};
						ps.songSpeedTween = FlxTween.tween(speedBox, {value: newValue}, flValue2 / ps.playbackRate, {ease: FlxEase.quadInOut, onUpdate:
							function(twn:FlxTween)
							{
								ps.songSpeed = speedBox.value;
							},
							onComplete:
							function(twn:FlxTween)
							{
								ps.songSpeed = newValue;
								if (ps.songSpeedTween == twn) ps.songSpeedTween = null;
							}
						});
					}
				}

			case 'Set Camera Bopping': // P-Slice event notes
				var val1 = Std.parseFloat(value1);
				var val2 = Std.parseFloat(value2);
				ps.camZoomingMult = !Math.isNaN(val2) ? val2 : 1;
				ps.camZoomingFrequency = !Math.isNaN(val1) ? val1 : 4;

			case 'Target Camera': // P-Slice event notes val1: char val2: x,y,dur,ease
				var keyValues = value2.split(",");
				if (keyValues.length != 4)
				{
					trace("INVALID EVENT VALUE");
					return;
				}
				var ease = keyValues.pop().toLowerCase();
				var floaties = keyValues.map(s -> Std.parseFloat(s));
				if (hasNaN(floaties))
				{
					trace("INVALID FLOATIES");
					return;
				}

				@:privateAccess
				ps.isCameraOnForcedPos = true;

				var targetx = floaties[0];
				var targety = floaties[1];
				var dur = floaties[2] * (Conductor.stepCrochet / 1000);
				switch (value1)
				{
					case "bf" | "0":
						targetx += ps.boyfriend.getMidpoint().x - 100 - boyfriend.cameraPosition[0] + ps.boyfriendCameraOffset[0];
						targety += ps.boyfriend.getMidpoint().y - 100 + boyfriend.cameraPosition[1] + ps.boyfriendCameraOffset[1];
					case "dad" | "1":
						targetx += ps.dad.getMidpoint().x + 150 + dad.cameraPosition[0] + ps.opponentCameraOffset[0];
						targety += ps.dad.getMidpoint().y - 100 + dad.cameraPosition[1] + ps.opponentCameraOffset[1];
					case "gf" | "2":
						// the stage can have no girlfriend at all, then the offset is all we can use
						if (ps.gf != null)
						{
							targetx += ps.gf.getMidpoint().x + gf.cameraPosition[0] - ps.girlfriendCameraOffset[0];
							targety += ps.gf.getMidpoint().y + gf.cameraPosition[1] - ps.girlfriendCameraOffset[1];
						}
				}

				if (ease == "classic" || ease == "instant")
				{
					ps.camFollow.x = targetx;
					ps.camFollow.y = targety;
					if (ease == "instant") FlxG.camera.snapToTarget();
				}
				else
				{
					var easeFunc = psychlua.LuaUtils.getTweenEaseByString(ease);
					if (camTween != null) camTween.cancel();
					camTween = FlxTween.tween(ps.camFollow, {x: targetx, y: targety}, dur, {
						ease: easeFunc,
						onComplete: s ->
						{
							camTween = null;
						}
					});
				}

			case 'Zoom Camera': // defaultCamZoom
				var keyValues = value1.split(",");
				if (keyValues.length != 2)
				{
					trace("INVALID EVENT VALUE");
					return;
				}
				var floaties = keyValues.map(s -> Std.parseFloat(s));
				if (hasNaN(floaties))
				{
					trace("INVALID FLOATIES");
					return;
				}
				var easeFunc = psychlua.LuaUtils.getTweenEaseByString(value2);
				if (zoomTween != null) zoomTween.cancel();
				var targetZoom = floaties[1] * ps.defaultStageZoom;
				zoomTween = FlxTween.tween(this, {defaultCamZoom: targetZoom}, (Conductor.stepCrochet / 1000) * floaties[0], {
					onStart: (x) ->
					{
						ps.camZoomingDecay = 7;
					},
					ease: easeFunc,
					onComplete: (x) ->
					{
						defaultCamZoom = targetZoom;
						ps.camZoomingDecay = 1;
						zoomTween = null;
					}
				});
		}
	}

	static function hasNaN(values:Array<Float>):Bool
	{
		for (value in values)
			if (Math.isNaN(value)) return true;

		return false;
	}
}
