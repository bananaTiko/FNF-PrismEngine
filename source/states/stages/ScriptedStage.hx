package states.stages;

import flixel.FlxBasic;
import flixel.FlxSubState;
import objects.Note;
import objects.Note.EventNote;
import substates.GameOverSubstate;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
#end

/**
 * A stage built by a `.hx` script instead of a class, for stages the game has no class for.
 *
 * A stage JSON opts in with `"script": "myStage"`; the file is looked up the same way every
 * other script is, at `scripts/stages/myStage.hx` in the current mod and then the shared
 * folder. The script gets `stage` and may define any of the BaseStage callbacks as plain
 * functions (`create`, `createPost`, `beatHit`, `stepHit`, `eventCalled`, `goodNoteHit`, ...);
 * every one of them is optional.
 */
class ScriptedStage extends BaseStage
{
	#if HSCRIPT_ALLOWED
	/**
	 * BaseStage runs create() from its constructor, before a `new ScriptedStage(path)` caller
	 * could assign the path, so the path is handed over through this one-shot slot instead.
	 */
	static var pendingScript:String = null;
	#end

	public var scriptPath:String = null;

	#if HSCRIPT_ALLOWED
	public var script:HScript = null;
	#end

	/** Builds the stage from `scriptName`, or returns null when there is no such script. */
	public static function tryLoad(scriptName:String):ScriptedStage
	{
		#if HSCRIPT_ALLOWED
		var path:String = findScript(scriptName);
		if (path == null) return null;

		pendingScript = path;
		var stage:ScriptedStage = new ScriptedStage();
		pendingScript = null;
		if (stage.script == null) return null;
		return stage;
		#else
		return null;
		#end
	}

	public static function findScript(scriptName:String):String
	{
		var rel:String = 'scripts/stages/$scriptName.hx';

		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(rel);
		if (FileSystem.exists(modPath)) return modPath;
		#end

		var shared:String = Paths.getSharedPath(rel);
		if (FileSystem.exists(shared)) return shared;
		return null;
	}

	// Script-facing aliases: BaseStage's add/remove/insert are private, and HScript cannot
	// always reach a private method through reflection.
	public function stageAdd(obj:FlxBasic) return add(obj);
	public function stageInsert(position:Int, obj:FlxBasic) return insert(position, obj);
	public function stageRemove(obj:FlxBasic, splice:Bool = false) return remove(obj, splice);

	override function create()
	{
		#if HSCRIPT_ALLOWED
		if (pendingScript == null) return;

		scriptPath = pendingScript;
		try
		{
			script = new HScript(null, scriptPath, null, false);
		}
		catch (e:Dynamic)
		{
			FlxG.log.warn('Scripted stage "$scriptPath" failed to load: $e');
			script = null;
		}
		if (script == null) return;

		script.set('stage', this);
		callScript('create', []);
		#end
	}

	override function createPost() callScript('createPost', []);
	override function countdownTick(count:Countdown, num:Int) callScript('countdownTick', [count, num]);
	override function startSong() callScript('startSong', []);

	override function beatHit() callScript('beatHit', [curBeat]);
	override function stepHit() callScript('stepHit', [curStep]);
	override function sectionHit() callScript('sectionHit', [curSection]);

	override function closeSubState() callScript('closeSubState', []);
	override function openSubState(sub:FlxSubState) callScript('openSubState', [sub]);
	override function gameOverStart(sub:GameOverSubstate) callScript('gameOverStart', [sub]);

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
		callScript('eventCalled', [eventName, value1, value2, flValue1, flValue2, strumTime]);
	override function eventPushed(event:EventNote) callScript('eventPushed', [event]);
	override function eventPushedUnique(event:EventNote) callScript('eventPushedUnique', [event]);

	override function startNextDialogue(dialogueCount:Int) callScript('startNextDialogue', [dialogueCount]);
	override function onSkipDialogue(dialogueCount:Int) callScript('onSkipDialogue', [dialogueCount]);

	override function goodNoteHit(note:Note) callScript('goodNoteHit', [note]);
	override function opponentNoteHit(note:Note) callScript('opponentNoteHit', [note]);
	override function noteMiss(note:Note) callScript('noteMiss', [note]);
	override function noteMissPress(direction:Int) callScript('noteMissPress', [direction]);

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		callScript('update', [elapsed]);
	}

	override function destroy()
	{
		#if HSCRIPT_ALLOWED
		if (script != null)
		{
			callScript('destroy', []);
			script.destroy();
			script = null;
		}
		#end
		super.destroy();
	}

	function callScript(func:String, args:Array<Dynamic>):Void
	{
		#if HSCRIPT_ALLOWED
		if (script == null) return;

		try
		{
			if (script.exists(func)) script.call(func, args);
		}
		catch (e:Dynamic)
		{
			FlxG.log.warn('Scripted stage callback "$func" failed: $e');
		}
		#end
	}
}
