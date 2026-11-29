package shaders;

import flixel.addons.display.FlxRuntimeShader;

enum WiggleEffectType
{
  DREAMY; // 0
  WAVY; // 1
  HEAT_WAVE_HORIZONTAL; // 2
  HEAT_WAVE_VERTICAL; // 3
  FLAG; // 4
}

/**
 * To use:
 * 1. Create an instance of the class, specifying speed, frequency, and amplitude.
 * 2. Call `sprite.shader = wiggleEffect` on the target sprite.
 * 3. Call the update() method on the instance every frame.
 */
class WiggleEffectRuntime extends FlxRuntimeShader
{
  //Rewrite of V-Slice's wiggle.frag (funkin.assets#468). Const ints became defines so
  //the effect branches no longer compare an integer held in a uniform, which some GPUs
  //misread at low precision, and the texture is sampled through flixel_texture2D.
  static final FRAGMENT_SOURCE:String = '#pragma header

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

	// Snap input UV to the pixel\'s center if antialiasing is disabled.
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
}';

  public static function getEffectTypeId(v:WiggleEffectType):Int
  {
    return WiggleEffectType.getConstructors().indexOf(Std.string(v));
  }

  public var effectType(default, set):WiggleEffectType = DREAMY;

  function set_effectType(v:WiggleEffectType):WiggleEffectType
  {
    this.setInt('effectType', getEffectTypeId(v));
    return effectType = v;
  }

  public var waveSpeed(default, set):Float = 0;

  function set_waveSpeed(v:Float):Float
  {
    this.setFloat('uSpeed', v);
    return waveSpeed = v;
  }

  public var waveFrequency(default, set):Float = 0;

  function set_waveFrequency(v:Float):Float
  {
    this.setFloat('uFrequency', v);
    return waveFrequency = v;
  }

  public var waveAmplitude(default, set):Float = 0;

  function set_waveAmplitude(v:Float):Float
  {
    this.setFloat('uWaveAmplitude', v);
    return waveAmplitude = v;
  }

  //Smooth sampling by default, matching how the shader behaved before it could snap to pixels.
  public var antialiasing(default, set):Bool = true;

  function set_antialiasing(v:Bool):Bool
  {
    this.setBool('antialiasing', v);
    return antialiasing = v;
  }

  var time(default, set):Float = 0;

  function set_time(v:Float):Float
  {
    this.setFloat('uTime', v);
    return time = v;
  }

  public function new(speed:Float, freq:Float, amplitude:Float, ?effect:WiggleEffectType = DREAMY):Void
  {
    super(FRAGMENT_SOURCE);

    // These values may not propagate to the shader until later.
    this.waveSpeed = speed;
    this.waveFrequency = freq;
    this.waveAmplitude = amplitude;
    this.effectType = effect;
    this.antialiasing = true;
  }

  public function update(elapsed:Float)
  {
    // The setter tied to this value automatically propagates the value to the shader.
    this.time += elapsed;
  }
}
