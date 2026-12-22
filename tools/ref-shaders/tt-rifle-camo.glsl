// uniforms {"tMastCookie":{"tex":"tex2"},"uMastTan":2.427266361400223,"tHM":{"tex":"tex5"},"tCeil0":{"tex":"tex6"},"tCeil1":{"tex":"tex7"},"tCeil2":{"tex":"tex8"},"tFvAir":{"tex":"tex1"},"uFvLite":0,"uCamoK":0,"uCamoA":[1,1,1],"uCamoB":[1,1,1],"uCamoC":[1,1,1],"uCamoMetal":0}
// defines {}
// VS
#include <common>
varying vec3 vCamoP;
varying vec4 vFvClip;
//----
#include <begin_vertex>
vCamoP = position;
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
//----
#include <project_vertex>
vFvClip = gl_Position;
//----
#include <shadowmap_vertex>
//----
#include <fog_vertex>
//----
#include <color_fragment>
//----
#include <map_fragment>
//----
#include <roughnessmap_fragment>
//----
#include <metalnessmap_fragment>
//----
#include <normal_fragment_begin>
//----
#include <normal_fragment_maps>
//----
#include <emissivemap_fragment>
//----
#include <aomap_fragment>
//----
#include <lights_fragment_begin>
//----
#include <lights_fragment_maps>
//----
#include <lights_fragment_end>
//----
#include <opaque_fragment>
//----
#include <tonemapping_fragment>
//----
#include <fog_fragment>
//----
#include <dithering_fragment>
// FS
#include <common>
varying vec3 vCamoP;
uniform float uCamoK; uniform vec3 uCamoA; uniform vec3 uCamoB; uniform vec3 uCamoC; uniform float uCamoMetal;
float tt_ch(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float tt_cn(vec3 p) {
  vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(tt_ch(i), tt_ch(i + vec3(1,0,0)), f.x), mix(tt_ch(i + vec3(0,1,0)), tt_ch(i + vec3(1,1,0)), f.x), f.y),
             mix(mix(tt_ch(i + vec3(0,0,1)), tt_ch(i + vec3(1,0,1)), f.x), mix(tt_ch(i + vec3(0,1,1)), tt_ch(i + vec3(1,1,1)), f.x), f.y), f.z);
}

#ifdef TONE_MAPPING
uniform sampler2D tFvAir;
uniform float uFvLite;
varying vec4 vFvClip;
// rgb: the light the air between the eye and this point sends to the eye;
// a: how much of what lies behind that air shows through it
vec4 fv_air() { return texture2D(tFvAir, vFvClip.xy / vFvClip.w * 0.5 + 0.5); }
#endif

//----
#include <begin_vertex>
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
//----
#include <project_vertex>
//----
#include <shadowmap_vertex>
//----
#include <fog_vertex>
//----
#include <color_fragment>
if (uCamoK > 0.5) {
  vec3 q = vCamoP * 17.0;
  float a = tt_cn(q) * 0.65 + tt_cn(q * 2.3 + 7.0) * 0.35;
  float b = tt_cn(q * 1.7 + 19.0);
  vec3 camo = a < 0.4 ? uCamoA : (b < 0.5 ? uCamoB : uCamoC);
  // the paint over the metal: its shading and wear kept (darker parts stay dark)
  float lum = dot(diffuseColor.rgb, vec3(0.3, 0.59, 0.11));
  diffuseColor.rgb = camo * min(1.3, 0.85 + 1.4 * lum);
}
//----
#include <map_fragment>
//----
#include <roughnessmap_fragment>
//----
#include <metalnessmap_fragment>
if (uCamoK > 0.5) metalnessFactor = mix(metalnessFactor * 0.4, 1.0, uCamoMetal);
//----
#include <normal_fragment_begin>
//----
#include <normal_fragment_maps>
//----
#include <emissivemap_fragment>
//----
#include <aomap_fragment>
//----

vec3 geometryPosition = - vViewPosition;
vec3 geometryNormal = normal;
vec3 geometryViewDir = ( isOrthographic ) ? vec3( 0, 0, 1 ) : normalize( vViewPosition );
vec3 geometryClearcoatNormal = vec3( 0.0 );
#ifdef USE_CLEARCOAT
	geometryClearcoatNormal = clearcoatNormal;
