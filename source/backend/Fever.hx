package backend;

import objects.FeverVisualizer;

/**
 * Fever mode: an opt-in, chart or script driven "power up" that paints a rainbow spectrum
 * over the HUD while it runs.
 *
 * Ported from Unknown-Engine (`UnknownTeam-CN/Unknown-Engine`):
 *   - `source/states/PlayState.hx:285-292`  fields
 *   - `source/states/PlayState.hx:2968-2984` chart event switch
 *   - `source/states/PlayState.hx:3014-3145` the state machine
 *   - `source/objects/FeverVisualizer.hx`   the drawing half, now in this tree
 *
 * The upstream version kept every field on `PlayState`. This tree keeps the same behaviour in
 * one static place so `PlayState` only needs four small calls, and so charts, Lua, HScript and
 * the chart editor all drive the same code:
 *
 *   PlayState.create()   -> Fever.attach(new FeverVisualizer());
 *   PlayState.update()   -> Fever.tick(elapsed);            (optional: the visualizer ticks too)
 *   PlayState.onEvent()  -> Fever.handleEvent(name, value1, value2);
 *   PlayState pause/resume/destroy -> Fever.pause() / resume() / reset()
 *
 * Chart events (same names and values as upstream, so a chart ports unchanged):
 *   "Fever Enabled"  value1 true/false   - turns the system on; "false" clears all conditions
 *   "Fever Mode"     value1 misses|accuracy|combo, value2 number - adds or overwrites a condition
 *   "Fever Check"    value1 all|any      - starts watching the conditions every frame
 *   "Fever Launch"   value1 on|off       - starts/stops the Fever ("on" needs the Ready state)
 *
 * Conditions latch: once they pass, `ready` stays true until the Fever is turned off, so a
 * player who drops a note after the check still keeps the reward. That is upstream behaviour.
 */
class Fever
{
	/** Fired when the Fever starts. PlayState points this at the `onFeverStart` script hook. */
	public static var onStart:Void->Void = null;
	/** Fired when the Fever ends, including a manual stop. `onFeverEnd` script hook. */
	public static var onEnd:Void->Void = null;
	/** Fired once when the conditions latch. Upstream called `onFeverReady`. */
	public static var onReady:Void->Void = null;
	/** Fired whenever enabled/ready/active changes, so scripts can read the new values. */
	public static var onChange:Void->Void = null;

	/** True while the chart has switched the system on. Scripts can launch without it. */
	public static var enabled(default, null):Bool = false;
	/** Conditions were met at least once this song. */
	public static var ready(default, null):Bool = false;
	/** The Fever is running right now. */
	public static var active(default, null):Bool = false;
	/** Still watching the conditions. */
	public static var checking(default, null):Bool = false;
	/** Game is paused: the state machine and the drawing both hold still. */
	public static var paused(default, null):Bool = false;
	/** 'all' (default) or 'any', for `Fever Check`. */
	public static var mode(default, null):String = 'all';

	public static var visualizer(get, never):FeverVisualizer;
	static var _visualizer:FeverVisualizer = null;
	static inline function get_visualizer():FeverVisualizer return _visualizer;

	static var conditions:Array<FeverCondition> = [];

	public static function attach(v:FeverVisualizer):Void
	{
		_visualizer = v;
		reset();
	}

	public static function detach():Void
	{
		if (_visualizer != null)
			_visualizer.destroySoft();
		_visualizer = null;
	}

	/** Clears every condition and stops the Fever. Called per song and from `Fever Enabled false`. */
	public static function reset():Void
	{
		conditions = [];
		enabled = false;
		ready = false;
		checking = false;
		paused = false;
		mode = 'all';

		if (active)
		{
			active = false;
			if (onEnd != null) onEnd();
		}
		if (_visualizer != null)
		{
			_visualizer.running = false;
			_visualizer.paused = false;
		}
		if (onChange != null) onChange();
	}

	public static function setEnabled(enable:Bool):Void
	{
		enabled = enable;
		if (!enable)
		{
			// Upstream: turning it off clears the whole setup, not just the flag.
			conditions = [];
			checking = false;
			ready = false;
			mode = 'all';
			if (active) stop();
		}
		if (onChange != null) onChange();
	}

	/**
	 * Adds one condition. `misses` compares total misses <= value, `accuracy` compares the
	 * rating percent >= value, `combo` compares the current combo >= value.
	 * A second condition of the same kind replaces the first, like upstream.
	 */
	public static function addCondition(type:String, value:String):Void
	{
		var kind:String = (type != null) ? type.toLowerCase().trim() : '';
		if (kind != 'misses' && kind != 'accuracy' && kind != 'combo')
		{
			FlxG.log.warn('Fever Mode: unknown type "$kind", expected misses/accuracy/combo.');
			return;
		}

		var num:Float = Std.parseFloat(value);
		if (Math.isNaN(num))
		{
			FlxG.log.warn('Fever Mode: "$value" is not a valid number.');
			return;
		}

		for (cond in conditions)
		{
			if (cond.type == kind)
			{
				cond.value = num;
				return;
			}
		}
		conditions.push({type: kind, value: num});
	}

