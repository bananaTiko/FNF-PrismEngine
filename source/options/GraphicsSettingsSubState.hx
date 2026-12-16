package options;

import objects.Character;

class GraphicsSettingsSubState extends BaseOptionsMenu
{
	var antialiasingOption:Int;
	var boyfriend:Character = null;
	public function new()
	{
		title = Language.getPhrase('graphics_menu', 'Graphics Settings');
		rpcTitle = 'Graphics Settings Menu'; //for Discord Rich Presence

		boyfriend = new Character(840, 170, 'bf', true);
		boyfriend.setGraphicSize(Std.int(boyfriend.width * 0.75));
		boyfriend.updateHitbox();
		boyfriend.dance();
		boyfriend.animation.finishCallback = function (name:String) boyfriend.dance();
		boyfriend.visible = false;

		//I'd suggest using "Low Quality" as an example for making your own option since it is the simplest here
		var option:Option = new Option('Low Quality', //Name
			'If checked, disables some background details,\ndecreases loading times and improves performance.', //Description
			'lowQuality', //Save data variable name
			BOOL); //Variable type
		addOption(option);

		var option:Option = new Option('Anti-Aliasing',
			'If unchecked, disables anti-aliasing, increases performance\nat the cost of sharper visuals.',
			'antialiasing',
			BOOL);
		option.onChange = onChangeAntiAliasing; //Changing onChange is only needed if you want to make a special interaction after it changes the value
		addOption(option);
		antialiasingOption = optionsArray.length-1;

		#if desktop
		var option:Option = new Option('Widescreen',
			"If checked, the game fills the whole window instead of leaving black bars\nat the sides, by showing more of the level on wide monitors.",
			'widescreen',
			BOOL);
		option.onChange = onChangeWidescreen;
		addOption(option);
		#end

		var option:Option = new Option('Shaders', //Name
			"If unchecked, disables shaders.\nIt's used for some visual effects, and also CPU intensive for weaker PCs.", //Description
			'shaders',
			BOOL);
		addOption(option);

		var option:Option = new Option('GPU Caching', //Name
			"If checked, allows the GPU to be used for caching textures, decreasing RAM usage.\nDon't turn this on if you have a shitty Graphics Card.", //Description
			'cacheOnGPU',
			BOOL);
		addOption(option);

		#if !html5 //Apparently other framerates isn't correctly supported on Browser? Probably it has some V-Sync shit enabled by default, idk
		var option:Option = new Option('Framerate Mode',
			'VSync matches your monitor\'s refresh rate,\nUnlimited lets the game draw as fast as it can,\nand Limited uses the Framerate setting below.',
			'framerateMode',
			STRING,
			['VSync', 'Limited', 'Unlimited']);
		option.onChange = onChangeFramerate;
		addOption(option);

		var option:Option = new Option('Framerate',
			"Pretty self explanatory, isn't it?\nOnly used when Framerate Mode is set to Limited.",
			'framerate',
			INT);
		addOption(option);

		option.minValue = backend.Framerate.MIN;
		option.maxValue = backend.Framerate.MAX;
		option.changeValue = 1;
		option.scrollSpeed = 120; // holding left/right sweeps the whole range in a few seconds
		option.defaultValue = Std.int(FlxMath.bound(backend.Framerate.refreshRate(), option.minValue, option.maxValue));
		option.displayFormat = '%v FPS';
		option.onChange = onChangeFramerate;
		#end

		#if windows
		// Windows-only: these act on the player's own desktop, so they stay off until
		// the player turns them on. See backend/DesktopFx.
		var option:Option = new Option('Desktop Effects',
			"If checked, Windows screen effects, hiding the taskbar and the wallpaper\ncommands are allowed. Off keeps them all blocked.",
			'desktopEffects',
			BOOL);
		addOption(option);
		#end

		super();
		insert(1, boyfriend);
	}

	function onChangeAntiAliasing()
	{
		for (sprite in members)
		{
			var sprite:FlxSprite = cast sprite;
			if(sprite != null && (sprite is FlxSprite) && !(sprite is FlxText)) {
				sprite.antialiasing = ClientPrefs.data.antialiasing;
			}
		}
	}

	function onChangeWidescreen()
	{
		backend.Widescreen.refresh();
	}

	function onChangeFramerate()
	{
		backend.Framerate.apply();
	}

	override function changeSelection(change:Int = 0)
	{
		super.changeSelection(change);
		boyfriend.visible = (antialiasingOption == curSelected);
	}
}