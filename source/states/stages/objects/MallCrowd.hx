package states.stages.objects;

class MallCrowd extends BGSprite
{
	public var heyTimer:Float = 0;
	public function new(x:Float = 0, y:Float = 0, sprite:String = 'christmas/bottomBop', idle:String = 'Bottom Level Boppers Idle', hey:String = 'Bottom Level Boppers HEY')
	{
		super(sprite, x, y, 0.9, 0.9, [idle]);
		//addByPrefix throws when the "Hey!" frames are missing, which used to crash the stage
		try { animation.addByPrefix('hey', hey, 24, false); }
		catch(e:Dynamic) FlxG.log.warn('MallCrowd: no "$hey" frames in $sprite');
		antialiasing = ClientPrefs.data.antialiasing;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if(heyTimer > 0) {
			heyTimer -= elapsed;
			if(heyTimer <= 0) {
				dance(true);
				heyTimer = 0;
			}
		}
	}

	override function dance(?forceplay:Bool = false)
	{
		if(heyTimer > 0) return;
		super.dance(forceplay);
	}
}