	/** Starts watching the conditions. `checkMode` is 'all' (default) or 'any'. */
	public static function startCheck(?checkMode:String):Void
	{
		if (!enabled)
		{
			// Upstream also refuses to check while the system is off, so a chart that forgot
			// "Fever Enabled" behaves the same way here.
			FlxG.log.warn('Fever Check: Fever is disabled, run "Fever Enabled" first.');
			return;
		}
		if (conditions.length <= 0)
		{
			FlxG.log.warn('Fever Check: no conditions yet, run "Fever Mode" first.');
			return;
		}

		mode = (checkMode != null && checkMode.toLowerCase().trim() == 'any') ? 'any' : 'all';
		checking = true;
		evaluate(); // also evaluate right away, as upstream does
	}

	/**
	 * True when every (`all`) or any (`any`) condition passes. Latches `ready` once it does.
	 * A plain read: calling it twice in a frame changes nothing else.
	 */
	public static function evaluate():Bool
	{
		if (conditions.length <= 0) return false;
		if (ready) return true;

		var satisfied:Int = 0;
		for (cond in conditions)
			if (checkCondition(cond.type, cond.value)) satisfied++;

		var passed:Bool = (mode == 'any') ? (satisfied > 0) : (satisfied >= conditions.length);
		if (passed)
		{
			ready = true;
			checking = false;
			if (onChange != null) onChange();
			if (onReady != null) onReady();
		}
		return passed;
	}

	static function checkCondition(type:String, value:Float):Bool
	{
		var play:PlayState = PlayState.instance;
		if (play == null) return false;

		return switch (type)
		{
			case 'misses': (play.songMisses <= value);
			case 'accuracy': (play.ratingPercent * 100 >= value);
			case 'combo': (play.combo >= value);
			default: false;
		}
	}

	/** Starts the Fever. Needs the conditions solved when the chart declared any. */
	public static function launch():Void
	{
		if (active) return;
		if (conditions.length > 0 && !ready)
		{
			FlxG.log.warn('Fever Launch: not ready yet, conditions are not met.');
			return;
		}

		active = true;
		if (_visualizer != null)
		{
			// The music usually starts after the visualizer was built, and a pause drops the
			// audio channel, so rebind here (upstream does the same in `launchFever`).
			_visualizer.bindMusic();
			_visualizer.running = true;
			_visualizer.paused = paused;
		}
		if (onChange != null) onChange();
		if (onStart != null) onStart();
	}

	/** Stops a running Fever. `ready` stays latched, so it can be launched again at once. */
	public static function stop():Void
	{
		if (!active) return;
		active = false;
		if (_visualizer != null) _visualizer.running = false;
		if (onChange != null) onChange();
		if (onEnd != null) onEnd();
	}

	/**
	 * Launch helper for chart events and scripts. With no argument it starts the Fever if the
	 * conditions allow it. An "off"/"false"/"0"/"stop" value stops it instead.
	 */
	public static function tryLaunch(?eventValue:String):Void
	{
		if (eventValue != null)
		{
			var value:String = eventValue.toLowerCase().trim();
			if (value == 'off' || value == 'false' || value == '0' || value == 'stop')
			{
				stop();
				return;
			}
		}

		// A script launch with no chart conditions has nothing to wait for, so allow it.
		// With conditions, look once first: a launch on the same frame the last note landed
		// should work instead of costing a frame.
		if (conditions.length > 0 && !ready)
		{
			evaluate();
			if (!ready) return;
		}
		launch();
	}

	/** Freezes the Fever during a pause. The state and the latch are kept. */
	public static function pause():Void
	{
		paused = true;
		if (_visualizer != null) _visualizer.paused = true;
	}

	/** Resumes after a pause and rebinds the audio the pause dropped. */
	public static function resume():Void
	{
		paused = false;
		if (_visualizer != null)
		{
			_visualizer.paused = false;
			if (active) _visualizer.bindMusic();
		}
	}

	/**
	 * One update step. Safe to call twice per frame: it only reads state and sets the latch,
	 * nothing accumulates. `FeverVisualizer` calls it, so `PlayState` does not have to.
	 */
	public static function tick(elapsed:Float):Void
	{
		if (paused) return;

		if (enabled && checking && !ready)
			evaluate();

		if (_visualizer != null && _visualizer.running != active)
			_visualizer.running = active;
	}

	/**
	 * Handles the four chart events. Returns true when `name` was one of them, so PlayState can
	 * add a single case and keep its own switch short.
	 */
	public static function handleEvent(name:String, value1:String, value2:String):Bool
	{
		switch (name)
		{
			case 'Fever Enabled':
				var enable:Bool = value1 != null
					&& (value1.toLowerCase().trim() == 'true' || value1.trim() == '1');
				setEnabled(enable);
				return true;

			case 'Fever Mode':
				addCondition(value1, value2);
				return true;

			case 'Fever Check':
				startCheck(value1);
				return true;

			case 'Fever Launch':
				tryLaunch(value1);
				return true;
		}
		return false;
	}

	/** Debug / mods-menu summary, for example `misses<=2, combo>=50`. */
	public static function conditionSummary():String
	{
		var parts:Array<String> = [];
		for (cond in conditions)
		{
			var op:String = (cond.type == 'misses') ? '<=' : '>=';
			parts.push('${cond.type}$op${Std.int(cond.value)}');
		}
		return parts.join(', ');
	}
}

private typedef FeverCondition =
{
	var type:String;
	var value:Float;
}
