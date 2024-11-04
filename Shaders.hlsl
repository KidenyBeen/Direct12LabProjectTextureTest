struct MATERIAL
{
	float4					m_cAmbient;
	float4					m_cDiffuse;
	float4					m_cSpecular; //a = power
	float4					m_cEmissive;
};

cbuffer cbCameraInfo : register(b1)	//packoffset 개념 잘못 이해해서 넘겨지지 않았었음
{
	matrix		gmtxView : packoffset(c0);
	matrix		gmtxProjection : packoffset(c4);
    float2 gvMousePosition : packoffset(c8);
    float2 paddinng : packoffset(c8.z);
    float  offset : packoffset(c9);
	float3		gvCameraPosition : packoffset(c9.y);
    float gvfTime : packoffset(c10);
    float padding2 : packoffset(c10.y);
    float2 gvTerrainUVOffset : packoffset(c10.z);
};

cbuffer cbGameObjectInfo : register(b2)
{
	matrix		gmtxGameObject : packoffset(c0);
	MATERIAL	gMaterial : packoffset(c4);
	uint		gnTexturesMask : packoffset(c8);
};

cbuffer cbUIInfo : register(b3)
{
    float4 gvfIndexColor : packoffset(c0);
    uint gnUIIndex : packoffset(c1);
    float gfSelect : packoffset(c1.y);  //0 이면 false, 1이면 true
    float gfScroolV : packoffset(c1.z); // 0 ~ 0.5
};
#include "Light.hlsl"

////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//
//#define _WITH_VERTEX_LIGHTING

#define MATERIAL_ALBEDO_MAP			0x01
#define MATERIAL_SPECULAR_MAP		0x02
#define MATERIAL_NORMAL_MAP			0x04
#define MATERIAL_METALLIC_MAP		0x08
#define MATERIAL_EMISSION_MAP		0x10
#define MATERIAL_DETAIL_ALBEDO_MAP	0x20
#define MATERIAL_DETAIL_NORMAL_MAP	0x40

//#define _WITH_STANDARD_TEXTURE_MULTIPLE_PARAMETERS

#ifdef _WITH_STANDARD_TEXTURE_MULTIPLE_PARAMETERS
Texture2D gtxtAlbedoTexture : register(t6);
Texture2D gtxtSpecularTexture : register(t7);
Texture2D gtxtNormalTexture : register(t8);
Texture2D gtxtMetallicTexture : register(t9);
Texture2D gtxtEmissionTexture : register(t10);
Texture2D gtxtDetailAlbedoTexture : register(t11);
Texture2D gtxtDetailNormalTexture : register(t12);
#else
Texture2D gtxtStandardTextures[7] : register(t6);
#endif

SamplerState gssWrap : register(s0);

struct VS_STANDARD_INPUT
{
	float3 position : POSITION;
	float2 uv : TEXCOORD;
	float3 normal : NORMAL;
	float3 tangent : TANGENT;
	float3 bitangent : BITANGENT;
};

struct VS_STANDARD_OUTPUT
{
	float4 position : SV_POSITION;
	float3 positionW : POSITION;
	float3 normalW : NORMAL;
	float3 tangentW : TANGENT;
	float3 bitangentW : BITANGENT;
	float2 uv : TEXCOORD;
};

VS_STANDARD_OUTPUT VSStandard(VS_STANDARD_INPUT input)
{
	VS_STANDARD_OUTPUT output;

	output.positionW = (float3)mul(float4(input.position, 1.0f), gmtxGameObject);
	output.normalW = mul(input.normal, (float3x3)gmtxGameObject);
	output.tangentW = (float3)mul(float4(input.tangent, 1.0f), gmtxGameObject);
	output.bitangentW = (float3)mul(float4(input.bitangent, 1.0f), gmtxGameObject);
	output.position = mul(mul(float4(output.positionW, 1.0f), gmtxView), gmtxProjection);
	output.uv = input.uv;

	return(output);
}

float4 PSStandard(VS_STANDARD_OUTPUT input) : SV_TARGET
{
	float4 cAlbedoColor = float4(0.0f, 0.0f, 0.0f, 1.0f);
	float4 cSpecularColor = float4(0.0f, 0.0f, 0.0f, 1.0f);
	float4 cNormalColor = float4(0.0f, 0.0f, 0.0f, 1.0f);
	float4 cMetallicColor = float4(0.0f, 0.0f, 0.0f, 1.0f);
	float4 cEmissionColor = float4(0.0f, 0.0f, 0.0f, 1.0f);

#ifdef _WITH_STANDARD_TEXTURE_MULTIPLE_PARAMETERS
	if (gnTexturesMask & MATERIAL_ALBEDO_MAP) cAlbedoColor = gtxtAlbedoTexture.Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_SPECULAR_MAP) cSpecularColor = gtxtSpecularTexture.Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_NORMAL_MAP) cNormalColor = gtxtNormalTexture.Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_METALLIC_MAP) cMetallicColor = gtxtMetallicTexture.Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_EMISSION_MAP) cEmissionColor = gtxtEmissionTexture.Sample(gssWrap, input.uv);
