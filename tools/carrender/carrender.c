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
static float sdCapsule(v3 p, v3 a, v3 b, float r) {
    v3 pa = sub(p, a), ba = sub(b, a);
    float h = clampf(dot(pa, ba) / dot(ba, ba), 0, 1);
    return len(sub(pa, mul(ba, h))) - r;
}
static float sdCapsuleX(v3 p, float x0, float x1, float r) {
    float x = clampf(p.x, x0, x1);
    return len(V(p.x - x, p.y, p.z)) - r;
}

static int CAR;
static float ROLL, YAW, DOOR = -1;
static int BRAKE;
static v3 PIVOT;

/* ------------------------------------------------------------------ cars
 * Blueprint-style modelling: the body is the (smoothed) intersection of three
 * extruded 2D outlines taken from the real cars' dimensions - side profile
 * (z,y), plan view (x,z) and rear section (x,y) - with wheel arches cut out
 * and correctly sized tyres tucked inside them.
 */
typedef struct { float x, y; } v2;

static float sdPoly(const v2 *v, int n, float px, float py) {
    float d = (px - v[0].x) * (px - v[0].x) + (py - v[0].y) * (py - v[0].y), sgn = 1;
    for (int i = 0, j = n - 1; i < n; j = i, i++) {
        float ex = v[j].x - v[i].x, ey = v[j].y - v[i].y;
        float wx = px - v[i].x, wy = py - v[i].y;
        float t = clampf((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1);
        float bx = wx - ex * t, by = wy - ey * t;
        d = minf(d, bx * bx + by * by);
        int c1 = py >= v[i].y, c2 = py < v[j].y, c3 = ex * wy > ey * wx;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) sgn = -sgn;
    }
    return sgn * sqrtf(d);
}

/* mirror a half outline (x >= 0, listed bottom->top or rear->front) into a full polygon */
static int mirror(const v2 *half, int n, v2 *out) {
    int k = 0;
    for (int i = 0; i < n; i++) out[k++] = half[i];
    for (int i = n - 1; i >= 0; i--) out[k++] = (v2){-half[i].x, half[i].y};
    return k;
}

typedef struct {
    const v2 *side; int nside;          /* (z, y) closed polygon */
    v2 plan[32]; int nplan;             /* (x, z) */
    v2 sect[32]; int nsect;             /* (x, y) */
    float axleR, axleF, wheelR, wheelRf, trackR, trackF, tyreW, tyreWf, archR;
    float hingeX, rearZ, hubR;          /* door hinge |x|, tail z, chrome hub radius */
    float exX[4]; int exN; float exY, exBore;   /* exhaust tips (|x|, mirrored) */
} CarDef;
#define NCARS 6

/* '63 Corvette Sting Ray coupe: L 4.45, W 1.77, H 1.26 m, wheelbase 2.49 */
static const v2 cvSide[] = {
    {-2.20f, 0.22f}, {-2.23f, 0.34f}, {-2.235f, 0.58f}, {-2.21f, 0.79f}, {-1.98f, 0.85f},
    {-1.62f, 0.91f}, {-1.30f, 1.03f}, {-0.85f, 1.18f}, {-0.40f, 1.255f}, {0.10f, 1.26f},
    {0.30f, 1.22f}, {0.66f, 0.93f}, {1.20f, 0.85f}, {1.75f, 0.79f}, {2.10f, 0.70f},
    {2.225f, 0.62f}, {2.23f, 0.44f}, {2.16f, 0.24f}, {1.60f, 0.20f}, {-1.70f, 0.20f}};
static const v2 cvPlanHalf[] = {
    {0.00f, -2.235f}, {0.62f, -2.23f}, {0.80f, -2.10f}, {0.880f, -1.75f}, {0.885f, -1.25f},
    {0.865f, -0.70f}, {0.845f, -0.20f}, {0.855f, 0.45f}, {0.875f, 1.25f}, {0.86f, 1.70f},
    {0.78f, 2.05f}, {0.58f, 2.225f}, {0.00f, 2.235f}};
static const v2 cvSectHalf[] = {
    {0.00f, 0.18f}, {0.70f, 0.19f}, {0.84f, 0.27f}, {0.880f, 0.45f}, {0.885f, 0.62f},
    {0.862f, 0.74f}, {0.80f, 0.81f}, {0.64f, 0.845f}, {0.59f, 0.97f}, {0.52f, 1.15f},
    {0.40f, 1.255f}, {0.00f, 1.27f}};

