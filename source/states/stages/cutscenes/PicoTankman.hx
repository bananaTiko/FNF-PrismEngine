package states.stages.cutscenes;


import openfl.filters.ShaderFilter;
import shaders.DropShadowScreenspace;
import states.stages.erect.TankErect;
import cutscenes.CutsceneHandler;
import objects.Subtitles;

class PicoTankman {
    public function new(stage:TankErect) {
        this.stage = stage;
    }
    public function preloadCutscene() {
		var shader = new DropShadowScreenspace();
		shader.baseBrightness = -46;
		shader.baseHue = -38;
		shader.baseContrast = -25;
		shader.baseSaturation = -20;
    	shader.angle = 45;
		shader.threshold = 0.3;
		shaderCamera = new ShaderFilter(shader);
		tankmanEnding = new FlxAtlasSprite(520,350,"erect/cutscene/tankmanEnding");
		cutsceneSounds = new FlxSound().loadEmbedded(Paths.sound('erect/endCutscene'));
		bgSprite = new FunkinSprite(0, 0);
		bgSprite.makeSolidColor(2000, 2500, 0xFF000000);
		bgSprite.cameras = [stage.camOther]; // Show over the HUD but below the video.
		bgSprite.alpha = 0;
		PlayState.instance.add(bgSprite);
	}
	var cutscene:CutsceneHandler;
	var stage:TankErect;
	var shaderCamera:ShaderFilter;
	var rimlightCamera:FlxCamera;
	var tankmanEnding:FlxAtlasSprite;
	var cutsceneSounds:FlxSound;
	var bgSprite:FunkinSprite;
	var subtitles:Subtitles;

	public function playCutscene() {
		var game = PlayState.instance;
		cutscene = new CutsceneHandler();
		FlxG.sound.list.add(cutsceneSounds);

		//The ending ships translated captions; nothing was assigning them before.
		subtitles = new Subtitles(0, 90, 'bottom');
		subtitles.cameras = [stage.camOther];
		game.add(subtitles);
		subtitles.assignSubtitles('songs/' + game.songName + '/subtitles/end-cutscene', cutsceneSounds);

		cutsceneSounds.play();
		var tankmanPos:Array<Float> = [500,500];
		cutscene.endTime = 320/24;
		cutscene.onStart = () -> {
			FlxTween.tween(game.camHUD,{alpha:0},1);
			FlxTween.tween(game.camFollow,{ x:tankmanPos[0] + 320, y:tankmanPos[1] - 70}, 2.8, { ease:FlxEase.expoOut});
			game.defaultCamZoom = 0.65;
			game.dad.visible = false;
			tankmanEnding.playAnimation("tankman stress ending", true, false, false);
    		cutsceneSounds.play();
		};
		cutscene.finishCallback = () ->{
			endCutscene();
		};
		cutscene.skipCallback = function()
		{
			endCutscene();
		};
		cutscene.timer(176/24,() ->{
			stage.boyfriend.playAnim("laughEnd",true);
		});
		cutscene.timer(270/24,() ->{
			FlxTween.tween(game.camFollow,{ x:tankmanPos[0] + 320, y:tankmanPos[1] - 370}, 2, { ease:FlxEase.quadInOut});
      		FlxTween.tween(bgSprite, {alpha: 1}, 2, null);
		});
		rimlightCamera = new FlxCamera();
    	rimlightCamera.bgColor = 0x00FFFFFF; // Show the game scene behind the camera.
		
		rimlightCamera.filters = [shaderCamera];
    	FlxG.cameras.add(rimlightCamera, false);
    	// P-Slice inserts this pass right below the HUD camera; flixel 5.6 has no
    	// FlxG.cameras.insert, so swap the two camera sprites' render order instead
    	FlxG.game.swapChildren(rimlightCamera.flashSprite, game.camHUD.flashSprite);
		@:privateAccess{
			stage.applyAbotShader(tankmanEnding);
			game.canPause = false;
		}
		game.add(tankmanEnding);
		cutscene.objects.push(tankmanEnding);
		game.inCutscene = true;
	}

	function endCutscene()
	{
		// The camera list belongs to the game, not to the state, so the extra pass has to
		// go back or it stays on every screen from here on. The sound is stopped too, or
		// skipping the cutscene leaves it playing over the results.
		if (cutsceneSounds != null)
			cutsceneSounds.stop();
		if (rimlightCamera != null)
		{
			FlxG.cameras.remove(rimlightCamera);
			rimlightCamera = null;
		}
		PlayState.instance.endSong();
	}
}