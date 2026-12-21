#include <metal_stdlib>
using namespace metal;

// The last pose, vertical FOV and sun direction match the last valley frame.
// Distances are in the coordinates of the offline Cirrus render.
struct Camera {
    float3 eye;
    float3 right;
    float3 down;
    float3 forward;
    float2 aspect;
    float time;
    float launch;
    float clearing;
};

struct Vertex {
    float4 position [[position]];
    float2 uv;
    float3 ray;
};

vertex Vertex skyVertex(uint index [[vertex_id]], constant Camera &camera [[buffer(0)]]) {
    float2 corner = float2((index << 1) & 2, index & 2);
    float2 uv = (corner - 0.5) * camera.aspect;
    return { float4(corner.x * 2 - 1, 1 - corner.y * 2, 0, 1), uv + 0.5,
             camera.forward + uv.x * camera.right + uv.y * camera.down };
}

constexpr sampler clampEdge(coord::normalized, address::clamp_to_edge, filter::linear);
constexpr sampler wrap(coord::normalized, address::repeat, filter::linear);
float ease(float t) { return smoothstep(0.0f, 1.0f, t); }

// Intersect the view ray with the high ice veil and the denser, lower cloud deck.
// Each layer has its own wind vector and optical depth.
float3 skyLight(float3 ray, constant Camera &camera, texture2d<float> weather) {
    float h = max(ray.y, 0.01f);
    float mu = saturate(dot(ray, float3(-.493, .229, .8392)));
    float sun = 1 - mu;
    float3 sky = mix(float3(17,70,128), float3(251,193,146), exp(-5.4f*h));
    sky += float3(67,89,92)*(exp(-1.68f*h)-exp(-13.0f*h)) + float3(49,19,3)/(1+sun*13);
    float transmission = 1;
    for (int layer=1; layer>=0; --layer) {
        float height = layer ? 5580 : 1950;
        float distance = max(height - camera.eye.y, 1.0f)/h;
        float2 wind = layer ? float2(17.2,-4.0) : float2(6.2,1.5);
        float2 p = camera.eye.xz - float2(3,341) - wind*camera.time + distance*ray.xz;
        float f = height*.48818f+p.y*.87275f;
        float2 uv = .5f + float2(1210.0/1920.0,1210.0/1280.0)*float2(p.x,p.y*.48818f-height*.87275f)/max(f,1.f);
        // Compress the far periphery smoothly as the bank turns beyond the weather map.
        float2 beyond = max(float2(0),abs(uv-.5f)-.382f);
        float2 lookup = uv - sign(uv-.5f) * (beyond - .117f*tanh(beyond/.117f));
        float3 cloud = weather.sample(clampEdge, lookup).rgb*255;
        // A second patch of the weather field crosses the right edge as we bank.
        float2 bank = float2(uv.x-.796f,uv.y+.092f);
        cloud = mix(cloud,weather.sample(clampEdge,bank).rgb*255,ease((uv.x-.865f)/.147f));
        float a = lookup.y;
        float blue = 93+64*a-47*a*a-84*ease((a-.64f)/.46f)-24*ease((.45f-uv.x)/.45f);
        float thickness = saturate((blue-cloud.b+cloud.r-3)*.01f);
        float body = ease((thickness-.06f)*1.06f);
        float vapor = saturate((cloud.r-13-23*a-90*a*a)*.008f);
        float cover = layer ? (.21f*thickness+.71f*vapor)*(1-.63f*body) : thickness*(.26f+.74f*body);
        float2 border = min(uv,1-uv);
        float edge = ease((min(border.x,border.y)+.33f)*2.6f) * ease((h-.065f)/.135f);
        float tau = cover*edge*(layer ? 1.11f : 2.83f);
        float light = .18f+.75f*saturate((dot(cloud.rg,float2(.3,.7))-92)*.008f);
        float3 bounce = mix(float3(87,99,127),float3(255,213,175),light);
        float3 source = layer ? mix(float3(177,192,214),float3(255,218,180),saturate(.92f-h+mu*.24f))
                              : mix(mix(float3(228,205,192),cloud,ease(.23f+thickness*.79f)),bounce,.24f);
        source += float3(19,15,11)*((light-.41f)*.9f);
        source = mix(source,float3(245,198,156),.56f*exp(-3.8f*h));
        float through = exp(-tau);
        sky = mix(source,sky,through);
        transmission *= through;
    }
    sky += float3(77,37,11)*(.32f+.68f*transmission)/(1+sun*92) + float3(151,118,77)/(1+sun*780);
    return sky;
}

