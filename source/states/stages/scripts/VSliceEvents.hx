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

		switch (eventName)
		{
			case 'Vslice Scroll Speed':
				if (game.songSpeedType != "constant")
				{
					if (flValue1 == null) flValue1 = 1;
					if (flValue2 == null) flValue2 = 0;

					var newValue:Float = ClientPrefs.getGameplaySetting('scrollspeed', 1.0) * flValue1;
					if (flValue2 <= 0)
					{
						// a tween from an earlier event would keep writing its own target over this one
						if (game.songSpeedTween != null)
						{
							game.songSpeedTween.cancel();
							game.songSpeedTween = null;
						}
						game.songSpeed = newValue;
					}
					else
						game.songSpeedTween = FlxTween.tween(game, {songSpeed: newValue}, flValue2 / game.playbackRate, {ease: FlxEase.quadInOut, onComplete:
							function(twn:FlxTween)
							{
								game.songSpeedTween = null;
							}
						});
				}

			case 'Set Camera Bopping': // P-Slice event notes
				var val1 = Std.parseFloat(value1);
				var val2 = Std.parseFloat(value2);
				game.camZoomingMult = !Math.isNaN(val2) ? val2 : 1;
				game.camZoomingFrequency = !Math.isNaN(val1) ? val1 : 4;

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
				game.isCameraOnForcedPos = true;

				var targetx = floaties[0];
				var targety = floaties[1];
				var dur = floaties[2] * (Conductor.stepCrochet / 1000);
				switch (value1)
				{
					case "bf" | "0":
						targetx += game.boyfriend.getMidpoint().x - 100 - boyfriend.cameraPosition[0] + game.boyfriendCameraOffset[0];
						targety += game.boyfriend.getMidpoint().y - 100 + boyfriend.cameraPosition[1] + game.boyfriendCameraOffset[1];
					case "dad" | "1":
						targetx += game.dad.getMidpoint().x + 150 + dad.cameraPosition[0] + game.opponentCameraOffset[0];
						targety += game.dad.getMidpoint().y - 100 + dad.cameraPosition[1] + game.opponentCameraOffset[1];
					case "gf" | "2":
						// the stage can have no girlfriend at all, then the offset is all we can use
						if (game.gf != null)
						{
							targetx += game.gf.getMidpoint().x + gf.cameraPosition[0] - game.girlfriendCameraOffset[0];
							targety += game.gf.getMidpoint().y + gf.cameraPosition[1] - game.girlfriendCameraOffset[1];
						}
				}

				if (ease == "classic" || ease == "instant")
				{
					game.camFollow.x = targetx;
					game.camFollow.y = targety;
					if (ease == "instant") FlxG.camera.snapToTarget();
				}
				else
				{
					var easeFunc = psychlua.LuaUtils.getTweenEaseByString(ease);
					if (camTween != null) camTween.cancel();
					camTween = FlxTween.tween(game.camFollow, {x: targetx, y: targety}, dur, {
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
				var targetZoom = floaties[1] * game.defaultStageZoom;
				zoomTween = FlxTween.tween(this, {defaultCamZoom: targetZoom}, (Conductor.stepCrochet / 1000) * floaties[0], {
					onStart: (x) ->
					{
						game.camZoomingDecay = 7;
					},
					ease: easeFunc,
					onComplete: (x) ->
					{
						defaultCamZoom = targetZoom;
						game.camZoomingDecay = 1;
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
