package states;

import flixel.util.FlxGradient;

/**
 * In-engine replacement for the native error alert. The alert is a modal the OS draws on top of
 * a frozen render loop, so the trace cannot be read past the first screenful and nothing can be
 * copied out of it. This shows the same text where it can be scrolled and reported from.
 *
 * Nothing here loads game assets: a crash can come from the asset system, so the background is
 * drawn with `makeGraphic`/`FlxGradient` and every asset lookup that could throw is guarded.
 */
class CrashState extends MusicBeatState
{
	public static inline var ISSUES_URL:String = 'https://github.com/bananaTiko/FNF-PrismEngine/issues';

	static inline var HEADER_HEIGHT:Int = 108;
	static inline var FOOTER_HEIGHT:Int = 96;

	var errorMsg:String;
	var crashPath:String;

	var errorTxt:FlxText;
	var scrollY:Float = 0;
	var maxScroll:Float = 0;

	public function new(errorMsg:String, ?crashPath:String = null)
	{
		super();
		this.errorMsg = errorMsg;
		this.crashPath = crashPath;
	}

	override function create():Void
	{
		super.create();

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF140A0C);
		bg.scrollFactor.set();
		add(bg);

		try
		{
			var gradient:FlxSprite = FlxGradient.createGradientFlxSprite(FlxG.width, FlxG.height, [0xFF3F1717, 0xFFB24D4D]);
			gradient.blend = ADD;
			gradient.alpha = 0.5;
			gradient.scrollFactor.set();
			add(gradient);
		}
		catch (e:Dynamic)
			FlxG.log.warn('Crash screen gradient could not be drawn: $e');

		// The body scrolls underneath the header and footer bars, which is what keeps long
		// traces from running over the title or the prompts.
		errorTxt = new FlxText(24, HEADER_HEIGHT + 16, FlxG.width - 48, errorMsg);
		errorTxt.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, LEFT);
		errorTxt.wordWrap = true;
		errorTxt.scrollFactor.set();
		add(errorTxt);

		maxScroll = Math.max(0, errorTxt.height - (FlxG.height - HEADER_HEIGHT - FOOTER_HEIGHT - 32));

		var headerBar:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, HEADER_HEIGHT, 0xE6000000);
		headerBar.scrollFactor.set();
		add(headerBar);

		var title:FlxText = new FlxText(0, 22, FlxG.width, 'GAME CRASH');
		title.setFormat(Paths.font('vcr.ttf'), 48, FlxColor.RED, CENTER);
		title.scrollFactor.set();
		add(title);

		var subtitle:FlxText = new FlxText(0, title.y + title.height + 2, FlxG.width, 'Prism Engine hit an error it could not recover from.');
		subtitle.setFormat(Paths.font('vcr.ttf'), 16, 0xFFFFB0B0, CENTER);
		subtitle.scrollFactor.set();
		add(subtitle);

		var footerBar:FlxSprite = new FlxSprite(0, FlxG.height - FOOTER_HEIGHT).makeGraphic(FlxG.width, FOOTER_HEIGHT, 0xE6000000);
		footerBar.scrollFactor.set();
		add(footerBar);

		var prompts:FlxText = new FlxText(0, FlxG.height - FOOTER_HEIGHT + 12, FlxG.width, 'ESC - QUIT          ENTER - REPORT ON GITHUB');
		prompts.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER);
		prompts.scrollFactor.set();
		add(prompts);

		var footerInfo:String = crashPath != null ? 'Crash dump: $crashPath\n' : '';
		if (maxScroll > 0) footerInfo += 'Scroll: mouse wheel / UP-DOWN';
		if (footerInfo.length > 0)
		{
			var info:FlxText = new FlxText(24, prompts.y + prompts.height + 4, FlxG.width - 48, footerInfo);
			info.setFormat(Paths.font('vcr.ttf'), 12, 0xFFC8C8C8, LEFT);
			info.wordWrap = true;
			info.scrollFactor.set();
			add(info);
		}
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		if (FlxG.mouse.wheel != 0)
			scrollBy(-FlxG.mouse.wheel * 60);
		if (FlxG.keys.pressed.UP || FlxG.keys.pressed.PAGEUP)
			scrollBy(-540 * elapsed);
		if (FlxG.keys.pressed.DOWN || FlxG.keys.pressed.PAGEDOWN)
			scrollBy(540 * elapsed);

		if (FlxG.keys.justPressed.ESCAPE)
			quit();
		else if (FlxG.keys.justPressed.ENTER)
		{
			try
				FlxG.openURL(ISSUES_URL)
			catch (e:Dynamic)
				FlxG.log.warn('Could not open the issues page: $e');
		}
	}

	function scrollBy(amount:Float):Void
	{
		if (maxScroll <= 0 || errorTxt == null) return;
		scrollY = Math.max(0, Math.min(maxScroll, scrollY + amount));
		errorTxt.y = HEADER_HEIGHT + 16 - scrollY;
	}

	function quit():Void
	{
		#if sys
		Sys.exit(0);
		#end
	}
}