#else
	if (gnTexturesMask & MATERIAL_ALBEDO_MAP) cAlbedoColor = gtxtStandardTextures[0].Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_SPECULAR_MAP) cSpecularColor = gtxtStandardTextures[1].Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_NORMAL_MAP) cNormalColor = gtxtStandardTextures[2].Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_METALLIC_MAP) cMetallicColor = gtxtStandardTextures[3].Sample(gssWrap, input.uv);
	if (gnTexturesMask & MATERIAL_EMISSION_MAP) cEmissionColor = gtxtStandardTextures[4].Sample(gssWrap, input.uv);
#endif

	float4 cIllumination = float4(1.0f, 1.0f, 1.0f, 1.0f);
	float4 cColor = cAlbedoColor + cSpecularColor + cEmissionColor;
	if (gnTexturesMask & MATERIAL_NORMAL_MAP)
	{
		float3 normalW = input.normalW;
		float3x3 TBN = float3x3(normalize(input.tangentW), normalize(input.bitangentW), normalize(input.normalW));
		float3 vNormal = normalize(cNormalColor.rgb * 2.0f - 1.0f); //[0, 1] → [-1, 1]
		normalW = normalize(mul(vNormal, TBN));
		cIllumination = Lighting(input.positionW, normalW);
		cColor = lerp(cColor, cIllumination, 0.5f);
	}
    //cColor = gtxtUITexture.Sample(gssWrap, input.uv);
	return(cColor);
}

////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//
struct VS_SKYBOX_CUBEMAP_INPUT
{
	float3 position : POSITION;
};

struct VS_SKYBOX_CUBEMAP_OUTPUT
{
	float3	positionL : POSITION;
	float4	position : SV_POSITION;
};

VS_SKYBOX_CUBEMAP_OUTPUT VSSkyBox(VS_SKYBOX_CUBEMAP_INPUT input)
{
	VS_SKYBOX_CUBEMAP_OUTPUT output;
	//따로 업데이트 해주는거 할 필요없이 여기서 SkyBox 움직임을 제어할 수 있다.
	//output.position = mul(mul(mul(float4(input.position, 1.0f), gmtxGameObject), gmtxView), gmtxProjection);
    output.position = mul(float4(input.position, 0.0f), gmtxView);
    output.position = mul(float4(output.position.xyz, 1.0f), gmtxProjection);
	output.positionL = input.position;

	return(output);
}

TextureCube gtxtSkyCubeTexture : register(t13);
SamplerState gssClamp : register(s1);

float4 PSSkyBox(VS_SKYBOX_CUBEMAP_OUTPUT input) : SV_TARGET
{
	float4 cColor = gtxtSkyCubeTexture.Sample(gssClamp, input.positionL);

	return(cColor);
}

////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//
struct VS_SPRITE_TEXTURED_INPUT
{
	float3 position : POSITION;
	float2 uv : TEXCOORD;
};

struct VS_SPRITE_TEXTURED_OUTPUT
{
	float4 position : SV_POSITION;
	float2 uv : TEXCOORD;
};

VS_SPRITE_TEXTURED_OUTPUT VSTextured(VS_SPRITE_TEXTURED_INPUT input)
{
	VS_SPRITE_TEXTURED_OUTPUT output;

	output.position = mul(mul(mul(float4(input.position, 1.0f), gmtxGameObject), gmtxView), gmtxProjection);
	output.uv = input.uv;

	return(output);
}

/*
float4 PSTextured(VS_SPRITE_TEXTURED_OUTPUT input, uint nPrimitiveID : SV_PrimitiveID) : SV_TARGET
{
	float4 cColor;
	if (nPrimitiveID < 2)
		cColor = gtxtTextures[0].Sample(gWrapSamplerState, input.uv);
	else if (nPrimitiveID < 4)
		cColor = gtxtTextures[1].Sample(gWrapSamplerState, input.uv);
	else if (nPrimitiveID < 6)
		cColor = gtxtTextures[2].Sample(gWrapSamplerState, input.uv);
	else if (nPrimitiveID < 8)
		cColor = gtxtTextures[3].Sample(gWrapSamplerState, input.uv);
	else if (nPrimitiveID < 10)
		cColor = gtxtTextures[4].Sample(gWrapSamplerState, input.uv);
	else
		cColor = gtxtTextures[5].Sample(gWrapSamplerState, input.uv);
	float4 cColor = gtxtTextures[NonUniformResourceIndex(nPrimitiveID/2)].Sample(gWrapSamplerState, input.uv);

	return(cColor);
}
*/
//////////////////////////////////////////////////////////////////////////////// UI 전용 쉐이더

