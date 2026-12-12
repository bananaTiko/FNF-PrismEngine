package shaders;

// STOLEN FROM HAXEFLIXEL DEMO LOL
import flixel.system.FlxAssets.FlxShader;

// The enum lives in WiggleEffectRuntime.hx. A second copy here made two modules of this package
// declare the same type, which the compiler refuses as soon as both are reachable.
import shaders.WiggleEffectRuntime.WiggleEffectType;

class WiggleEffect
{
	public var shader(default, null):WiggleShader = new WiggleShader();
	public var effectType(default, set):WiggleEffectType = DREAMY;
	public var waveSpeed(default, set):Float = 0;
	public var waveFrequency(default, set):Float = 0;
	public var waveAmplitude(default, set):Float = 0;
	//Smooth sampling by default, matching how the shader behaved before it could snap to pixels.
	public var antialiasing(default, set):Bool = true;

	public function new():Void
	{
		shader.uTime.value = [0];
		shader.antialiasing.value = [antialiasing];
	}

	public function update(elapsed:Float):Void
	{
		shader.uTime.value[0] += elapsed;
	}

	public function setValue(value:Float):Void
	{
		shader.uTime.value[0] = value;
	}

	function set_effectType(v:WiggleEffectType):WiggleEffectType
	{
		effectType = v;
		shader.effectType.value = [WiggleEffectType.getConstructors().indexOf(Std.string(v))];
		return v;
	}

	function set_waveSpeed(v:Float):Float
	{
		waveSpeed = v;
		shader.uSpeed.value = [waveSpeed];
		return v;
	}

	function set_waveFrequency(v:Float):Float
	{
		waveFrequency = v;
		shader.uFrequency.value = [waveFrequency];
		return v;
	}

	function set_waveAmplitude(v:Float):Float
	{
		waveAmplitude = v;
		shader.uWaveAmplitude.value = [waveAmplitude];
		return v;
	}

	function set_antialiasing(v:Bool):Bool
	{
		antialiasing = v;
		shader.antialiasing.value = [v];
		return v;
	}
}

class WiggleShader extends FlxShader
{
	//Same rewrite as WiggleEffectRuntime: defines instead of const ints so the branch no
	//longer compares a uniform-held integer, pixel-centre snapping behind an antialiasing
	//toggle, and flixel_texture2D for the sample.
	@:glFragmentSource('
		#pragma header

		#define EFFECT_TYPE_DREAMY 0
		#define EFFECT_TYPE_WAVY 1
		#define EFFECT_TYPE_HEAT_WAVE_HORIZONTAL 2
		#define EFFECT_TYPE_HEAT_WAVE_VERTICAL 3
		#define EFFECT_TYPE_FLAG 4

		// The current time. Used to shift the effect over time.
		uniform float uTime;

		// Which out of several effects should be used.
		uniform int effectType;

		// How fast the waves move over time.
		uniform float uSpeed;

		// Number of waves over time.
		uniform float uFrequency;

		// How much the pixels are going to stretch over the waves.
		uniform float uWaveAmplitude;

		// Whether to snap the UV coordinate to the center of the pixel. Set this to false for pixel art stuff.
		uniform bool antialiasing;

		vec2 sineWave(vec2 pt){
			vec2 offset = vec2(0.0);
			vec2 pixelSize = vec2(1.0/openfl_TextureSize);

			// Snap input UV to the pixel center if antialiasing is disabled.
			if(!antialiasing){
				pt.x = floor(pt.x / pixelSize.x) * pixelSize.x + (pixelSize.x * 0.5);
				pt.y = floor(pt.y / pixelSize.y) * pixelSize.y + (pixelSize.y * 0.5);
			}

			if(effectType == EFFECT_TYPE_DREAMY){
				offset.y = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
				offset.x = sin((pt.y + offset.y) * (uFrequency / 2.0) + uTime * (uSpeed / 2.0)) * (uWaveAmplitude / 2.0);
			}
			else if(effectType == EFFECT_TYPE_WAVY){
				offset.y = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
			}
			else if(effectType == EFFECT_TYPE_HEAT_WAVE_HORIZONTAL){
				offset.x = sin(pt.x * uFrequency + uTime * uSpeed) * uWaveAmplitude;
			}
			else if(effectType == EFFECT_TYPE_HEAT_WAVE_VERTICAL){
				offset.y = sin(pt.y * uFrequency + uTime * uSpeed) * uWaveAmplitude;
			}
			else if(effectType == EFFECT_TYPE_FLAG){
				offset.y = sin(pt.y * uFrequency + 10.0 * pt.x + uTime * uSpeed) * uWaveAmplitude;
				offset.x = sin(pt.x * uFrequency + 5.0 * pt.y + uTime * uSpeed) * uWaveAmplitude;
			}

			return vec2(pt.x + offset.x, pt.y + offset.y);
		}

		void main(){
			vec2 uv = sineWave(openfl_TextureCoordv);
			gl_FragColor = flixel_texture2D(bitmap, uv);
		}')
	public function new()
	{
		super();
	}
}
