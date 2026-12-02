package debug;

import flixel.FlxG;
import haxe.Timer;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.text.TextField;
import openfl.text.TextFormat;

/**
 * Non-blocking strip along the bottom of the window that shows the latest script errors.
 * Repeats fold into `[x7] message` instead of filling the screen, and entries expire on their
 * own after `lifetime` seconds.
 *
 * It hangs off the stage instead of a state or a camera, so it keeps working while states
 * change, and it takes no mouse input, so the F1 script console still gets every key.
 */
class ScriptErrorOverlay extends Sprite
{
	public static var instance:ScriptErrorOverlay = null;

	public static var maxEntries:Int = 6;
	public static var lifetime:Float = 6;

	static inline var MAX_LINE_LENGTH:Int = 220;
	static inline var FONT_SIZE:Int = 14;

	var entries:Array<OverlayEntry> = [];
	var dirty:Bool = false;

	var background:Shape;
	var label:TextField;

	public static function push(message:String):Void
	{
		if (instance == null) instance = new ScriptErrorOverlay();
		instance.attach();
		instance.add(message);
	}

	public static function clear():Void
	{
		if (instance == null) return;
		instance.entries = [];
		instance.dirty = true;
	}

	function new()
	{
		super();

		instance = this;
		mouseEnabled = false;
		mouseChildren = false;
		visible = false;

		background = new Shape();
		addChild(background);

		label = new TextField();
		label.selectable = false;
		label.mouseEnabled = false;
		label.multiline = true;
		label.wordWrap = true;
		label.defaultTextFormat = new TextFormat('_sans', FONT_SIZE, 0xFF6B6B);
		label.x = 6;
		label.y = 6;
		addChild(label);

		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	/** The stage can be missing on the very first report, so this runs again on every frame. */
	function attach():Void
	{
		if (parent == null && FlxG.stage != null)
			FlxG.stage.addChild(this);
	}

	function add(message:String):Void
	{
		if (message == null) return;

		message = message.replace('\r', '').replace('\n', ' ');
		if (message.length > MAX_LINE_LENGTH)
			message = message.substr(0, MAX_LINE_LENGTH) + '...';

		var now:Float = Timer.stamp();
		for (entry in entries)
		{
			if (entry.message == message)
			{
				entry.count++;
				entry.lastSeen = now;
				dirty = true;
				return;
			}
		}

		entries.push({message: message, count: 1, lastSeen: now});
		while (entries.length > maxEntries)
			entries.shift();

		dirty = true;
	}

	function onEnterFrame(_):Void
	{
		attach();

		var now:Float = Timer.stamp();
		var before:Int = entries.length;
		entries = entries.filter(entry -> now - entry.lastSeen < lifetime);
		if (entries.length != before) dirty = true;

		if (!dirty) return;
		dirty = false;

		visible = entries.length > 0;
		if (!visible) return;

		if (FlxG.stage == null) return;

		var lines:Array<String> = [
			for (entry in entries) entry.count > 1 ? '[x${entry.count}] ${entry.message}' : entry.message
		];
		lines.push('(full details in the F1 console / log)');

		var stageWidth:Float = FlxG.stage.stageWidth;
		var stageHeight:Float = FlxG.stage.stageHeight;

		label.width = stageWidth - 12;
		label.text = lines.join('\n');
		label.height = label.textHeight + 6;

		var boxHeight:Float = label.height + 12;
		background.graphics.clear();
		background.graphics.beginFill(0x000000, 0.7);
		background.graphics.drawRect(0, 0, stageWidth, boxHeight);
		background.graphics.endFill();

		y = stageHeight - boxHeight;
	}
}

private typedef OverlayEntry =
{
	var message:String;
	var count:Int;
	var lastSeen:Float;
}