#endif
#ifdef USE_IRIDESCENCE
	float dotNVi = saturate( dot( normal, geometryViewDir ) );
	if ( material.iridescenceThickness == 0.0 ) {
		material.iridescence = 0.0;
	} else {
		material.iridescence = saturate( material.iridescence );
	}
	if ( material.iridescence > 0.0 ) {
		vec3 iridescenceFresnelDielectric = evalIridescence( 1.0, material.iridescenceIOR, dotNVi, material.iridescenceThickness, material.specularColor );
		vec3 iridescenceFresnelMetallic = evalIridescence( 1.0, material.iridescenceIOR, dotNVi, material.iridescenceThickness, material.diffuseColor );
		material.iridescenceFresnel = mix( iridescenceFresnelDielectric, iridescenceFresnelMetallic, material.metalness );
		material.iridescenceF0Dielectric = Schlick_to_F0( iridescenceFresnelDielectric, 1.0, dotNVi );
		material.iridescenceF0Metallic = Schlick_to_F0( iridescenceFresnelMetallic, 1.0, dotNVi );
	}
#endif
#ifdef STANDARD
	float dotNVms = saturate( dot( geometryNormal, geometryViewDir ) );
	material.dfg = texture2D( dfgLUT, vec2( material.roughness, dotNVms ) ).rg;
	#if ( NUM_SUN_LIGHTS > 0 || NUM_DIR_LIGHTS > 0 || NUM_POINT_LIGHTS > 0 || NUM_SPOT_LIGHTS > 0 )
		float EssMs = material.dfg.x + material.dfg.y;
		material.multiScatteringCompensation = 1.0 + material.specularColorBlended * ( 1.0 / EssMs - 1.0 );
	#endif