// A bank of backlit vapor ahead of the rider. Integrate along the actual path,
// with short steps near the eye so individual streamers sweep past the sides.
float3 vapor(float3 color, float3 ray, constant Camera &camera, texture3d<float> field) {
    float3 light = 0;
    float remaining = 1;
    for (int i=0; i<9; i++) {
        float s = (i+.45f)/9.f;
        float d = 8 + 1120*s*s;
        float3 p = camera.eye + d*ray;
        float3 q = (p - float3(1610,1440,3390))*float3(.00118,.00206,.00132);
        float3 seed = p + float3(-23,7,14)*camera.launch;
        float n = field.sample(wrap,seed/14800).r-.5f;
        float m = field.sample(wrap,seed/4630+n*.024f).r-.5f;
        float fine = field.sample(wrap,seed/1340+m*.013f).r-.5f;
        float cloud = 1.19f - length(q) + 1.26f*n + .69f*m + .24f*fine;
        float density = ease(.13f+cloud)*ease((p.y-928)/560);
        float alpha = 1-exp(-density*(.35f+3.1f*s));
        float exposure = saturate(.63f-.36f*q.x+.22f*q.y+.49f*m+.29f*fine-.32f*n - dot(ray,float3(.28,.16,-.23)));
        float3 source = mix(float3(150,171,204),float3(269,244,222),exposure);
        light += remaining*alpha*source;
        remaining *= 1-alpha;
    }
    return color*remaining+light;
}

// Pull the nearby vapor past the eye. The same 3D field that shapes the
// cloud breaks up the clearing, leaving wisps around the sides a little longer.
float cloudOpacity(float2 uv, float t, texture3d<float> field) {
    float2 p = (uv - float2(.47, .49)) * float2(1.42, 1);
    float3 q = float3(p * (3.8 - 1.65*t) + float2(.38, -.21)*t, 1.1*t) + float3(13, 17, 9);
    float bank = field.sample(wrap, q/64).r - .5;
    float curl = field.sample(wrap, (q*2.8 + bank*1.2)/64).r - .5;
    float mist = field.sample(wrap, (q*7.6 + curl*.9)/64).r - .5;
    float delay = clamp(.18 + .44*length(p) + .33*bank + .18*curl + .07*mist, .10, .58);
    return 1 - ease((t-delay)/.42);
}

fragment float4 skyFragment(Vertex in [[stage_in]], constant Camera &camera [[buffer(0)]],
                            texture2d<float> weather [[texture(0)]], texture2d<float> ridge [[texture(1)]],
                            texture3d<float> field [[texture(2)]]) {
    float3 ray = normalize(in.ray);
    float3 sky = skyLight(ray,camera,weather);
    float2 uv = in.uv;
    float2 axis = ray.xy/max(.01f,ray.z)+float2(.5875,-.273);
    float r = dot(axis,axis);
    float glow = .11f*saturate(1-1.5f*uv.x)*(1-uv.y)+.37f/(1+43*r)+.067f*(1-ease(r/.42f))/(1+6*r);
    float chroma = dot(sky,float3(.25,.65,.10));
    sky = (sky-118)*1.095f+118+float3(5,3,2)+float3(5,1,-3)*ease((chroma-100)/100);
    float luma = dot(sky,float3(.26,.62,.12));
    sky += (luma-sky)*.115f + float3(5,2,-3)*ease((luma-90)/120);
    sky *= 1-.145f*dot(uv-.5f,uv-.5f);
    sky = mix(sky,float3(278,206,130),glow);

    // Project the near skyline into the original camera. It falls below the
    // field of view as we climb, much faster than the distant clouds.
    float3 view = ray + (camera.eye - float3(-4.438,20.006,368.657))/730;
    float3 original = float3(dot(view,float3(.99993,-.0058,.00992)),
                             dot(view,float3(-.01036,-.8287,.5596)),
                             dot(view,float3(-.005,.5596,.8287)));
    float2 st = (float2(2560,-432)+3060*original.xy/max(.01f,original.z))/float2(5120,864);
    if (st.y>0 && st.x>0 && st.x<1 && camera.launch<1.9f) {
        float4 rock = ridge.sample(clampEdge,st);
        sky = mix(sky,rock.rgb*255,rock.a*(1-ease((camera.launch-.81f)/.77f))*ease((1-st.x)/.04f));
    }
    if (camera.launch>1.75f) sky = mix(sky, vapor(sky,ray,camera,field),ease((camera.launch-1.75f)/1.79f));
    float alpha = camera.clearing > 0 ? cloudOpacity(uv, camera.clearing, field) : 1;
    // Core Animation expects premultiplied color on a transparent Metal layer.
    return float4(saturate(sky/255)*alpha, alpha);
}
