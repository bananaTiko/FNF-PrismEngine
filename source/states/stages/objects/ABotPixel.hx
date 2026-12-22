package states.stages.objects;

import objects.visualizers.SpectrumSource;

class ABotPixel extends FlxSpriteGroup
{
	final VIZ_MAX = 7; //ranges from viz1 to viz7
	final VIZ_POS_X:Array<Float> = [0, 7 * 6, 8 * 6, 9 * 6, 10 * 6, 6 * 6, 7 * 6];
	final VIZ_POS_Y:Array<Float> = [0, -2 * 6, -1 * 6, 0, 0, 1 * 6, 2 * 6];

	public var bg:FlxSprite;
	public var vizSprites:Array<FlxSprite> = [];
	public var eyeBg:FlxSprite;
	public var eyes:FlxSprite;
	public var speakerTop:FlxSprite;
	public var speaker:FlxSprite;

	var spectrum:SpectrumSource;
	var volumes:Array<Float> = [];

	public var snd(default, set):FlxSound;
	function set_snd(changed:FlxSound)
	{
		snd = changed;
		if(spectrum != null) spectrum.sound = changed;
		return snd;
	}

	public function new(x:Float = 0, y:Float = 0)
	{
		super(x, y);
		spectrum = new SpectrumSource(null, 7, 0.35);

		speakerTop = new FlxSprite(-65, -10);
		speakerTop.frames = Paths.getSparrowAtlas('abot/pixel/aBotPixelSpeaker');
		speakerTop.scale.set(6, 6);
		speakerTop.animation.addByPrefix("anim","bop",24,false);
		speakerTop.animation.play('anim', true);
		speakerTop.animation.frameIndex = speakerTop.animation.curAnim.numFrames - 1;
		speakerTop.antialiasing = false;
		speakerTop.updateHitbox();
		add(speakerTop);

		bg = new FlxSprite(90, 20).loadGraphic(Paths.image('abot/pixel/aBotPixelBack'));
        bg.scale.set(6, 6);
		bg.antialiasing = false;
		bg.updateHitbox();
		add(bg);

		var vizX:Float = 0;
		var vizY:Float = 0;
		var vizFrames = Paths.getSparrowAtlas('abot/pixel/aBotVizPixel');
		for (i in 1...VIZ_MAX+1)
		{
			volumes.push(0.0);
			vizX += VIZ_POS_X[i-1];
			vizY += VIZ_POS_Y[i-1];
			var viz:FlxSprite = new FlxSprite(vizX + 140, vizY + 74);
			viz.frames = vizFrames;
			viz.animation.addByPrefix('VIZ', 'viz$i', 0);
			viz.animation.play('VIZ', true);
			viz.animation.curAnim.finish(); //make it go to the lowest point
			viz.antialiasing = false;
            viz.scale.set(6, 6);
			vizSprites.push(viz);
			viz.updateHitbox();
			viz.centerOffsets();
			add(viz);
		}

		eyes = new FlxSprite(-60, 80);
        eyes.frames = Paths.getSparrowAtlas('abot/pixel/abotHead');
        eyes.scale.set(6, 6);
		eyes.animation.addByPrefix('lookleft', 'toleft', 24, false);
		eyes.animation.addByPrefix('lookright', 'toright', 24, false);
		eyes.animation.play('lookright', true);
		eyes.animation.frameIndex = eyes.animation.curAnim.numFrames - 1;
		eyes.updateHitbox();
		add(eyes);

		speaker = abotLol();
	}
	function abotLol() {
		var temp = new FlxSprite(65, -10);
        temp.frames = Paths.getSparrowAtlas('abot/pixel/aBotPixelBody');
		temp.scale.set(6, 6);
		temp.animation.addByPrefix("anim","bop",24,false);
		temp.animation.play('anim', true);
		temp.animation.frameIndex = temp.animation.curAnim.numFrames - 1;
		temp.antialiasing = false;
		temp.updateHitbox();
		add(temp);
		return temp;
	}
	var levelMax:Int = 0;
	var lastBopBeat:Int = -1;
	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// Same as the HD speaker: the per-beat bop calls were commented out in the stages, so the
		// pixel speaker now keeps its own beat clock instead of depending on the spectrum.
		var beat:Int = Conductor.crochet > 0 ? Std.int(Math.max(Conductor.songPosition, 0) / Conductor.crochet) : -1;
		if(beat != lastBopBeat)
		{
			lastBopBeat = beat;
			if(beat >= 0) beatHit();
		}

		if(spectrum == null) return;

		var values:Array<Float> = spectrum.update(elapsed);
		var oldLevelMax = levelMax;
		levelMax = 0;
		for (i in 0...Std.int(Math.min(vizSprites.length, values.length)))
		{
			var animFrame:Int = Math.round(values[i] * 5);
			animFrame = Std.int(Math.abs(FlxMath.bound(animFrame, 0, 5) - 5)); // shitty dumbass flip, cuz dave got da shit backwards lol!
		
			vizSprites[i].animation.curAnim.curFrame = animFrame;
			levelMax = Std.int(Math.max(levelMax, 5 - animFrame));
		}

		if(levelMax >= 4)
		{
			//trace(levelMax);
			//Only on a rise. `<=` also fired when the level held, so the clip restarted every frame.
			if(oldLevelMax < levelMax && (levelMax >= 5 || speaker.animation.frameIndex >= 3))
				beatHit();
		}
	}

	public function beatHit()
	{
		speakerTop.animation.play('anim', true);
	}

	/** Rebinds the spectrum to whatever channel the music is playing into right now. */
	public function initAnalyzer()
	{
		if(spectrum != null) spectrum.reset();
	}

	var lookingAtRight:Bool = true;
	public function lookLeft()
	{
		if(lookingAtRight) eyes.animation.play('lookleft', true);
		lookingAtRight = false;
	}
	public function lookRight()
	{
		if(!lookingAtRight) eyes.animation.play('lookright', true);
		lookingAtRight = true;
	}
}
