package states.stages.objects;

import backend.VsliceOptions;
import objects.Character;

/**
 * Port of P-Slice's `mikolka.stages.objects.PhillyLights`.
 * Handles the "Philly Glow" event for a given street sprite + window position, so stages that
 * draw their own Philly street can do `new PhillyLights(phillyStreet, 875, 635, colors);`.
 */
class PhillyLights extends BaseStage
{
	// For Philly Glow events
	var blammedLightsBlack:FlxSprite;
	var phillyGlowGradient:PhillyGlowGradient;
	var phillyGlowParticles:FlxTypedGroup<PhillyGlowParticle>;
	var phillyWindowEvent:BGSprite;
	var curLightEvent:Int = -1;

	var phillyStreet:FlxSprite;
	var X:Float;
	var Y:Float;
	var phillyLightsColors:Array<FlxColor>;

	/**
	 * @param phillyStreet The street sprite the lights get inserted behind
	 * @param windowX X position of the window that lights up
	 * @param windowY Y position of the window that lights up
	 * @param colors Colors the lights cycle through
	 */
	public function new(phillyStreet:FlxSprite, windowX:Float, windowY:Float, colors:Array<FlxColor>)
	{
		super();
		this.phillyStreet = phillyStreet;
		phillyLightsColors = colors;
		X = windowX;
		Y = windowY;
	}

	override function eventPushed(event:objects.Note.EventNote)
	{
		switch (event.event)
		{
			case "Philly Glow":
				blammedLightsBlack = new FlxSprite(FlxG.width * -0.5, FlxG.height * -0.5).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.BLACK);
				blammedLightsBlack.visible = false;
				insert(members.indexOf(phillyStreet), blammedLightsBlack);

				phillyWindowEvent = new BGSprite('philly/window', X, Y, 0.3, 0.3);
				phillyWindowEvent.setGraphicSize(Std.int(phillyWindowEvent.width * 0.85));
				phillyWindowEvent.updateHitbox();
				phillyWindowEvent.visible = false;
				insert(members.indexOf(blammedLightsBlack) + 1, phillyWindowEvent);

				phillyGlowGradient = new PhillyGlowGradient(-400, 225);
				phillyGlowGradient.visible = false;
				insert(members.indexOf(blammedLightsBlack) + 1, phillyGlowGradient);
				if (!VsliceOptions.FLASHBANG) phillyGlowGradient.intendedAlpha = 0.7;

				Paths.image('philly/particle'); // precache philly glow particle image
				phillyGlowParticles = new FlxTypedGroup<PhillyGlowParticle>();
				phillyGlowParticles.visible = false;
				insert(members.indexOf(phillyGlowGradient) + 1, phillyGlowParticles);
		}
	}

	override function update(elapsed:Float)
	{
		if (phillyGlowParticles != null)
		{
			phillyGlowParticles.forEachAlive(function(particle:PhillyGlowParticle)
			{
				if (particle.alpha <= 0) particle.kill();
			});
		}
	}

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		switch (eventName)
		{
			case "Philly Glow":
				//the sprites are made by eventPushed, and script events can arrive without it
				if (phillyGlowGradient == null || phillyLightsColors.length < 1) return;
				if (flValue1 == null || flValue1 <= 0) flValue1 = 0;
				var lightId:Int = Math.round(flValue1);

				var chars:Array<Character> = [boyfriend, gf, dad];
				switch (lightId)
				{
					case 0:
						if (phillyGlowGradient.visible)
						{
							doFlash();
							if (VsliceOptions.CAM_ZOOMING)
							{
								FlxG.camera.zoom += 0.5;
								camHUD.zoom += 0.1;
							}

							blammedLightsBlack.visible = false;
							phillyWindowEvent.visible = false;
							phillyGlowGradient.visible = false;
							phillyGlowParticles.visible = false;
							curLightEvent = -1;

							for (who in chars)
								who.color = FlxColor.WHITE;

							phillyStreet.color = FlxColor.WHITE;
						}

					case 1: // turn on
						curLightEvent = FlxG.random.int(0, phillyLightsColors.length - 1, [curLightEvent]);
						var color:FlxColor = phillyLightsColors[curLightEvent];

						if (!phillyGlowGradient.visible)
						{
							doFlash();
							if (VsliceOptions.CAM_ZOOMING)
							{
								FlxG.camera.zoom += 0.5;
								camHUD.zoom += 0.1;
							}

							blammedLightsBlack.visible = true;
							blammedLightsBlack.alpha = 1;
							phillyWindowEvent.visible = true;
							phillyGlowGradient.visible = true;
							phillyGlowParticles.visible = true;
						}
						else if (VsliceOptions.FLASHBANG)
						{
							var colorButLower:FlxColor = color;
							colorButLower.alpha = 64;
							FlxG.camera.flash(colorButLower, 0.5, null, true);
						}

						var charColor:FlxColor = color;
						if (!VsliceOptions.FLASHBANG) charColor.saturation *= 0.5;
						else charColor.saturation *= 0.75;

						for (who in chars)
							who.color = charColor;

						phillyGlowParticles.forEachAlive(function(particle:PhillyGlowParticle)
						{
							particle.color = color;
						});
						phillyGlowGradient.color = color;
						phillyWindowEvent.color = color;

						color.brightness *= 0.5;
						phillyStreet.color = color;

					case 2: // spawn particles
						if (!VsliceOptions.LOW_QUALITY)
						{
							var particlesNum:Int = FlxG.random.int(8, 12);
							var width:Float = (2000 / particlesNum);
							//"spawn particles" before "turn on" leaves curLightEvent at -1
							if (curLightEvent < 0 || curLightEvent >= phillyLightsColors.length)
								curLightEvent = FlxG.random.int(0, phillyLightsColors.length - 1);
							var color:FlxColor = phillyLightsColors[curLightEvent];
							for (j in 0...3)
							{
								for (i in 0...particlesNum)
								{
									var particle:PhillyGlowParticle = phillyGlowParticles.recycle(PhillyGlowParticle);
									particle.x = -400 + width * i + FlxG.random.float(-width / 5, width / 5);
									particle.y = phillyGlowGradient.originalY + 200 + (FlxG.random.float(0, 125) + j * 40);
									particle.color = color;
									phillyGlowParticles.add(particle);
								}
							}
						}
						phillyGlowGradient.bop();
				}
		}
	}

	function doFlash()
	{
		var color:FlxColor = FlxColor.WHITE;
		if (!VsliceOptions.FLASHBANG) color.alphaFloat = 0.5;

		FlxG.camera.flash(color, 0.15, null, true);
	}
}