/* Ferrari Testarossa: L 4.485, W 1.976, H 1.13 m, wheelbase 2.55 */
static const v2 trSide[] = {
    {-2.22f, 0.20f}, {-2.25f, 0.30f}, {-2.255f, 0.70f}, {-2.235f, 0.86f}, {-1.80f, 0.92f},
    {-1.10f, 0.96f}, {-0.70f, 1.00f}, {-0.55f, 1.11f}, {0.15f, 1.13f}, {0.45f, 1.11f},
    {0.95f, 0.88f}, {1.55f, 0.76f}, {2.05f, 0.66f}, {2.24f, 0.56f}, {2.245f, 0.40f},
    {2.15f, 0.22f}, {1.60f, 0.17f}, {-1.70f, 0.17f}};
static const v2 trPlanHalf[] = {
    {0.00f, -2.255f}, {0.80f, -2.25f}, {0.94f, -2.12f}, {0.985f, -1.80f}, {0.988f, -1.10f},
    {0.975f, -0.40f}, {0.945f, 0.40f}, {0.915f, 1.20f}, {0.88f, 1.75f}, {0.80f, 2.10f},
    {0.62f, 2.245f}, {0.00f, 2.25f}};
static const v2 trSectHalf[] = {
    {0.00f, 0.16f}, {0.82f, 0.17f}, {0.95f, 0.26f}, {0.985f, 0.45f}, {0.988f, 0.70f},
    {0.97f, 0.84f}, {0.90f, 0.92f}, {0.70f, 0.98f}, {0.66f, 1.005f}, {0.56f, 1.09f},
    {0.42f, 1.13f}, {0.00f, 1.135f}};

/* Lamborghini Countach LP400S: L 4.14, W 2.00, H 1.07 m, wheelbase 2.45 */
static const v2 ctSide[] = {
    {-2.06f, 0.20f}, {-2.09f, 0.34f}, {-2.09f, 0.66f}, {-2.00f, 0.72f}, {-1.30f, 0.82f},
    {-0.72f, 0.91f}, {-0.45f, 1.05f}, {0.05f, 1.07f}, {0.35f, 1.01f}, {1.15f, 0.80f},
    {1.75f, 0.64f}, {2.06f, 0.50f}, {2.08f, 0.40f}, {2.00f, 0.22f}, {1.50f, 0.17f}, {-1.60f, 0.17f}};
static const v2 ctPlanHalf[] = {
    {0.00f, -2.09f}, {0.86f, -2.07f}, {0.99f, -1.72f}, {1.00f, -1.20f}, {0.95f, -0.50f},
    {0.92f, 0.50f}, {0.95f, 1.30f}, {0.85f, 1.85f}, {0.55f, 2.07f}, {0.00f, 2.08f}};
static const v2 ctSectHalf[] = {
    {0.00f, 0.16f}, {0.84f, 0.17f}, {0.97f, 0.26f}, {1.00f, 0.45f}, {0.99f, 0.62f},
    {0.93f, 0.73f}, {0.76f, 0.80f}, {0.66f, 0.88f}, {0.56f, 1.02f}, {0.42f, 1.07f}, {0.00f, 1.075f}};

/* '69 Dodge Charger: L 5.28, W 1.95, H 1.35 m, wheelbase 2.97 */
static const v2 chSide[] = {
    {-2.62f, 0.24f}, {-2.66f, 0.38f}, {-2.66f, 0.86f}, {-2.42f, 0.91f}, {-1.95f, 0.93f},
    {-1.70f, 1.00f}, {-1.00f, 1.33f}, {0.10f, 1.35f}, {0.55f, 1.18f}, {1.10f, 0.99f},
    {2.00f, 0.95f}, {2.60f, 0.92f}, {2.66f, 0.56f}, {2.60f, 0.24f}, {2.00f, 0.20f}, {-2.20f, 0.20f}};
static const v2 chPlanHalf[] = {
    {0.00f, -2.66f}, {0.88f, -2.65f}, {0.96f, -2.45f}, {0.975f, -1.80f}, {0.975f, 0.00f},
    {0.97f, 1.90f}, {0.94f, 2.50f}, {0.80f, 2.66f}, {0.00f, 2.67f}};
static const v2 chSectHalf[] = {
    {0.00f, 0.18f}, {0.86f, 0.19f}, {0.95f, 0.30f}, {0.975f, 0.55f}, {0.97f, 0.85f},
    {0.92f, 0.93f}, {0.72f, 0.96f}, {0.67f, 1.18f}, {0.58f, 1.33f}, {0.00f, 1.35f}};

/* DeLorean DMC-12: L 4.27, W 1.99, H 1.14 m, wheelbase 2.41 */
static const v2 dlSide[] = {
    {-2.12f, 0.22f}, {-2.14f, 0.34f}, {-2.14f, 0.78f}, {-1.95f, 0.83f}, {-1.30f, 0.87f},
    {-0.45f, 1.12f}, {0.20f, 1.14f}, {0.55f, 1.08f}, {1.15f, 0.84f}, {1.90f, 0.72f},
    {2.13f, 0.62f}, {2.14f, 0.45f}, {2.05f, 0.24f}, {1.50f, 0.18f}, {-1.70f, 0.18f}};
