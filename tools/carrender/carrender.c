/* carrender - tiny SDF raymarcher for Str33t Fighter car placeholders.
 *
 * Renders a rear 3/4-ish view (behind, slightly above) of one of two cars,
 * outputting per-pixel material id, shade (0-255) and coverage (0-16, from
 * 4x4 supersampling). tools/render_cars.py quantizes this into the sprite
 * palette slot layout.
 *
 *   carrender <car 0|1> <roll deg> <yaw deg> <brake 0|1> <lifted 0|1> <door deg|-1> <out.bin>
 *
 * Units are metres. Car space: x right, y up, z forward (rear at -z).
 */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct { float x, y, z; } v3;
static v3 V(float x, float y, float z) { v3 r = {x, y, z}; return r; }
static v3 add(v3 a, v3 b) { return V(a.x + b.x, a.y + b.y, a.z + b.z); }
static v3 sub(v3 a, v3 b) { return V(a.x - b.x, a.y - b.y, a.z - b.z); }
static v3 mul(v3 a, float s) { return V(a.x * s, a.y * s, a.z * s); }
static float dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float len(v3 a) { return sqrtf(dot(a, a)); }
static v3 norm(v3 a) { return mul(a, 1.0f / len(a)); }
static float clampf(float v, float a, float b) { return v < a ? a : v > b ? b : v; }
static float maxf(float a, float b) { return a > b ? a : b; }
static float minf(float a, float b) { return a < b ? a : b; }

enum { M_NONE, M_BODY, M_GLASS, M_CHROME, M_TIRE, M_TRIM, M_LIGHT, M_PLATE, M_ACCENT, M_INTERIOR, M_TRIM2 };

static float smin(float a, float b, float k) {
    float h = clampf(0.5f + 0.5f * (b - a) / k, 0, 1);
    return b + (a - b) * h - k * h * (1 - h);
}
static float smax(float a, float b, float k) { return -smin(-a, -b, k); }

static float sdRoundBox(v3 p, v3 b, float r) {
    v3 q = V(fabsf(p.x) - b.x + r, fabsf(p.y) - b.y + r, fabsf(p.z) - b.z + r);
    v3 m = V(maxf(q.x, 0), maxf(q.y, 0), maxf(q.z, 0));
    return len(m) + minf(maxf(q.x, maxf(q.y, q.z)), 0) - r;
}
static float sdEllipsoid(v3 p, v3 r) {
    float k0 = len(V(p.x / r.x, p.y / r.y, p.z / r.z));
    float k1 = len(V(p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z)));
    return k0 * (k0 - 1.0f) / k1;
}
/* cylinder along x (wheels) */
static float sdCylX(v3 p, float r, float hw, float round) {
    float dx = fabsf(p.x) - hw + round, dr = sqrtf(p.y * p.y + p.z * p.z) - r + round;
    return minf(maxf(dx, dr), 0) + len(V(maxf(dx, 0), maxf(dr, 0), 0)) - round;
}
/* cylinder along z (exhaust tips) */
static float sdCylZ(v3 p, float r, float hz) {
    float dz = fabsf(p.z) - hz, dr = sqrtf(p.x * p.x + p.y * p.y) - r;
    return minf(maxf(dz, dr), 0) + len(V(maxf(dz, 0), maxf(dr, 0), 0));
}
static float sdCapsuleX(v3 p, float x0, float x1, float r) {
    float x = clampf(p.x, x0, x1);
    return len(V(p.x - x, p.y, p.z)) - r;
}

static int CAR;
static float ROLL, YAW, DOOR = -1;
static int BRAKE;
static v3 PIVOT;

/* ------------------------------------------------------------------ cars */
static float rearZ[2] = {-2.20f, -2.24f};