#endif
IncidentLight directLight;
vec3 ttWp = ((vec4(geometryPosition, 1.0) - viewMatrix[3]) * viewMatrix).xyz;
vec3 ttWn = normalize((vec4(geometryNormal, 0.0) * viewMatrix).xyz);
vec3 ttWp0 = ttWp + ttWn * 0.45;
vec4 ttA, ttB, ttC;
tt_ceilings(ttWp0.xz, ttA, ttB, ttC);
float ttSky = tt_hmSky(ttWp + ttWn * 0.3, ttWn);
#if ( NUM_POINT_LIGHTS > 0 ) && defined( RE_Direct )
	PointLight pointLight;
	#if defined( USE_SHADOWMAP ) && NUM_POINT_LIGHT_SHADOWS > 0
	PointLightShadow pointLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_POINT_LIGHTS; i ++ ) {
		pointLight = pointLights[ i ];
		getPointLightInfo( pointLight, geometryPosition, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_POINT_LIGHT_SHADOWS ) && ( defined( SHADOWMAP_TYPE_PCF ) || defined( SHADOWMAP_TYPE_BASIC ) )
		pointLightShadow = pointLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getPointShadow( pointShadowMap[ i ], pointLightShadow.shadowMapSize, pointLightShadow.shadowIntensity, pointLightShadow.shadowBias, pointLightShadow.shadowRadius, vPointShadowCoord[ i ], pointLightShadow.shadowCameraNear, pointLightShadow.shadowCameraFar ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_SPOT_LIGHTS > 0 ) && defined( RE_Direct )
	SpotLight spotLight;
	vec4 spotColor;
	vec3 spotLightCoord;
	bool inSpotLightMap;
	#if defined( USE_SHADOWMAP ) && NUM_SPOT_LIGHT_SHADOWS > 0
	SpotLightShadow spotLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_SPOT_LIGHTS; i ++ ) {
		spotLight = spotLights[ i ];
		getSpotLightInfo( spotLight, geometryPosition, directLight );
if (directLight.visible && dot(geometryNormal, directLight.direction) > 0.0) {
  vec3 ttL = ((vec4(spotLight.position, 1.0) - viewMatrix[3]) * viewMatrix).xyz;
  int ttCh = uTtChan[ i ];
  directLight.color *= tt_cookie(ttWp - ttL, spotLight.coneCos, -(vec4(spotLight.direction, 0.0) * viewMatrix).xyz)
    * tt_lit(ttCh, ttA, ttB, ttC, ttWp0.y, 0.25);
}
		#if ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS_WITH_MAPS )
		#define SPOT_LIGHT_MAP_INDEX UNROLLED_LOOP_INDEX
		#elif ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS )
		#define SPOT_LIGHT_MAP_INDEX NUM_SPOT_LIGHT_MAPS
		#else
		#define SPOT_LIGHT_MAP_INDEX ( UNROLLED_LOOP_INDEX - NUM_SPOT_LIGHT_SHADOWS + NUM_SPOT_LIGHT_SHADOWS_WITH_MAPS )
		#endif
		#if ( SPOT_LIGHT_MAP_INDEX < NUM_SPOT_LIGHT_MAPS )
			spotLightCoord = vSpotLightCoord[ i ].xyz / vSpotLightCoord[ i ].w;
			inSpotLightMap = all( lessThan( abs( spotLightCoord * 2. - 1. ), vec3( 1.0 ) ) );
			spotColor = texture2D( spotLightMap[ SPOT_LIGHT_MAP_INDEX ], spotLightCoord.xy );
			directLight.color = inSpotLightMap ? directLight.color * spotColor.rgb : directLight.color;
		#endif
		#undef SPOT_LIGHT_MAP_INDEX
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS )
		spotLightShadow = spotLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getShadow( spotShadowMap[ i ], spotLightShadow.shadowMapSize, spotLightShadow.shadowIntensity, spotLightShadow.shadowBias, spotLightShadow.shadowRadius, vSpotLightCoord[ i ] ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_SUN_LIGHTS > 0 ) && defined( RE_Direct )
	SunLight sunLight;
	#if defined( USE_SHADOWMAP ) && NUM_SUN_LIGHT_SHADOWS > 0
	SunLightShadow sunLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_SUN_LIGHTS; i ++ ) {
		sunLight = sunLights[ i ];
		getSunLightInfo( sunLight, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_SUN_LIGHT_SHADOWS )
		sunLightShadow = sunLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getSunShadow( sunShadowMap[ i ], sunLightShadow, UNROLLED_LOOP_INDEX ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_DIR_LIGHTS > 0 ) && defined( RE_Direct )
	DirectionalLight directionalLight;
	#if defined( USE_SHADOWMAP ) && NUM_DIR_LIGHT_SHADOWS > 0
	DirectionalLightShadow directionalLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_DIR_LIGHTS; i ++ ) {
		directionalLight = directionalLights[ i ];
		getDirectionalLightInfo( directionalLight, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_DIR_LIGHT_SHADOWS )
		directionalLightShadow = directionalLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getShadow( directionalShadowMap[ i ], directionalLightShadow.shadowMapSize, directionalLightShadow.shadowIntensity, directionalLightShadow.shadowBias, directionalLightShadow.shadowRadius, vDirectionalShadowCoord[ i ] ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_RECT_AREA_LIGHTS > 0 ) && defined( RE_Direct_RectArea )
	RectAreaLight rectAreaLight;
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_RECT_AREA_LIGHTS; i ++ ) {
		rectAreaLight = rectAreaLights[ i ];
		RE_Direct_RectArea( rectAreaLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if defined( RE_IndirectDiffuse )
	vec3 iblIrradiance = vec3( 0.0 );
	vec3 irradiance = getAmbientLightIrradiance( ambientLightColor );
	#if defined( USE_LIGHT_PROBES )
		irradiance += getLightProbeIrradiance( lightProbe, geometryNormal );
	#endif
	#if ( NUM_HEMI_LIGHTS > 0 )
		#pragma unroll_loop_start
		for ( int i = 0; i < NUM_HEMI_LIGHTS; i ++ ) {
			irradiance += getHemisphereLightIrradiance( hemisphereLights[ i ], geometryNormal );
		}
		#pragma unroll_loop_end
	#endif
	#ifdef USE_LIGHT_PROBES_GRID
		vec3 probeWorldPos = ( ( vec4( geometryPosition, 1.0 ) - viewMatrix[ 3 ] ) * viewMatrix ).xyz;
		vec3 probeWorldNormal = transformNormalByInverseViewMatrix( geometryNormal, viewMatrix );
		irradiance += getLightProbeGridIrradiance( probeWorldPos, probeWorldNormal );
	#endif
#endif
#if defined( RE_IndirectSpecular )
	vec3 radiance = vec3( 0.0 );
	vec3 clearcoatRadiance = vec3( 0.0 );
#endif
#if defined( RE_IndirectDiffuse )
  irradiance *= ttSky * ttSky * ttSky;
#endif
//----
#include <lights_fragment_maps>
#if defined( RE_IndirectSpecular )
  radiance *= mix(0.15, 1.0, ttSky);
#endif
#if defined( RE_IndirectDiffuse )
  iblIrradiance *= ttSky * ttSky * 0.22;
#endif
//----
#include <lights_fragment_end>
//----
#include <opaque_fragment>
//----

#ifdef TONE_MAPPING
  { vec4 fvA = fv_air(); gl_FragColor.rgb = gl_FragColor.rgb * fvA.a + fvA.rgb; }
#endif

#include <tonemapping_fragment>
//----
#include <fog_fragment>
//----
#include <dithering_fragment>