static const v2 dlPlanHalf[] = {
    {0.00f, -2.14f}, {0.86f, -2.13f}, {0.99f, -1.90f}, {0.995f, -1.20f}, {0.985f, 0.00f},
    {0.97f, 1.20f}, {0.92f, 1.85f}, {0.75f, 2.13f}, {0.00f, 2.14f}};
static const v2 dlSectHalf[] = {
    {0.00f, 0.17f}, {0.88f, 0.18f}, {0.97f, 0.28f}, {0.995f, 0.50f}, {0.99f, 0.78f},
    {0.96f, 0.84f}, {0.70f, 0.88f}, {0.62f, 1.00f}, {0.55f, 1.12f}, {0.00f, 1.14f}};

/* Porsche 930 Turbo: L 4.29, W 1.78, H 1.31 m, wheelbase 2.27 */
static const v2 p9Side[] = {
    {-2.12f, 0.28f}, {-2.16f, 0.44f}, {-2.15f, 0.72f}, {-2.05f, 0.80f}, {-1.60f, 0.88f},
    {-1.05f, 1.12f}, {-0.55f, 1.28f}, {-0.10f, 1.31f}, {0.35f, 1.26f}, {0.75f, 1.02f},
    {1.20f, 0.86f}, {1.80f, 0.78f}, {2.12f, 0.62f}, {2.15f, 0.45f}, {2.08f, 0.26f},
    {1.50f, 0.22f}, {-1.70f, 0.22f}};
static const v2 p9PlanHalf[] = {
    {0.00f, -2.15f}, {0.70f, -2.14f}, {0.86f, -1.95f}, {0.89f, -1.45f}, {0.86f, -0.90f},
    {0.80f, -0.40f}, {0.81f, 0.50f}, {0.84f, 1.20f}, {0.80f, 1.75f}, {0.62f, 2.10f}, {0.00f, 2.15f}};
static const v2 p9SectHalf[] = {
    {0.00f, 0.20f}, {0.78f, 0.21f}, {0.87f, 0.32f}, {0.89f, 0.52f}, {0.87f, 0.70f},
    {0.78f, 0.82f}, {0.65f, 0.86f}, {0.58f, 0.98f}, {0.52f, 1.18f}, {0.40f, 1.29f}, {0.00f, 1.31f}};

static CarDef DEF[NCARS];

static void initCars(void) {
    CarDef *c = &DEF[0];
    c->side = cvSide; c->nside = sizeof cvSide / sizeof cvSide[0];
    c->nplan = mirror(cvPlanHalf, sizeof cvPlanHalf / sizeof cvPlanHalf[0], c->plan);
    c->nsect = mirror(cvSectHalf, sizeof cvSectHalf / sizeof cvSectHalf[0], c->sect);
    c->axleR = -1.25f; c->axleF = 1.24f; c->wheelR = 0.335f; c->wheelRf = 0.335f;
    c->trackR = 0.725f; c->trackF = 0.715f; c->tyreW = 0.10f; c->tyreWf = 0.095f; c->archR = 0.385f;
    c = &DEF[1];
    c->side = trSide; c->nside = sizeof trSide / sizeof trSide[0];
    c->nplan = mirror(trPlanHalf, sizeof trPlanHalf / sizeof trPlanHalf[0], c->plan);
    c->nsect = mirror(trSectHalf, sizeof trSectHalf / sizeof trSectHalf[0], c->sect);
    c->axleR = -1.30f; c->axleF = 1.25f; c->wheelR = 0.325f; c->wheelRf = 0.31f;
    c->trackR = 0.83f; c->trackF = 0.76f; c->tyreW = 0.135f; c->tyreWf = 0.115f; c->archR = 0.37f;
#define OUTL(c, sd, pl, se) do { c->side = sd; c->nside = sizeof sd / sizeof sd[0]; \
        c->nplan = mirror(pl, sizeof pl / sizeof pl[0], c->plan); \
        c->nsect = mirror(se, sizeof se / sizeof se[0], c->sect); } while (0)
    c = &DEF[2]; OUTL(c, ctSide, ctPlanHalf, ctSectHalf);
    c->axleR = -1.20f; c->axleF = 1.25f; c->wheelR = 0.33f; c->wheelRf = 0.30f;
    c->trackR = 0.80f; c->trackF = 0.75f; c->tyreW = 0.17f; c->tyreWf = 0.12f; c->archR = 0.38f;
    c = &DEF[3]; OUTL(c, chSide, chPlanHalf, chSectHalf);
    c->axleR = -1.45f; c->axleF = 1.52f; c->wheelR = 0.35f; c->wheelRf = 0.35f;
    c->trackR = 0.76f; c->trackF = 0.77f; c->tyreW = 0.13f; c->tyreWf = 0.12f; c->archR = 0.40f;
    c = &DEF[4]; OUTL(c, dlSide, dlPlanHalf, dlSectHalf);
    c->axleR = -1.18f; c->axleF = 1.23f; c->wheelR = 0.33f; c->wheelRf = 0.31f;
    c->trackR = 0.80f; c->trackF = 0.79f; c->tyreW = 0.14f; c->tyreWf = 0.115f; c->archR = 0.37f;
    c = &DEF[5]; OUTL(c, p9Side, p9PlanHalf, p9SectHalf);
    c->axleR = -1.12f; c->axleF = 1.15f; c->wheelR = 0.32f; c->wheelRf = 0.31f;
    c->trackR = 0.74f; c->trackF = 0.70f; c->tyreW = 0.15f; c->tyreWf = 0.11f; c->archR = 0.37f;
    /* hinge, tail, hubs, exhausts */
    float hx[NCARS] = {0.84f, 0.96f, 0.93f, 0.96f, 0.98f, 0.81f};
    float rz[NCARS] = {-2.235f, -2.255f, -2.09f, -2.66f, -2.14f, -2.16f};
    float hub[NCARS] = {0.19f, 0.21f, 0.21f, 0.20f, 0.20f, 0.20f};
    float ex[NCARS][4] = {{0.50f}, {0.48f, 0.60f}, {0.10f, 0.22f}, {0.55f}, {0.18f}, {0.45f}};
    int exn[NCARS] = {1, 2, 2, 1, 1, 1};
    float exy[NCARS] = {0.27f, 0.24f, 0.22f, 0.24f, 0.22f, 0.25f};
    float exb[NCARS] = {0.025f, 0.021f, 0.022f, 0.026f, 0.022f, 0.026f};
    for (int i = 0; i < NCARS; i++) {
        DEF[i].hingeX = hx[i]; DEF[i].rearZ = rz[i]; DEF[i].hubR = hub[i];
        for (int k = 0; k < 4; k++) DEF[i].exX[k] = ex[i][k];
        DEF[i].exN = exn[i]; DEF[i].exY = exy[i]; DEF[i].exBore = exb[i];
    }
}