//Texture2D gtxtUITexture : register(t20); // UI 관련 텍스쳐는 전부 여기다가 t15 ~ 

/*cbuffer cbUIInfo : register(b3)
{
	float3x3 gmtxScreenWorld : packoffset(c0);
	
}*/

Texture2D gtxtUITexture : register(t20); // UI 관련 텍스쳐는 전부 여기다가 t20 ~ 

    struct VS_UI_TEXTURE_INPUT
{
    float3 position : POSITION;
    float2 uv : TEXCOORD;
};

struct PS_UI_TEXTURE_INPUT
{
    float4 position : SV_POSITION;
    float2 uv : TEXCOORD;
};

PS_UI_TEXTURE_INPUT VSUIMain(VS_UI_TEXTURE_INPUT input)
{
    PS_UI_TEXTURE_INPUT output;

    //output.position = mul(mul(mul(float4(input.position, 1.0f), gmtxGameObject), gmtxView), gmtxProjection);
    //output.position = mul(float4(input.position, 1.0), gmtxProjection);
    output.position = float4(input.position.xy, 0.0, 1.0);
	output.uv = input.uv;

    return (output);
}

struct PS_UI_RENDERTARGETES_OUTPUT
{
    float4 pixelColor : SV_Target0;
    float4 indexColor : SV_Target1;
};

PS_UI_RENDERTARGETES_OUTPUT PSUIMain(PS_UI_TEXTURE_INPUT input) 
    {
    PS_UI_RENDERTARGETES_OUTPUT output;
    float4 color = float4(0, 0, 0, 1);
    float radius = 10;
    
    /*float sdf = length(gvMousePosition - input.position.xy) - pow(radius, 2);
    if (sdf <= 0.0f)
        color = gtxtUITexture.Sample(gssWrap, input.uv + float2(offset, 0.0));
	else
        color = float4(0, 0, 0, 1);*/
    if (gnUIIndex == 0)
        color = gtxtUITexture.Sample(gssWrap, input.uv + float2(offset, 0.0));
    else if (gnUIIndex == 3)
    {
        color = gtxtUITexture.Sample(gssWrap, input.uv + float2(0.0,gfScroolV));
    }
    else
        color = gtxtUITexture.Sample(gssWrap, input.uv);
//    if (gvMousePosition.x < input.position.x)
  //      color = gtxtUITexture.Sample(gssWrap, input.uv + float2(offset,0.0));

    //float4 color = float4(1, 1, 1, 1);
    
    if (gfSelect == 1)
        color = color * 0.2;
    
    output.pixelColor = color;
    output.indexColor = gvfIndexColor;
    return output;
}
//////////////////////////////////////////////////////////////////////////////////////////////////////////////
///Terrain t25 ~ 

Texture2D<float> gtxtTerrainTextures : register(t25); // t25 ~ 29
Texture2D<float4> gtxtBaseTextures : register(t26); // t25 ~ 29
Texture2D<float4> gtxtDetailTextures[2]: register(t27); // t25 ~ 29
Texture2D<float4> gtxtAlphaTextures : register(t29); // t25 ~ 29
SamplerState gsvsWrap : register(s2);	//VS를 위한 샘플러

//Texture2D gtxtTerrainTextures[5] : register(t25); // t25 ~ 29
//Texture2D gtxtTerrainTextures[4] : register(t25); // t25 ~ 29
//t25 = HeightMap
//t26 = BaseMap
//t27,28 DetailMap
//t29 = AlphaMap

struct VS_HEIGHTMAP_INPUT
{
    float3 position : POSITION;
    float2 uv : TEXCOORD0;
    float2 uv1 : TEXCOORD1;
    float3 normal : NORMAL;
};

struct PS_TERRAIN_INPUT
{
    float4 position : SV_POSITION;
    float2 uv : TEXCOORD0;
    float2 uv1 : TEXCOORD1;
    float3 normal : NORMAL;
};

float3 ComputNormalToHeightMap(float heightLeft, float heightRight, float heightDown, float heightUp)
{
    float3 dirx = float3(1.0, heightRight - heightLeft, 0.0);
	
    float3 dirz = float3(0.0, heightUp - heightDown, 1.0);
	
    float3 normal = cross(dirz, dirx);
	
    return normalize(normal);

}

