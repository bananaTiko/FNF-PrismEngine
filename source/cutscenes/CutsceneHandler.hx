package cutscenes;

import flixel.FlxBasic;
import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;
import flixel.addons.display.FlxPieDial;

typedef CutsceneEvent = {
	var time:Float;
	var func:Void->Void;
}

class CutsceneHandler extends FlxBasic
{
	public var timedEvents:Array<CutsceneEvent> = [];
	public var skipCallback:Void->Void = null;
	public var onStart:Void->Void = null;
	public var endTime:Float = 0;
	public var objects:Array<FlxSprite> = [];
	public var music:String = null;

	final _timeToSkip:Float = 1;
	var _canSkip:Bool = false;
	public var holdingTime:Float = 0;
	public var skipSprite:FlxPieDial;
	public var finishCallback:Void->Void = null;
	/** The track this cutscene started, so the end or skip block can stop it again. */
	var cutsceneTrack:FlxSound = null;

	public function new(canSkip:Bool = true)
	{
		super();

		timer(0, function()
		{
			if(music != null)
			{
				//A missing track used to fall through to flixel's default beep, which sounds
				//exactly like the game being broken: skip the music and say what is missing.
				var hasTrack:Bool = Paths.fileExists('music/$music.ogg', SOUND) || Paths.fileExists('music/$music.mp3', SOUND);
				if(hasTrack)
				{
					FlxG.sound.playMusic(Paths.music(music), 0, false);
					//playMusic returns Void in this flixel, so take the track it started.
					cutsceneTrack = FlxG.sound.music;
					if(cutsceneTrack != null) cutsceneTrack.fadeIn();
				}
				else FlxG.log.warn('Cutscene music "$music" is missing');
			}
			if(onStart != null) onStart();
		});
		FlxG.state.add(this);

		this._canSkip = canSkip;
		if(canSkip)
		{
			skipSprite = new FlxPieDial(0, 0, 40, FlxColor.WHITE, 40, true, 24);
			skipSprite.replaceColor(FlxColor.BLACK, FlxColor.TRANSPARENT);
			skipSprite.x = FlxG.width - (skipSprite.width + 80);
			skipSprite.y = FlxG.height - (skipSprite.height + 72);
			skipSprite.amount = 0;
			skipSprite.cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
			FlxG.state.add(skipSprite);
		}
	}

	private var cutsceneTime:Float = 0;
	private var firstFrame:Bool = false;
	override function update(elapsed)
	{
		super.update(elapsed);

		if(FlxG.state != PlayState.instance || !firstFrame)
		{
			firstFrame = true;
			return;
		}

		cutsceneTime += elapsed;
		while(timedEvents.length > 0 && timedEvents[0].time <= cutsceneTime)
		{
			timedEvents[0].func();
			timedEvents.shift();
		}
		
		if(_canSkip && cutsceneTime > 0.1)
		{
			if(Controls.instance.pressed('accept'))
				holdingTime = MathUtils.clamp(holdingTime + elapsed, 0, _timeToSkip);
			else if (holdingTime > 0)
				holdingTime = Math.max(0, FlxMath.lerp(holdingTime, -0.1, FlxMath.bound(elapsed * 3, 0, 1)));

			updateSkipAlpha();
		}

		if(endTime <= cutsceneTime || holdingTime >= _timeToSkip)
		{
			if(holdingTime >= _timeToSkip)
			{
				trace('skipped cutscene');
				if(skipCallback != null)
					skipCallback();
			}
			else finishCallback();

			if(cutsceneTrack != null)
			{
				cutsceneTrack.stop();
				cutsceneTrack = null;
			}

			for (spr in objects)
			{
				spr.kill();
				PlayState.instance.remove(spr);
				spr.destroy();
			}
			
			skipSprite = FlxDestroyUtil.destroy(skipSprite);
			destroy();
			PlayState.instance.remove(this);
		}
	}

	function updateSkipAlpha()
	{
		if(skipSprite == null) return;

		skipSprite.amount = MathUtils.clamp((holdingTime / _timeToSkip) * 1.025, 0, 1);
		skipSprite.alpha = FlxMath.remapToRange(skipSprite.amount, 0.025, 1, 0, 1);
	}

	public function push(spr:FlxSprite)
	{
		objects.push(spr);
	}

	public function timer(time:Float, func:Void->Void)
	{
		timedEvents.push({time: time, func: func});
		timedEvents.sort(sortByTime);
	}

	function sortByTime(Obj1:CutsceneEvent, Obj2:CutsceneEvent):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.time, Obj2.time);
	}
}