/* exhaust tips for any car (chrome cylinders along z through the tail) */
static float exhausts(const CarDef *c, v3 q) {
    float d = 1e9f;
    for (int k = 0; k < c->exN; k++)
        d = minf(d, sdCylZ(sub(q, V(c->exX[k], c->exY, c->rearZ + 0.08f)), 0.036f, 0.13f));
    return d;
}

static float bodySdf(const CarDef *c, v3 p) {
    float ds = sdPoly(c->side, c->nside, p.z, p.y);
    float dp = sdPoly(c->plan, c->nplan, p.x, p.z);
    float dc = sdPoly(c->sect, c->nsect, p.x, p.y);
    float d = smax(smax(ds, dp, 0.05f), dc, 0.06f);
    /* wheel arches: cylinders cut in from the sides only */
    v3 q = V(fabsf(p.x), p.y, p.z);
    float archR = sdCylX(sub(q, V(1.10f, c->wheelR, c->axleR)), c->archR, 0.42f, 0.0f);
    float archF = sdCylX(sub(q, V(1.10f, c->wheelRf, c->axleF)), c->archR - 0.01f, 0.42f, 0.0f);
    d = smax(d, -minf(archR, archF), 0.02f);
    return d;
}

static float tyres(const CarDef *c, v3 p) {
    v3 q = V(fabsf(p.x), p.y, p.z);
    return minf(sdCylX(sub(q, V(c->trackR, c->wheelR, c->axleR)), c->wheelR, c->tyreW, 0.045f),
                sdCylX(sub(q, V(c->trackF, c->wheelRf, c->axleF)), c->wheelRf, c->tyreWf, 0.045f));
}