PS_TERRAIN_INPUT VSTerrainMain(VS_HEIGHTMAP_INPUT input)
{
    PS_TERRAIN_INPUT output;
	
    uint width;
    uint height;
    gtxtTerrainTextures.GetDimensions(width, height);
    float dx = 1 / width;	//노멀을 구하기 위해서
    float dy = 1 / height;
    float offset[4] = { input.uv.x - dx, input.uv.x + dx, input.uv.y + dy, input.uv.y - dy };	//오프셋 미리 지정
	
	//VS설정이 잘못되어있네 ?? 뭐지??? 샘플러를 잘 못 했었다.
    float4 a = gtxtBaseTextures.SampleLevel(gsvsWrap, input.uv + gvTerrainUVOffset, 0) * 2.0 - 1.0;
    float4 positionADDHeight = float4(input.position.x, a.x*100 , input.position.z, 1.0);
	
    //float4 positionADDHeight = float4(input.position, 1.0);	//테스트용
  
    float yoffsetWorld = -gvCameraPosition.y;
    positionADDHeight.xyz += float4(0, yoffsetWorld, 0, 0);
    output.position = mul(float4(positionADDHeight.xyz, 0.0f), gmtxView);
    output.position = mul(float4(output.position.xyz, 1.0f), gmtxProjection);
	
    //output.position = mul(mul(positionADDHeight, gmtxView), gmtxProjection);
    output.uv = input.uv + gvTerrainUVOffset;
    output.uv1 = input.uv1 + gvTerrainUVOffset;
    //output.normal = ComputNormalToHeightMap(gtxtTerrainTextures.Sample(gsvsWrap, offset[0]).x * 5,
	//gtxtTerrainTextures.Sample(gsvsWrap, offset[1]).x * 5, gtxtTerrainTextures.Sample(gsvsWrap, offset[2]).x * 5,
	//gtxtTerrainTextures.Sample(gsvsWrap, offset[3]).x * 5);
    output.normal = input.normal;
    return (output);
}


float4 PSTerrainMain(PS_TERRAIN_INPUT input) : SV_TARGET
{
	//여기선 문제가 없네 => 여기서 반환된 값이 이상하다는걸 생각했어야 했다. 샘플러가 텍스쳐 실제값을
	//변환시켜서 반환시켜주는건데...
	//float4 a = gtxtTerrainTextures.SampleLevel(gssWrap, input.uv,1) ;
    //float4 positionADDHeight = float4(input.position.x, a.r, input.position.z, 1.0); 
	
    float4 cBaseTexColor = gtxtBaseTextures.Sample(gssWrap, input.uv );
//	float fAlpha = gtxtTerrainAlphaTexture.Sample(gSamplerState, input.uv0);

    float4 cDetailTexColors[2];
    cDetailTexColors[0] = gtxtDetailTextures[0].Sample(gssWrap, input.uv1 * 1.0 );
    cDetailTexColors[1] = gtxtDetailTextures[1].Sample(gssWrap, input.uv1 );

    float4 cColor = cBaseTexColor * cDetailTexColors[0];
    //float4 cColor = cBaseTexColor ;
    float fAlpha = gtxtAlphaTextures.Sample(gssWrap, input.uv ).w;
    cColor += lerp(float4(0.0,0.0,0.0,0.0), cDetailTexColors[1], 1.0 - fAlpha);
/* 
	cColor = lerp(cDetailTexColors[0], cDetailTexColors[2], 1.0f - fAlpha) ;
	cColor = lerp(cBaseTexColor, cColor, 0.3f) + cDetailTexColors[1] * (1.0f - fAlpha);
*/
/*
	if (fAlpha < 0.35f) cColor = cDetailTexColors[2];
	else if (fAlpha > 0.8975f) cColor = cDetailTexColors[0];
	else cColor = cDetailTexColors[1];
*/

//    if (gvMousePosition.x < input.position.x)
  //      color = gtxtUITexture.Sample(gssWrap, input.uv + float2(offset,0.0));

    //float4 color = float4(1, 1, 1, 1);

    return cColor;
}
//////////////////////////////////////////////////////////////////////////////////////////////////////////////
///
Texture2D gtxtBillBoardTexture : register(t30);
float3 fire_color(float x)
{
    return
        // red
        float3(1., 0., 0.) * x
        // yellow
        + float3(1., 1., 0.) * clamp(x - .5, 0., 1.)
        // white
        + float3(1., 1., 1.) * clamp(x - .7, 0., 1.);
}

