package backend.ui;

import flixel.util.FlxDestroyUtil;
import flixel.math.FlxPoint;

class PsychUITab extends FlxSprite
{
	public var name(default, set):String;
	public var text:FlxText;
	public var menu:FlxSpriteGroup = new FlxSpriteGroup();

	public function new(name:String)
	{
		super();
		if(PsychUITheme.DARK)
			loadGraphic(PsychUITheme.tab(1, 1, false));
		else
		{
			makeGraphic(1, 1, FlxColor.WHITE);
			color = FlxColor.BLACK;
			alpha = 0.6;
		}

		@:bypassAccessor this.name = name;
		text = new FlxText(0, 0, 100, name);
		text.alignment = CENTER;
	}

	override function draw()
	{
		super.draw();

		if(visible && text != null && text.exists && text.visible)
		{
			text.x = x;
			text.y = y + height/2 - text.height/2;
			text.draw();
		}
	}

	override function destroy()
	{
		text = FlxDestroyUtil.destroy(text);
		menu = FlxDestroyUtil.destroy(menu);
		super.destroy();
	}
	
	public function updateMenu(parent:PsychUIBox, elapsed:Float)
	{
		if(menu != null && menu.exists && menu.active)
		{
			menu.scrollFactor.set(parent.scrollFactor.x, parent.scrollFactor.y);
			menu.update(elapsed);
		}
	}

	public function drawMenu(parent:PsychUIBox)
	{
		if(menu != null && menu.exists && menu.visible)
		{
			menu.x = parent.x;
			menu.y = parent.y + parent.tabHeight;
			menu.draw();
		}
	}

	public function resize(width:Int, height:Int)
	{
		if(PsychUITheme.DARK)
		{
			loadGraphic(PsychUITheme.tab(width, height, _darkSelected));
			updateHitbox();
		}
		else
		{
			setGraphicSize(width, height);
			updateHitbox();
		}
		text.fieldWidth = width;
	}

	/**
	 * Dark skin only: the selected tab uses the lighter atlas strip. The colour
	 * tint is skipped there, because tinting the grey art makes it muddy.
	 */
	var _darkSelected:Bool = false;
	public var darkSelected(get, set):Bool;
	function get_darkSelected():Bool
	{
		return _darkSelected;
	}
	function set_darkSelected(v:Bool):Bool
	{
		if(_darkSelected == v && graphic != null)
			return _darkSelected = v;

		_darkSelected = v;
		if(PsychUITheme.DARK)
		{
			loadGraphic(PsychUITheme.tab(Std.int(Math.max(1, width)), Std.int(Math.max(1, height)), v));
			updateHitbox();
		}
		return v;
	}

	function set_name(v:String)
	{
		text.text = v;
		return (name = v);
	}


	override function set_cameras(v:Array<FlxCamera>)
	{
		text.cameras = v;
		menu.cameras = v;
		return super.set_cameras(v);
	}

	override function set_camera(v:FlxCamera)
	{
		text.camera = v;
		menu.camera = v;
		return super.set_camera(v);
	}
}