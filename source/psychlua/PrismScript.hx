package psychlua;

#if HSCRIPT_ALLOWED

/**
 * `.prism` scripts: the HScript language (Haxe syntax, real engine classes) with the Lua API
 * bolted on by PrismAPI, plus a small header for load order and file sharing.
 *
 * Header, anywhere in the file:
 *   //@priority 10
 *   //@requires other.prism
 *   //@libs codename, vslice
 *   //@include helpers/common.prism
 *
 * `//@include` is not a header read: the line is replaced by the other file's code before the
 * script is parsed, so one script can share helpers instead of copying them.
 */
class PrismScript extends HScript
{
	public static inline var EXTENSION:String = '.prism';
	static inline var PRIORITY_TAG:String = '//@priority';
	static inline var REQUIRES_TAG:String = '//@requires';
	static inline var LIBS_TAG:String = '//@libs';
	static inline var INCLUDE_TAG:String = '//@include';

	/** Packs turned on by `//@libs`. Applied in `preset()`, before the body runs. */
	public var libs:Array<String> = [];

	override public function new(?parent:Dynamic, ?file:String, ?varsToBring:Any = null, ?manualRun:Bool = false)
	{
		super(parent, file, varsToBring, manualRun, readSource(file));
	}

	/** Raw and processed sources, keyed by path and kept current through a content hash. */
	static var sourceCache:Map<String, {hash:Float, raw:String, code:String}> = new Map();

	/**
	 * Reads the file (or the inline code), pastes in the `//@include` files, and hands back the
	 * Python-flavoured version, keeping the raw text so the header pass does not have to read the
	 * file a second time.
	 */
	static function readSource(file:String):String
	{
		if(file == null || file.length < 1) return null;

		#if sys
		if(!file.contains('\n') && FileSystem.exists(file))
		{
			var raw:String = File.getContent(file);
			var hash:Float = PrismPreprocessor.hash(raw);

			var cached = sourceCache.get(file);
			if(cached != null && cached.hash == hash) return cached.code;

			var expanded:String = expandIncludes(raw, file, [file]);

			var problem:String = PrismPreprocessor.validate(expanded);
			if(problem.length > 0) trace('prism: $file: $problem');

			for (warning in PrismPreprocessor.warnings(expanded))
				trace('prism: $file: $warning');

			var processed:String = PrismPreprocessor.process(expanded);
			sourceCache.set(file, {hash: hash, raw: raw, code: processed});
			return processed;
		}
		#end

		if(!file.contains('\n')) return null;

		return PrismPreprocessor.process(expandIncludes(file, null, []));
	}

	/**
	 * Replaces each `//@include path` line with the file it names. Paths are relative to the
	 * script that asked for them, then to the working folder. Each path is pasted once per script
	 * and a loop prints a comment instead of recursing.
	 */
	static function expandIncludes(code:String, file:String, seen:Array<String>):String
	{
		#if sys
		if(code == null || !code.contains(INCLUDE_TAG)) return code;

		var out:Array<String> = [];

		for (line in code.split('\n'))
		{
			var trimmed:String = line.trim();
			if(!trimmed.startsWith(INCLUDE_TAG))
			{
				out.push(line);
				continue;
			}

			var target:String = trimmed.substr(INCLUDE_TAG.length).trim();
			if(target.endsWith(';')) target = target.substr(0, target.length - 1).trim();

			var path:String = resolveInclude(file, target);
			if(path == null)
			{
				trace('prism: include not found: $target');
				out.push('// prism: include not found: $target');
				continue;
			}

			if(seen.contains(path))
			{
				trace('prism: include loop: $target');
				out.push('// prism: include loop: $target');
				continue;
			}

			var contents:String = null;
			try contents = File.getContent(path)
			catch(e:Dynamic) trace('prism: include could not be read: $target');

			if(contents == null)
			{
				out.push('// prism: include could not be read: $target');
				continue;
			}

			var next:Array<String> = seen.copy();
			next.push(path);
			out.push(expandIncludes(contents, path, next));
		}
		return out.join('\n');
		#else
		return code;
		#end
	}

	static function resolveInclude(fromFile:String, target:String):String
	{
		#if sys
		if(target == null || target.length < 1) return null;

		var candidates:Array<String> = [];
		if(fromFile != null && fromFile.contains('/'))
			candidates.push(fromFile.substr(0, fromFile.lastIndexOf('/') + 1) + target);
		candidates.push(target);

		for (candidate in candidates)
			if(FileSystem.exists(candidate) && !FileSystem.isDirectory(candidate)) return candidate;
		#end
		return null;
	}

	/** A reload of a `.prism` file must go through the same preprocessing as its first load. */
	override function makeReplacement():HScript
		return new PrismScript(null, filePath, varsToBring);

	override function preset():Void
	{
		super.preset();
		PrismAPI.inject(this);

		// Header work that must happen before the script body runs.
		loadHeader();
		for (lib in libs)
			if(!useLib(lib)) trace('prism: $filePath: unknown lib "$lib"');
	}

	function loadHeader():Void
	{
		#if sys
		if(filePath == null || filePath.length < 1) return;

		var cached = sourceCache.get(filePath);
		var source:String = cached != null ? cached.raw : (FileSystem.exists(filePath) ? File.getContent(filePath) : null);
		if(source == null) return;

		for (line in source.split('\n'))
		{
			var trimmed:String = line.trim();
			if(trimmed.startsWith(PRIORITY_TAG))
				priority = Std.parseInt(trimmed.substr(PRIORITY_TAG.length).trim());
			else if(trimmed.startsWith(REQUIRES_TAG))
				for (required in trimmed.substr(REQUIRES_TAG.length).split(','))
				{
					var req:String = required.trim();
					if(req.length > 0) requires.push(req);
				}
			else if(trimmed.startsWith(LIBS_TAG))
				for (wanted in trimmed.substr(LIBS_TAG.length).split(','))
				{
					var lib:String = wanted.trim();
					if(lib.length > 0 && !libs.contains(lib)) libs.push(lib);
				}
		}
		#end
	}
}
#end