static float corvette(v3 p, int *mat) {
    v3 q = V(fabsf(p.x), p.y, p.z);
    /* lower body with rounded rear haunches and a sloping deck */
    float body = sdRoundBox(sub(p, V(0, 0.52f, 0)), V(0.84f, 0.27f, 2.2f), 0.14f);
    float hips = sdEllipsoid(sub(q, V(0.64f, 0.60f, -1.25f)), V(0.27f, 0.29f, 0.98f));
    float fend = sdEllipsoid(sub(q, V(0.66f, 0.58f, 1.30f)), V(0.22f, 0.24f, 0.85f));
    body = smin(body, smin(hips, fend, 0.1f), 0.14f);
    body = smax(body, dot(p, V(0, 0.993f, -0.119f)) - 0.9035f, 0.06f);   /* deck falls to the tail */
    /* fastback cabin, tapered, cut by the rear-window plane */
    v3 c = sub(p, V(0, 0.93f, -0.20f));
    c.x *= 1.0f + (p.y - 0.78f) * 0.75f;
    float cab = sdRoundBox(c, V(0.58f, 0.19f, 0.95f), 0.15f);
    cab = smax(cab, dot(p, V(0, 0.949f, -0.316f)) - 1.249f, 0.03f);
    body = smin(body, cab, 0.10f);
    float d = body;
    *mat = M_BODY;
    /* bumper blades */
    float bump = sdCapsuleX(sub(q, V(0, 0.43f, -2.27f)), 0.20f, 0.80f, 0.035f);
    if (bump < d) { d = bump; *mat = M_CHROME; }
    /* exhaust tips */
    float ex = sdCylZ(sub(q, V(0.38f, 0.22f, -2.15f)), 0.045f, 0.14f);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    /* tyres */
    float t = minf(sdCylX(sub(q, V(0.66f, 0.33f, -1.25f)), 0.33f, 0.115f, 0.05f),
                   sdCylX(sub(q, V(0.66f, 0.33f, 1.30f)), 0.33f, 0.115f, 0.05f));
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float testarossa(v3 p, int *mat) {
    v3 q = V(fabsf(p.x), p.y, p.z);
    float body = sdRoundBox(sub(p, V(0, 0.48f, 0)), V(0.98f, 0.26f, 2.24f), 0.11f);
    float nose = dot(p, V(0, 0.985f, 0.174f)) - (0.74f * 0.985f + 1.0f * 0.174f);    /* front slopes down */
    body = smax(body, nose, 0.08f);
    /* small cabin set forward */
    v3 c = sub(p, V(0, 0.92f, 0.30f));
    c.x *= 1.0f + (p.y - 0.74f) * 0.9f;
    float cab = sdRoundBox(c, V(0.62f, 0.21f, 0.85f), 0.16f);
    cab = smax(cab, dot(p, V(0, 0.3f, -0.954f)) - (0.75f * 0.3f + 0.55f * 0.954f), 0.03f);
    /* flying buttresses sweeping back over the engine deck */
    float but = sdRoundBox(sub(q, V(0.56f, 0.86f, -0.95f)), V(0.07f, 0.13f, 0.62f), 0.04f);
    but = smax(but, dot(p, V(0, 0.979f, -0.205f)) - 1.081f + 0.06f, 0.03f);
    body = smin(body, smin(cab, but, 0.06f), 0.08f);
    float d = body;
    *mat = M_BODY;
    float ex = minf(sdCylZ(sub(q, V(0.24f, 0.22f, -2.20f)), 0.04f, 0.12f),
                    sdCylZ(sub(q, V(0.36f, 0.22f, -2.20f)), 0.04f, 0.12f));
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = minf(sdCylX(sub(q, V(0.80f, 0.34f, -1.30f)), 0.34f, 0.17f, 0.05f),
                   sdCylX(sub(q, V(0.78f, 0.31f, 1.35f)), 0.31f, 0.13f, 0.05f));
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

/* car-space point -> distance; transform: yaw about y, roll about z through PIVOT */
static v3 toCar(v3 w) {
    v3 p = sub(w, PIVOT);
    float cr = cosf(-ROLL), sr = sinf(-ROLL);
    p = V(cr * p.x - sr * p.y, sr * p.x + cr * p.y, p.z);
    float cy = cosf(-YAW), sy = sinf(-YAW);
    p = V(cy * p.x + sy * p.z, p.y, -sy * p.x + cy * p.z);
    return add(p, PIVOT);
}
static v3 dirToCar(v3 n) {
    float cr = cosf(-ROLL), sr = sinf(-ROLL);
    n = V(cr * n.x - sr * n.y, sr * n.x + cr * n.y, n.z);
    float cy = cosf(-YAW), sy = sinf(-YAW);
    return V(cy * n.x + sy * n.z, n.y, -sy * n.x + cy * n.z);
}

/* open door, hinged at its front edge on the car's right side */
static float doorSdf(v3 p, int *mat) {
    float hx = CAR ? 0.96f : 0.84f, hz = 0.25f, L = 1.05f;
    float a = DOOR * (float)M_PI / 180.0f;
    v3 l = sub(p, V(hx, 0, hz));
    /* rotate into door space: u along door (backward when closed), w outward */
    float u = -l.z * cosf(a) + l.x * sinf(a);
    float w = l.x * cosf(a) + l.z * sinf(a);
    v3 dp = V(w, p.y - 0.62f, u - L * 0.5f);
    *mat = M_INTERIOR;
    return sdRoundBox(dp, V(0.03f, 0.32f, L * 0.5f), 0.02f);
}

static float map(v3 w, int *mat) {
    v3 p = toCar(w);
    if (DOOR >= 0) return doorSdf(p, mat);
    return CAR ? testarossa(p, mat) : corvette(p, mat);
}

static v3 normalAt(v3 p) {
    int m;
    const float e = 0.0015f;
    return norm(V(map(V(p.x + e, p.y, p.z), &m) - map(V(p.x - e, p.y, p.z), &m),
                  map(V(p.x, p.y + e, p.z), &m) - map(V(p.x, p.y - e, p.z), &m),
                  map(V(p.x, p.y, p.z + e), &m) - map(V(p.x, p.y, p.z - e), &m)));
}

/* ------------------------------------------------------------------ decals */
static int decal(v3 p, v3 n, int mat) {
    v3 q = V(fabsf(p.x), p.y, p.z);
    if (DOOR >= 0) {
        if (p.y > 0.66f && p.y < 0.92f && fabsf(n.y) < 0.6f) return M_GLASS;
        if (fabsf(p.y - 0.58f) < 0.012f) return M_TRIM;
        return mat;
    }
    if (mat != M_BODY && mat != M_CHROME && mat != M_TIRE) return mat;
    if (mat == M_TIRE) {
        float r = sqrtf((p.y - (CAR ? 0.34f : 0.33f)) * (p.y - (CAR ? 0.34f : 0.33f)) +
                        (p.z - (p.z < 0 ? -1.27f : 1.3f)) * (p.z - (p.z < 0 ? -1.27f : 1.3f)));
        if (fabsf(n.x) > 0.75f && r < 0.20f) return M_CHROME;
        return M_TIRE;
    }
    if (mat == M_CHROME) {
        if (n.z < -0.8f && p.z < -2.25f && sqrtf((q.x - (CAR ? (q.x < 0.30f ? 0.24f : 0.36f) : 0.38f)) *
              (q.x - (CAR ? (q.x < 0.30f ? 0.24f : 0.36f) : 0.38f)) + (p.y - 0.22f) * (p.y - 0.22f)) < 0.026f)
            return M_TRIM;                                   /* exhaust bore */
        return M_CHROME;
    }
    int rear = n.z < -0.72f && p.z < rearZ[CAR] + 0.15f;
    if (!CAR) {
        /* split rear window on the fastback plane */
        float pl = dot(p, V(0, 0.949f, -0.316f)) - 1.249f;
        if (fabsf(pl) < 0.02f && p.y > 0.84f) {
            float tx = fabsf(p.x) * (1.0f + (p.y - 0.78f) * 0.75f);
            if (tx < 0.035f) return M_BODY;                  /* the split */
            if (tx < 0.44f && p.y < 1.08f) return M_GLASS;
        }
        if (fabsf(n.x) > 0.55f && p.y > 0.86f && p.z > -1.2f && p.z < 0.6f) return M_GLASS;
        if (rear) {
            float lx[2] = {0.42f, 0.66f};
            for (int i = 0; i < 2; i++) {
                float r = sqrtf((q.x - lx[i]) * (q.x - lx[i]) + (p.y - 0.57f) * (p.y - 0.57f));
                if (r < 0.072f) return M_LIGHT;
                if (r < 0.088f) return M_CHROME;
            }
            if (q.x < 0.17f && p.y > 0.37f && p.y < 0.49f) return M_PLATE;
        }
        if (n.y > 0.5f && q.x < 0.05f && p.z < -1.45f) return M_ACCENT;   /* deck stripe */
        return M_BODY;
    }
    /* Testarossa */
    if (n.z < -0.55f && p.y > 0.80f && p.z > -0.75f && p.z < -0.30f && q.x < 0.45f) return M_GLASS;
    if (fabsf(n.x) > 0.55f && p.y > 0.82f && p.z > -0.5f && p.z < 1.0f && q.x < 0.80f) return M_GLASS;
    if (n.y > 0.7f && q.x < 0.44f && p.z > -1.55f && p.z < -0.75f &&
        fmodf(-p.z * 14.0f, 1.0f) < 0.35f) return M_TRIM;   /* engine-cover louvres */
    if (fabsf(n.x) > 0.8f && p.y > 0.36f && p.y < 0.62f && p.z > -0.9f && p.z < 0.9f &&
        fmodf((p.y - 0.36f) * 22.0f, 1.0f) < 0.45f) return M_TRIM;   /* side strakes */
    if (rear) {
        if (p.y > 0.36f && p.y < 0.645f && q.x < 0.93f) {
            if (fmodf((p.y - 0.36f) / 0.041f, 1.0f) < 0.48f) return M_TRIM;   /* slat */
            if (q.x > 0.42f && q.x < 0.90f) return M_LIGHT;                    /* lamps behind slats */
            return M_TRIM2;
        }
        if (p.y > 0.698f && p.y < 0.716f) return M_ACCENT;   /* pinstripe */
        if (q.x < 0.19f && p.y > 0.245f && p.y < 0.335f) return M_PLATE;
        if (p.y < 0.34f) return M_TRIM;                      /* diffuser */
    }
    return M_BODY;
}

/* ------------------------------------------------------------------ shading */
static v3 LIGHT_DIR;
static float env(v3 r) {
    if (r.y > 0.02f) return 0.62f + 0.38f * r.y;             /* sky */
    if (r.y > -0.06f) return 0.95f;                          /* bright horizon line */
    return 0.12f + 0.1f * (1 + r.y);                         /* road */
}
static float ao(v3 p, v3 n) {
    float occ = 0, s = 1;
    for (int i = 1; i <= 5; i++) {
        float h = 0.02f * i;
        int m;
        occ += (h - map(add(p, mul(n, h)), &m)) * s;
        s *= 0.75f;
    }
    return clampf(1.0f - 4.0f * occ, 0, 1);
}

static float shade(int mat, v3 p, v3 n, v3 d, v3 lp, v3 ln) {
    v3 r = sub(d, mul(n, 2 * dot(d, n)));
    float ndl = maxf(0, dot(n, LIGHT_DIR));
    float spec = powf(maxf(0, dot(r, LIGHT_DIR)), 36);
    float fres = powf(1 - maxf(0, dot(n, mul(d, -1))), 4);
    float occ = ao(p, n);
    float sky = 0.5f + 0.5f * n.y;
    switch (mat) {
    case M_BODY: case M_INTERIOR: {
        float v = (0.46f * ndl + 0.20f * sky) * occ + 0.28f * fres * env(r) + 0.70f * spec;
        v = powf(clampf(v, 0, 1), 1.25f);
        /* clearcoat: crisp reflection of the bright horizon line */
        if (r.y > -0.06f && r.y < 0.05f && n.y > 0.15f) v += 0.30f;
        else if (r.y > 0.45f && n.y > 0.55f) v += 0.10f;   /* upward faces pick up the sky */
        return clampf(mat == M_INTERIOR ? v * 0.6f : v, 0, 1);
    }
    case M_ACCENT: return 1;
    case M_GLASS: {
        float g = 0.18f + 0.6f * env(r) * (0.2f + fres) + spec;
        float st = fmodf(lp.x * 1.3f + lp.y * 2.2f + 20.0f, 0.62f);   /* diagonal reflection streaks */
        if (st < 0.07f || (st > 0.13f && st < 0.16f)) g += 0.55f;
        return clampf(g, 0, 1);
    }
    case M_CHROME: return clampf(0.85f * env(r) * (0.6f + 0.4f * occ) + spec, 0, 1);
    case M_TIRE: return clampf((0.35f * ndl + 0.3f * sky) * occ + 0.25f * spec, 0, 1);
    case M_TRIM: return clampf((0.25f * ndl + 0.15f * sky) * occ + 0.2f * spec, 0, 1);
    case M_TRIM2: return 0.5f;
    case M_PLATE: return clampf(0.6f + 0.4f * ndl, 0, 1);
    case M_LIGHT: {
        /* lens: bright core, dimmer rim (brake lights: all bright) */
        float c = BRAKE ? 1.0f : 0.45f + 0.5f * ndl + 0.6f * spec;
        return clampf(c, 0, 1);
    }
    }
    (void)lp; (void)ln;
    return 0.5f;
}

int main(int argc, char **argv) {
    if (argc < 8) {
        fprintf(stderr, "usage: carrender car roll yaw brake lifted door out.bin\n");
        return 1;
    }
    CAR = atoi(argv[1]);
    ROLL = atof(argv[2]) * (float)M_PI / 180.0f;
    YAW = atof(argv[3]) * (float)M_PI / 180.0f;
    BRAKE = atoi(argv[4]);
    int lifted = atoi(argv[5]);
    DOOR = atof(argv[6]);
    const char *out = argv[7];

    const int W = 96, H = 96, SS = 4;
    const float S = 42.0f;                                   /* pixels per metre */
    /* camera looks slightly down; airborne spin frames are shot straight on so they fit */
    const float pitch = (lifted ? 0.0f : 8.0f) * (float)M_PI / 180.0f;
    v3 dir = V(0, -sinf(pitch), cosf(pitch));
    v3 up = V(0, cosf(pitch), sinf(pitch));
    LIGHT_DIR = norm(V(-0.45f, 0.78f, -0.45f));              /* upper left, behind the camera */
    /* grounded tilts pivot near the rear tyres; spins pivot on the car's centre */
    PIVOT = lifted ? V(0, 0.64f, 0) : V(0, 0.30f, -1.25f);
    /* screen anchor: rear-axle ground contact at y=87 (or pivot at y=48 when lifted) */
    float vAnchor, yAnchor;
    if (lifted) { vAnchor = dot(PIVOT, up); yAnchor = 48; }
    else { vAnchor = dot(V(0, 0, -1.25f), up); yAnchor = 87; }
    /* doors render with the hinge at x=2 so the open door fits a 32px sprite */
    float xAnchor = DOOR >= 0 ? 2.0f - (CAR ? 0.96f : 0.84f) * S : 48.0f;

    unsigned char *buf = calloc(W * H, 3);
    for (int py = 0; py < H; py++)
        for (int px = 0; px < W; px++) {
            int cnt[16] = {0};
            float sh[16] = {0};
            int hits = 0;
            for (int sy = 0; sy < SS; sy++)
                for (int sx = 0; sx < SS; sx++) {
                    float fx = px + (sx + 0.5f) / SS, fy = py + (sy + 0.5f) / SS;
                    float u = (fx - xAnchor) / S, v = (yAnchor - fy) / S + vAnchor;
                    v3 o = add(add(mul(V(1, 0, 0), u), mul(up, v)), mul(dir, -8));
                    float t = 0;
                    int mat = 0, hit = 0;
                    for (int i = 0; i < 160 && t < 16; i++) {
                        v3 p = add(o, mul(dir, t));
                        float d = map(p, &mat);
                        if (d < 0.0012f) { hit = 1; break; }
                        t += d * 0.9f;
                    }
                    if (!hit) continue;
                    v3 p = add(o, mul(dir, t));
                    v3 n = normalAt(p);
                    v3 lp = toCar(p), ln = dirToCar(n);
                    int m = decal(lp, ln, mat);
                    float s = shade(m, p, n, dir, lp, ln);
                    cnt[m]++;
                    sh[m] += s;
                    hits++;
                }
            unsigned char *o = buf + (py * W + px) * 3;
            if (hits * 2 < SS * SS) continue;                /* less than half covered: transparent */
            int best = 0;
            for (int m = 1; m < 16; m++) if (cnt[m] > cnt[best]) best = m;
            o[0] = (unsigned char)best;
            o[1] = (unsigned char)clampf(sh[best] / cnt[best] * 255.0f, 0, 255);
            o[2] = (unsigned char)hits;
        }
    FILE *f = fopen(out, "wb");
    fwrite(buf, 3, W * H, f);
    fclose(f);
    free(buf);
    return 0;
}