static float corvette(v3 p, int *mat) {
    const CarDef *c = &DEF[0];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    /* raised rear-fender crowns either side of the deck */
    float crown = sdEllipsoid(sub(q, V(0.70f, 0.80f, -1.35f)), V(0.20f, 0.07f, 0.75f));
    d = smin(d, crown, 0.06f);
    /* the centre spine running down the split fastback onto the deck */
    float spine = minf(sdCapsule(p, V(0, 1.245f, -0.40f), V(0, 0.905f, -1.62f), 0.022f),
                       sdCapsule(p, V(0, 0.905f, -1.62f), V(0, 0.842f, -2.00f), 0.022f));
    d = smin(d, spine, 0.03f);
    *mat = M_BODY;
    /* bumper blades: wrap around the corners with hooked ends */
    float bump = minf(sdCapsuleX(sub(q, V(0, 0.47f, -2.265f)), 0.24f, 0.76f, 0.028f),
                 minf(sdCapsule(q, V(0.76f, 0.47f, -2.265f), V(0.86f, 0.36f, -2.17f), 0.026f),
                      sdCapsule(q, V(0.24f, 0.47f, -2.265f), V(0.215f, 0.38f, -2.255f), 0.024f)));
    if (bump < d) { d = bump; *mat = M_CHROME; }
    /* twin exhausts through the valance */
    float ex = sdCylZ(sub(q, V(0.50f, 0.27f, -2.12f)), 0.04f, 0.14f);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    /* left door mirror and rear-fender antenna */
    float mir = minf(sdEllipsoid(sub(p, V(-0.93f, 1.00f, 0.35f)), V(0.065f, 0.045f, 0.065f)),
                     sdCapsule(p, V(-0.86f, 0.93f, 0.38f), V(-0.92f, 0.99f, 0.36f), 0.014f));
    if (mir < d) { d = mir; *mat = M_CHROME; }
    float ant = sdCapsule(p, V(-0.62f, 0.86f, -1.60f), V(-0.67f, 1.22f, -1.82f), 0.017f);
    if (ant < d) { d = ant; *mat = M_CHROME; }
    float t = tyres(c, p);
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float testarossa(v3 p, int *mat) {
    const CarDef *c = &DEF[1];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    /* engine cover sits lower between the flying buttresses */
    float channel = sdRoundBox(sub(p, V(0, 1.10f, -1.60f)), V(0.47f, 0.17f, 0.98f), 0.03f);
    d = smax(d, -channel, 0.025f);
    /* body-colour door mirrors on stalks */
    float mir = minf(sdRoundBox(sub(q, V(1.045f, 1.00f, 0.55f)), V(0.065f, 0.045f, 0.035f), 0.02f),
                     sdCapsule(q, V(0.93f, 0.96f, 0.60f), V(1.00f, 0.99f, 0.56f), 0.016f));
    d = minf(d, mir);
    *mat = M_BODY;
    /* quad exhausts in two pairs under the lamps */
    float ex = minf(sdCylZ(sub(q, V(0.48f, 0.24f, -2.16f)), 0.036f, 0.12f),
                    sdCylZ(sub(q, V(0.60f, 0.24f, -2.16f)), 0.036f, 0.12f));
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = tyres(c, p);
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float countach(v3 p, int *mat) {
    const CarDef *c = &DEF[2];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    /* engine-cover hump and the V-wing on struts */
    d = smin(d, sdRoundBox(sub(p, V(0, 0.84f, -1.25f)), V(0.48f, 0.05f, 0.55f), 0.04f), 0.05f);
    float wing = sdRoundBox(sub(p, V(0, 1.07f, -1.78f)), V(0.84f, 0.022f, 0.17f), 0.015f);
    wing = minf(wing, sdRoundBox(sub(q, V(0.52f, 0.95f, -1.76f)), V(0.03f, 0.12f, 0.06f), 0.01f));
    d = minf(d, wing);
    *mat = M_BODY;
    float ex = exhausts(c, q);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = tyres(c, p);
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float charger(v3 p, int *mat) {
    const CarDef *c = &DEF[3];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    /* tunnelled rear window between the sail panels */
    d = smax(d, -sdRoundBox(sub(p, V(0, 1.25f, -1.85f)), V(0.50f, 0.32f, 0.86f), 0.03f), 0.03f);
    /* ducktail lip */
    d = smin(d, sdRoundBox(sub(p, V(0, 0.92f, -2.58f)), V(0.88f, 0.02f, 0.08f), 0.01f), 0.03f);
    *mat = M_BODY;
    float bump = sdCapsuleX(sub(q, V(0, 0.47f, -2.70f)), 0.0f, 0.90f, 0.035f);
    if (bump < d) { d = bump; *mat = M_CHROME; }
    float ex = exhausts(c, q);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = tyres(c, p);
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float delorean(v3 p, int *mat) {
    const CarDef *c = &DEF[4];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    *mat = M_BODY;
    float ex = exhausts(c, q);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = tyres(c, p);
    if (t < d) { d = t; *mat = M_TIRE; }
    return d;
}

static float porsche(v3 p, int *mat) {
    const CarDef *c = &DEF[5];
    v3 q = V(fabsf(p.x), p.y, p.z);
    float d = bodySdf(c, p);
    /* whale-tail spoiler on the engine lid */
    float tail = sdRoundBox(sub(p, V(0, 0.95f, -1.78f)), V(0.68f, 0.035f, 0.22f), 0.02f);
    tail = smin(tail, sdRoundBox(sub(p, V(0, 0.88f, -1.70f)), V(0.45f, 0.05f, 0.18f), 0.03f), 0.04f);
    d = smin(d, tail, 0.03f);
    *mat = M_BODY;
    float ex = exhausts(c, q);
    if (ex < d) { d = ex; *mat = M_CHROME; }
    float t = tyres(c, p);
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
    float hx = DEF[CAR].hingeX, hz = 0.25f, L = 1.05f;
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
    switch (CAR) {
    case 0: return corvette(p, mat);
    case 1: return testarossa(p, mat);
    case 2: return countach(p, mat);
    case 3: return charger(p, mat);
    case 4: return delorean(p, mat);
    default: return porsche(p, mat);
    }
}

static v3 normalAt(v3 p) {
    int m;
    const float e = 0.0015f;
    return norm(V(map(V(p.x + e, p.y, p.z), &m) - map(V(p.x - e, p.y, p.z), &m),
                  map(V(p.x, p.y + e, p.z), &m) - map(V(p.x, p.y - e, p.z), &m),
                  map(V(p.x, p.y, p.z + e), &m) - map(V(p.x, p.y, p.z - e), &m)));
}

/* ------------------------------------------------------------------ decals */
static int decalMore(v3 p, v3 q, v3 n, int rear) {
    float y = p.y;
    switch (CAR) {
    case 2: /* Countach */
        if (p.y > 1.04f && p.z < -1.55f && p.z > -2.0f) return n.y > 0.5f ? M_BODY : M_TRIM;   /* wing */
        if (n.z < -0.5f && y > 0.88f && p.z > -0.8f && q.x < 0.46f) return M_GLASS;            /* rear glass */
        if (fabsf(n.x) > 0.5f && y > 0.86f && p.z > -0.6f && p.z < 0.9f) return M_GLASS;
        if (n.y > 0.6f && q.x < 0.42f && p.z > -1.75f && p.z < -0.75f &&
            fmodf(-p.z * 12.0f, 1.0f) < 0.5f) return M_TRIM;                                    /* deck slats */
        if (rear) {
            if (y > 0.40f && y < 0.62f) {
                if (q.x < 0.55f) return fmodf((y - 0.40f) * 30.0f, 1.0f) < 0.5f ? M_TRIM : M_TRIM2;  /* grille */
                if (q.x < 0.62f) return M_PLATE;                                                 /* reverse */
                if (q.x < 0.95f) return y > 0.53f ? M_LIGHT : (q.x > 0.80f ? M_LIGHT : M_PLATE);
            }
            if (q.x < 0.18f && y > 0.26f && y < 0.36f) return M_PLATE;
            if (y < 0.36f) return M_TRIM;
            if (y > 0.64f && y < 0.66f && q.x < 0.12f) return M_ACCENT;                         /* badge */
        }
        return M_BODY;
    case 3: /* '69 Charger */
        if (n.z < -0.6f && y > 0.95f && y < 1.30f && p.z > -1.05f && p.z < -0.85f && q.x < 0.46f) return M_GLASS;
        if (fabsf(n.x) > 0.5f && y > 1.0f && p.z > -0.9f && p.z < 0.5f) return M_GLASS;
        if (n.y > 0.3f && p.z > -2.40f && p.z < -2.22f && y > 0.85f) return M_ACCENT;          /* bumblebee stripe */
        if (fabsf(n.x) > 0.6f && p.z > -2.40f && p.z < -2.22f && y > 0.55f) return M_ACCENT;
        if (rear) {
            if (y > 0.56f && y < 0.82f && q.x < 0.90f) {
                if (y < 0.585f || y > 0.795f || q.x > 0.875f) return M_CHROME;                  /* bezel */
                if (q.x < 0.22f && y > 0.64f && y < 0.74f) return fmodf(p.x * 40.0f + 9.0f, 1.0f) < 0.5f ? M_CHROME : M_TRIM;  /* CHARGER */
                if (fmodf(q.x * 9.0f, 1.0f) < 0.06f) return M_TRIM;                              /* lamp dividers */
                return M_LIGHT;
            }
            if (q.x < 0.18f && y > 0.28f && y < 0.40f) return M_PLATE;
        }
        return M_BODY;
    case 4: /* DeLorean */
        if (n.y > 0.25f && n.z < -0.25f && y > 0.88f && p.z > -1.30f && p.z < -0.42f && q.x < 0.58f)
            return fmodf((y - 0.88f) * 40.0f, 1.0f) < 0.55f ? M_TRIM : M_GLASS;                  /* louvres */
        if (fabsf(n.x) > 0.5f && y > 0.90f && p.z > -0.4f && p.z < 0.6f) return M_GLASS;
        if (fabsf(n.x) > 0.8f && fabsf(y - 0.60f) < 0.012f) return M_TRIM;                       /* side groove */
        if (rear) {
            if (y > 0.50f && y < 0.72f) {
                if (q.x > 0.56f && q.x < 0.95f) return q.x < 0.64f ? M_PLATE : M_LIGHT;
                return fmodf((y - 0.50f) * 36.0f, 1.0f) < 0.5f ? M_TRIM : M_TRIM2;               /* ribbed panel */
            }
            if (y > 0.745f && y < 0.772f && q.x < 0.14f && fmodf(p.x * 45.0f + 9.0f, 1.0f) < 0.55f) return M_CHROME;  /* DMC */
            if (y > 0.27f && y < 0.45f) return (q.x < 0.18f && y > 0.30f && y < 0.41f) ? M_PLATE : M_TRIM;
        }
        return M_BODY;
    default: /* Porsche 930 */
        if (p.y > 0.92f && p.z < -1.55f && p.z > -2.02f && fabsf(n.y) < 0.4f && n.z < -0.3f) return M_TRIM;  /* whale-tail rubber */
        if (n.y > 0.2f && n.z < -0.2f && y > 0.98f && p.z > -1.15f && p.z < -0.45f && q.x < 0.48f) return M_GLASS;
        if (fabsf(n.x) > 0.5f && y > 0.95f && p.z > -0.7f && p.z < 0.7f) return M_GLASS;
        if (rear) {
            if (y > 0.57f && y < 0.68f && q.x < 0.84f) {
                if (q.x > 0.62f) return y > 0.62f ? M_LIGHT : M_PLATE;
                if (q.x < 0.20f && y > 0.60f && y < 0.65f && fmodf(p.x * 50.0f + 9.0f, 1.0f) < 0.5f) return M_CHROME;  /* PORSCHE */
                return M_LIGHT;                                                                  /* reflector band */
            }
            if (y > 0.36f && y < 0.50f) return (q.x < 0.17f && y > 0.39f && y < 0.49f) ? M_PLATE : M_TRIM;
        }
        return M_BODY;
    }
}


static int decal(v3 p, v3 n, int mat) {
    v3 q = V(fabsf(p.x), p.y, p.z);
    if (DOOR >= 0) {
        if (p.y > 0.66f && p.y < 0.92f && fabsf(n.y) < 0.6f) return M_GLASS;
        if (fabsf(p.y - 0.58f) < 0.012f) return M_TRIM;
        return mat;
    }
    const CarDef *c = &DEF[CAR];
    if (mat == M_TIRE) {
        int rear = p.z < 0;
        float cy = rear ? c->wheelR : c->wheelRf, cz = rear ? c->axleR : c->axleF;
        float r = sqrtf((p.y - cy) * (p.y - cy) + (p.z - cz) * (p.z - cz));
        if (fabsf(n.x) > 0.7f && r < c->hubR) return r < 0.06f ? M_TRIM2 : M_CHROME;
        if (fabsf(n.x) < 0.6f && fmodf(p.y * 34.0f + 10.0f, 1.0f) < 0.38f) return M_TRIM;   /* tread blocks */
        return M_TIRE;
    }
    if (mat == M_CHROME) {
        if (n.z < -0.8f && p.z < c->rearZ - 0.01f) {        /* exhaust bore */
            for (int k = 0; k < c->exN; k++) {
                float bx = c->exX[k], by = c->exY;
                if (sqrtf((q.x - bx) * (q.x - bx) + (p.y - by) * (p.y - by)) < c->exBore) return M_TRIM;
            }
        }
        return M_CHROME;
    }
    if (mat != M_BODY) return mat;
    int rear = n.z < -0.72f && p.z < c->rearZ + 0.12f;
    if (p.y < 0.215f) return M_TRIM;                         /* sills / underbody */
    if (!CAR) {
        /* split rear window on the fastback, chrome surrounds */
        if (n.y > 0.25f && n.z < -0.30f && p.z > -1.62f && p.z < -0.45f && p.y > 0.93f) {
            float half = 0.47f - (p.y - 0.93f) * 0.45f;
            if (q.x < 0.034f) return M_BODY;                 /* the split / spine */
            if (p.z > -1.52f && q.x < half) {
                if (q.x < 0.058f || q.x > half - 0.03f || p.z < -1.47f || p.y > 1.19f) return M_CHROME;
                return M_GLASS;
            }
        }
        if (fabsf(n.x) > 0.5f && p.y > 0.93f && p.z > -1.05f && p.z < 0.55f) return M_GLASS;
        /* round crossed-flags emblem at the foot of the split */
        if (n.y > 0.3f && p.y > 0.84f) {
            float r = sqrtf(q.x * q.x + (p.z + 1.72f) * (p.z + 1.72f));
            if (r < 0.045f) return M_ACCENT;
            if (r < 0.064f) return M_CHROME;
        }
        if (rear) {
            float lx[2] = {0.43f, 0.65f};
            for (int i = 0; i < 2; i++) {
                float dx = q.x - lx[i], dy = p.y - 0.635f;
                float r = sqrtf(dx * dx + dy * dy);
                if (r < 0.068f) {
                    if ((dx + 0.022f) * (dx + 0.022f) + (dy - 0.024f) * (dy - 0.024f) < 0.00025f) return M_PLATE;  /* glint */
                    return M_LIGHT;
                }
                if (r < 0.084f) return M_CHROME;
            }
            if (q.x < 0.16f && p.y > 0.37f && p.y < 0.47f) return M_PLATE;
            /* "Corvette" script, right side above the lamps */
            if (p.x > 0.46f && p.x < 0.66f && p.y > 0.735f && p.y < 0.762f &&
                fmodf(p.x * 70.0f, 1.0f) < 0.55f) return M_CHROME;
        }
        return M_BODY;
    }
    if (CAR >= 2) return decalMore(p, q, n, rear);
    /* Testarossa */
    if (n.z < -0.6f && p.y > 0.95f && p.z > -0.70f && p.z < -0.45f && q.x < 0.44f) return M_GLASS;
    if (fabsf(n.x) > 0.5f && p.y > 0.93f && p.z > -0.55f && p.z < 0.85f && q.x < 0.80f) return M_GLASS;
    if (n.y > 0.6f && q.x < 0.44f && p.z > -2.10f && p.z < -0.66f && p.y < 0.99f)
        return fmodf(-p.z * 13.0f, 1.0f) < 0.75f ? M_TRIM : M_TRIM2;   /* black louvred engine cover */
    if (fabsf(n.x) > 0.75f && p.y > 0.40f && p.y < 0.70f && p.z > -1.05f && p.z < 0.55f &&
        fmodf((p.y - 0.40f) * 20.0f, 1.0f) < 0.42f) return M_TRIM;   /* side strakes */
    if (rear) {
        if (p.y > 0.40f && p.y < 0.725f && q.x < 0.95f) {
            if (q.x < 0.03f && p.y > 0.50f && p.y < 0.63f) return M_CHROME;      /* prancing-horse badge */
            if (fmodf((p.y - 0.40f) / 0.0405f, 1.0f) < 0.46f) return M_TRIM;  /* slat */
            if (q.x > 0.40f && q.x < 0.50f) return M_PLATE;                     /* reverse lamps */
            if (q.x > 0.50f && q.x < 0.91f) return M_LIGHT;                     /* tail lamps behind slats */
            return M_TRIM2;
        }
        /* lettering above the grille */
        if (p.y > 0.755f && p.y < 0.778f && q.x < 0.16f && fmodf(p.x * 55.0f + 20.0f, 1.0f) < 0.55f) return M_CHROME;
        if (q.x < 0.19f && p.y > 0.26f && p.y < 0.34f) return M_PLATE;
        if (p.y < 0.34f) return M_TRIM;                      /* black valance */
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
    initCars();
    CAR = atoi(argv[1]);
    ROLL = atof(argv[2]) * (float)M_PI / 180.0f;
    YAW = atof(argv[3]) * (float)M_PI / 180.0f;
    BRAKE = atoi(argv[4]);
    int lifted = atoi(argv[5]);
    DOOR = atof(argv[6]);
    const char *out = argv[7];
    int W = argc > 8 ? atoi(argv[8]) : 96;               /* canvas width (wider for yawed frames) */
    int frontPivot = argc > 9 ? atoi(argv[9]) : 0;       /* yaw about the front axle (handbrake) */
    float Sarg = argc > 10 ? atof(argv[10]) : 42.0f;     /* pixels per metre */
    int H = argc > 11 ? atoi(argv[11]) : 96;
    float pitchArg = argc > 12 ? atof(argv[12]) : -1;    /* camera tilt override (deg) */
    float yArg = argc > 13 ? atof(argv[13]) : -1;        /* screen y of the anchor */
    const int SS = 4;
    const float S = Sarg;
    /* camera looks slightly down; airborne spin frames are shot straight on so they fit */
    const float pitch = (pitchArg >= 0 ? pitchArg : (lifted ? 0.0f : 8.0f)) * (float)M_PI / 180.0f;
    v3 dir = V(0, -sinf(pitch), cosf(pitch));
    v3 up = V(0, cosf(pitch), sinf(pitch));
    LIGHT_DIR = norm(V(-0.45f, 0.78f, -0.45f));              /* upper left, behind the camera */
    /* grounded tilts pivot near the rear tyres; spins pivot on the car's centre */
    PIVOT = lifted ? V(0, 0.64f, 0) : frontPivot ? V(0, 0.30f, 1.25f) : V(0, 0.30f, -1.25f);
    /* screen anchor: rear-axle ground contact at y=87 (or pivot at y=48 when lifted) */
    float vAnchor, yAnchor;
    if (lifted) { vAnchor = dot(PIVOT, up); yAnchor = 48; }
    else { vAnchor = dot(V(0, 0, -1.25f), up); yAnchor = 87; }
    /* doors render with the hinge at x=2 so the open door fits a 32px sprite */
    if (yArg >= 0) yAnchor = yArg;
    float xAnchor = DOOR >= 0 ? 2.0f - DEF[CAR].hingeX * S : W * 0.5f;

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
