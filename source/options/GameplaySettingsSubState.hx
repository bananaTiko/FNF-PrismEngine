package options;

class GameplaySettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('gameplay_menu', 'Gameplay Settings');
		rpcTitle = 'Gameplay Settings Menu'; //for Discord Rich Presence

		//I'd suggest using "Downscroll" as an example for making your own option since it is the simplest here
		var option:Option = new Option('Downscroll', //Name
			'If checked, notes go Down instead of Up, simple enough.', //Description
			'downScroll', //Save data variable name
			BOOL); //Variable type
		addOption(option);

		var option:Option = new Option('Middlescroll',
			'If checked, your notes get centered.',
			'middleScroll',
			BOOL);
		addOption(option);

		var option:Option = new Option('Opponent Notes',
			'If unchecked, opponent notes get hidden.',
			'opponentStrums',
			BOOL);
		addOption(option);

		var option:Option = new Option('Skip Countdown',
			'If checked, the song starts without the 3-2-1-GO countdown.',
			'skipCountdown',
			BOOL);
		addOption(option);

		var option:Option = new Option('Subtitles',
			'If checked, song lyrics and cutscene dialogue are shown as subtitles.',
			'subtitles',
			BOOL);
		addOption(option);

		var option:Option = new Option('Miss Sounds',
			'If checked, a quick note plays every time you miss.',
			'missSounds',
			BOOL);
		addOption(option);

		var option:Option = new Option('Colorful Stage Scoring',
			'If checked, uses Project SEKAI judgements (PERFECT/GREAT/GOOD/BAD), its 41.7/83.3/108.3/125ms windows and its combo-based score multiplier.',
			'sekaiScoring',
			BOOL);
		addOption(option);

		var option:Option = new Option('Judgement Preset:',
			'Overrides the hit window sliders with a preset. Custom uses your own windows.',
			'judgementPreset',
			STRING,
			['Custom', 'Lenient', 'Kade', 'Strict', 'ITG']);
		addOption(option);

		var option:Option = new Option('Bad and Shit Break Combo',
			'If checked, hitting a note badly or worse resets your combo, like Psych Plus does.',
			'badShitBreakCombo',
			BOOL);
		addOption(option);

		var option:Option = new Option('Ghost Tapping',
			"If checked, you won't get misses from pressing keys\nwhile there are no notes able to be hit.",
			'ghostTapping',
			BOOL);
		addOption(option);
		
		var option:Option = new Option('Auto Pause',
			"If checked, the game automatically pauses if the screen isn't on focus.",
			'autoPause',
			BOOL);
		addOption(option);
		option.onChange = onChangeAutoPause;

		var option:Option = new Option('Disable Reset Button',
			"If checked, pressing Reset won't do anything.",
			'noReset',
			BOOL);
		addOption(option);

		var option:Option = new Option('Sustains as One Note',
			"If checked, Hold Notes can't be pressed if you miss,\nand count as a single Hit/Miss.\nUncheck this if you prefer the old Input System.",
			'guitarHeroSustains',
			BOOL);
		addOption(option);

		var option:Option = new Option('Hitsound Volume',
			'Funny notes does \"Tick!\" when you hit them.',
			'hitsoundVolume',
			PERCENT);
		addOption(option);
		option.scrollSpeed = 1.6;
		option.minValue = 0.0;
		option.maxValue = 1;
		option.changeValue = 0.1;
		option.decimals = 1;
		option.onChange = onChangeHitsoundVolume;

		var option:Option = new Option('Rating Offset',
			'Changes how late/early you have to hit for a "Sick!"\nHigher values mean you have to hit later.',
			'ratingOffset',
			INT);
		option.displayFormat = '%vms';
		option.scrollSpeed = 20;
		option.minValue = -30;
		option.maxValue = 30;
		addOption(option);

		var option:Option = new Option('Sick! Hit Window',
			'Changes the amount of time you have\nfor hitting a "Sick!" in milliseconds.',
			'sickWindow',
			FLOAT);
		option.displayFormat = '%vms';
		option.scrollSpeed = 15;
		option.minValue = 15.0;
		option.maxValue = 45.0;
		option.changeValue = 0.1;
		addOption(option);

		var option:Option = new Option('Good Hit Window',
			'Changes the amount of time you have\nfor hitting a "Good" in milliseconds.',
			'goodWindow',
			FLOAT);
		option.displayFormat = '%vms';
		option.scrollSpeed = 30;
		option.minValue = 15.0;
		option.maxValue = 90.0;
		option.changeValue = 0.1;
		addOption(option);

		var option:Option = new Option('Bad Hit Window',
			'Changes the amount of time you have\nfor hitting a "Bad" in milliseconds.',
			'badWindow',
			FLOAT);
		option.displayFormat = '%vms';
		option.scrollSpeed = 60;
		option.minValue = 15.0;
		option.maxValue = 135.0;
		option.changeValue = 0.1;
		addOption(option);

		var option:Option = new Option('Safe Frames',
			'Changes how many frames you have for\nhitting a note earlier or late.',
			'safeFrames',
			FLOAT);
		option.scrollSpeed = 5;
		option.minValue = 2;
		option.maxValue = 10;
		option.changeValue = 0.1;
		addOption(option);

		var option:Option = new Option('Freeplay Grouping:',
			'How the Freeplay list is grouped.\nDefault keeps weeks and mods in load order, Alphabetically\nheads each letter, and Modpack keeps one pack together.',
			'groupSongsBy',
			STRING,
			['Default', 'Alphabetically', 'Modpack']);
		addOption(option);

		var option:Option = new Option('Score System:',
			'Which rules turn judgements into a score and an accuracy.\nPsych is the classic Psych scoring, Wife3 is Etterna\'s,\nand osu!mania and V-Slice use their own maths.',
			'scoreSystem',
			STRING,
			['Psych', 'Wife3', 'osu!mania', 'V-Slice']);
		addOption(option);

		var option:Option = new Option('Health Icon Bounce:',
			'How the health icons settle after each beat.\nOld is the classic quick pop, Lerp is slower,\nand Spring dips under its size before it rests.',
			'healthIconBounce',
			STRING,
			['Old', 'Lerp', 'Spring']);
		addOption(option);

		var option:Option = new Option('Script Hot Reload',
			'If checked, saving a loaded .lua or .hx script while the game runs\nrebuilds that one script on the next frame.',
			'scriptHotReload',
			BOOL);
		addOption(option);
		option.onChange = onChangeScriptHotReload;

		var option:Option = new Option('Favourite Songs Menu Theme',
			'If checked, the menus play one of your starred Freeplay songs\ninstead of the usual menu track.',
			'favsAsMenuTheme',
			BOOL);
		addOption(option);
		option.onChange = onChangeFavsMenuTheme;

		super();
	}

	function onChangeHitsoundVolume()
		FlxG.sound.play(Paths.sound('hitsound'), ClientPrefs.data.hitsoundVolume);

	function onChangeAutoPause()
		FlxG.autoPause = ClientPrefs.data.autoPause;

	function onChangeFavsMenuTheme()
	{
		//The next menu state swaps the track without restarting the one already playing.
		MusicBeatState.invalidateMenuTheme();
	}

	function onChangeScriptHotReload()
	{
		#if sys
		debug.HotReload.setEnabled(ClientPrefs.data.scriptHotReload);
		#end
	}
}