Matrix rotate(float a, float3 v)
{
    float c = cos(a);
    float3 ci = (1. - c) * v;
    float3 s = sin(a) * v;

    return transpose(Matrix(
        ci.x * v.x + c, ci.x * v.y + s.z, ci.x * v.z - s.y, 0,
        ci.y * v.x - s.z, ci.y * v.y + c, ci.y * v.z + s.x, 0,
        ci.z * v.x + s.y, ci.z * v.y - s.x, ci.z * v.z + c, 0,
        0, 0, 0, 1
	));
}

// intersect ray with sphere to find
//  - the distance to the sphere
//  - and the point of intersection on the sphere
// http://viclw17.github.io/2018/07/16/raytracing-ray-sphere-intersection/
float intersect_ray_sphere(float3 origin, float3 direction, float3 center, float radius)    //빌 보드로 연산량이 적으니 레이트레이싱 기법을 적용하여 사용하는 방식.
{
    float3 oc = origin - center;
    float a = dot(direction, direction);
    float b = 2. * dot(oc, direction);
    float c = dot(oc, oc) - radius * radius;
    float disc = b * b - 4. * a * c;
    if (disc < 0.)
    {
        // no intersection?
        return -1.;
    }
    else
    {
        return (-b - sqrt(disc)) / (2. * a);
    }
}

struct VS_BILLBOARD_INPUT
{
    float3 position : POSITION;
    float2 uv : TEXCOORD;
};

struct PS_BILLBOARD_INPUT
{
    float4 position : SV_POSITION;
    float4 positionWorld : POSITION0;
    float4 center : POSITION1;
    float2 uv : TEXCOORD;
};

PS_BILLBOARD_INPUT VSBillBoardMain(VS_BILLBOARD_INPUT input)
{
    PS_BILLBOARD_INPUT output;
    output.positionWorld = mul(float4(input.position, 1.0), gmtxGameObject);
    output.center = float4(gmtxGameObject._41, gmtxGameObject._42, gmtxGameObject._43, 1.0);
    output.position = mul(mul(mul(float4(input.position, 1.0f), gmtxGameObject), gmtxView), gmtxProjection);
    output.uv = input.uv;
    return output;
}
float4 PSBillBoardMain(PS_BILLBOARD_INPUT input) : SV_TARGET
{
	
    float3 eye = gvCameraPosition;
    //float3 dir = normalize(float3(input.texCoord.x, input.texCoord.y, 0.0) - eye);
    float3 dir = normalize(input.positionWorld.xyz - eye);
    //float3 sphere_pos = float3(0.0, 0.0, 20.0);
    float3 sphere_pos = input.center.xyz;
    float radiusScale = 7.0;
    //float currentTime = 1.0;
    float currentTime = gvfTime;
        
    float intensity = 0.;
    
    Matrix tex_mat = Matrix(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1);
    Matrix wind_mat = Matrix(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1);
    
    for (int i = 1; i < 10; ++i) // 나누기 때문에 i = 0 제외 
    {
        float dist = intersect_ray_sphere(eye, dir, sphere_pos, (0.4 - float(i) / 200.0) * radiusScale);

        if (dist > 0.0)
        {
            tex_mat = mul(tex_mat, rotate(radians(11.) * currentTime, normalize(float3(0.3, -0.7, 0.1))));
            wind_mat = mul(wind_mat, rotate(radians(25.) * currentTime, normalize(float3(1.0, 0.0, 0.0))));
            
            float3 hit_pos = eye + dir * dist;
            float3 normal = normalize(hit_pos - sphere_pos);
            normal = mul(float4(normal, 1.), mul(wind_mat, tex_mat)).xyz;
            
            float2 uv = float2(1.0 / float(i) * float2(atan2(normal.x, normal.z) / radians(90.0), normal.y));
            float alpha = gtxtBillBoardTexture.Sample(gssClamp, uv).r;
            intensity += step(1.0 - float(i) / 6.0, alpha) * 0.6 * alpha * max(0., dot(float3(0, 0, 1.), normal) + 1.0);
        }
    }
    
    float3 glow = fire_color(2.) * max(0., 1.3 - 1.8 * length(input.uv * 2.0 - 1.0));
    float3 color = fire_color(intensity);
    

    float4 Color = float4(.09 * glow + 0.8 * color, 1.0);
    
    

    clip(Color.a - 0.9f);
    
    // 픽셀의 값이 흰색에 가까운 배경 색이면 clip
    // 조건 연산자 사용
    clip((Color.r + Color.g + Color.b) < 0.1 * 3.0 ? -1 : 1);

    return Color;
    //float4 color;
    //return color;
}