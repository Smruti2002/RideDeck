// RideDeck search and routing proxy: the provider logic, free of Firebase so
// it can be unit-tested. index.ts wraps it in one HTTPS Cloud Function that
// checks App Check first.
//
// Privacy rules (SDD, Security and privacy, risk 9):
// - No rider, install or IP identifier is forwarded to a provider. Calls
//   come from this server, carry only the query, and the location bias is
//   rounded to about 1 km.
// - Queries are never logged. Errors log the endpoint and status only.

import { createHash } from "node:crypto";

export type FetchLike = (
  url: string,
  init?: { method?: string; headers?: Record<string, string>; body?: string },
) => Promise<{ ok: boolean; status: number; json(): Promise<unknown> }>;

export interface ProxyConfig {
  geoapifyKey: string;
  /** Valhalla base URL, e.g. https://api.stadiamaps.com or a self-hosted one. */
  valhallaUrl: string;
  /** Sent as ?api_key=; empty for a self-hosted Valhalla. */
  valhallaKey: string;
  /** "/v1" for Stadia Maps, "" for a plain Valhalla server. */
  valhallaSuffix?: string;
  fetch: FetchLike;
  now?: () => number;
}

export interface ProxyRequest {
  method: string;
  /** "suggest", "reverse", "nearby" or "route". */
  endpoint: string;
  query: Record<string, string | undefined>;
  body: unknown;
  /** Who to rate-limit: a hash of the App Check token (never stored raw). */
  clientKey: string;
}

export interface ProxyResponse {
  status: number;
  body: unknown;
  headers?: Record<string, string>;
}

export class HttpError extends Error {
  constructor(
    readonly status: number,
    message: string,
  ) {
    super(message);
  }
}

// ---------------------------------------------------------------- helpers

export function hashKey(raw: string): string {
  return createHash("sha256").update(raw).digest("hex").slice(0, 32);
}

/** Rounds to 2 decimals: about 1.1 km of latitude. */
export function roundCoarse(v: number): number {
  return Math.round(v * 100) / 100;
}

function num(v: unknown, name: string, min: number, max: number): number {
  const n = typeof v === "string" ? Number(v) : (v as number);
  if (typeof n !== "number" || !Number.isFinite(n) || n < min || n > max) {
    throw new HttpError(400, `bad ${name}`);
  }
  return n;
}

function point(v: unknown, name: string): { lat: number; lng: number } {
  if (!v || typeof v !== "object") throw new HttpError(400, `bad ${name}`);
  const o = v as Record<string, unknown>;
  return {
    lat: num(o.lat, `${name}.lat`, -90, 90),
    lng: num(o.lng, `${name}.lng`, -180, 180),
  };
}

/** Small TTL + LRU cache. One per function instance. */
export class TtlCache<T> {
  private map = new Map<string, { at: number; value: T }>();
  constructor(
    private readonly max: number,
    private readonly ttlMs: number,
    private readonly now: () => number = Date.now,
  ) {}

  get(key: string): T | undefined {
    const e = this.map.get(key);
    if (!e) return undefined;
    if (this.now() - e.at > this.ttlMs) {
      this.map.delete(key);
      return undefined;
    }
    // Refresh LRU order.
    this.map.delete(key);
    this.map.set(key, e);
    return e.value;
  }

  set(key: string, value: T): void {
    this.map.delete(key);
    this.map.set(key, { at: this.now(), value });
    while (this.map.size > this.max) {
      const oldest = this.map.keys().next().value as string;
      this.map.delete(oldest);
    }
  }

  get size(): number {
    return this.map.size;
  }
}

/** Fixed-window rate limit per client and endpoint, per instance. */
export class RateLimiter {
  private windows = new Map<string, { start: number; count: number }>();
  constructor(
    private readonly limits: Record<string, number>,
    private readonly windowMs = 60_000,
    private readonly now: () => number = Date.now,
  ) {}

  allow(client: string, endpoint: string): boolean {
    const limit = this.limits[endpoint] ?? 30;
    const key = `${client}:${endpoint}`;
    const t = this.now();
    const w = this.windows.get(key);
    if (!w || t - w.start >= this.windowMs) {
      this.windows.set(key, { start: t, count: 1 });
      if (this.windows.size > 50_000) this.prune(t);
      return true;
    }
    w.count++;
    return w.count <= limit;
  }

  private prune(t: number): void {
    for (const [k, w] of this.windows) {
      if (t - w.start >= this.windowMs) this.windows.delete(k);
    }
  }
}

/** Requests a minute, per install. Suggestions fire while typing. */
export const DEFAULT_LIMITS: Record<string, number> = {
  suggest: 60,
  reverse: 20,
  nearby: 20,
  route: 12,
};

// ---------------------------------------------------------------- search

export interface PlaceOut {
  name: string;
  detail: string;
  lat: number;
  lng: number;
  id?: string;
}

interface GeoapifyResult {
  name?: string;
  formatted?: string;
  address_line1?: string;
  address_line2?: string;
  street?: string;
  city?: string;
  lat?: number;
  lon?: number;
  place_id?: string;
}

export function placeFromGeoapify(r: GeoapifyResult): PlaceOut | null {
  if (typeof r.lat !== "number" || typeof r.lon !== "number") return null;
  const name = r.name || r.address_line1 || r.street || r.formatted || "";
  let detail = r.address_line2 || r.city || "";
  if (detail === name) detail = "";
  return {
    name,
    detail,
    lat: r.lat,
    lng: r.lon,
    ...(r.place_id ? { id: r.place_id } : {}),
  };
}

const NEARBY_CATEGORIES: Record<string, string> = {
  fuel: "service.vehicle.fuel",
  hospital: "healthcare.hospital",
  food: "catering.restaurant,catering.fast_food,catering.cafe",
};

// ---------------------------------------------------------------- routing

export const STYLES = ["fastest", "fun", "simple"] as const;
export type Style = (typeof STYLES)[number];

const PROFILES: Record<string, string> = {
  motorcycle: "motorcycle",
  motorScooter: "motor_scooter",
  auto: "auto",
};

/**
 * Valhalla costing options for each route style (SDD, Route styles).
 * Fastest uses defaults. Fun leans on curvy roads, avoids highways and
 * stays off unpaved tracks. Simple prefers main roads and charges extra per
 * turn.
 */
export function costingOptions(
  costing: string,
  style: Style,
): Record<string, number> {
  const scooter = costing === "motor_scooter";
  const twoWheeler = costing === "motorcycle" || scooter;
  switch (style) {
    case "fastest":
      return {};
    case "fun":
      return twoWheeler
        ? {
            ...(costing === "motorcycle" ? { use_curvature: 0.9 } : {}),
            ...(scooter ? { use_primary: 0.3, use_hills: 0.7 } : {}),
            use_highways: 0.1,
            use_trails: 0,
          }
        : { use_highways: 0.1 };
    case "simple":
      return {
        ...(scooter ? { use_primary: 0.9 } : { use_highways: 0.9 }),
        maneuver_penalty: 30,
        ...(twoWheeler ? { use_trails: 0 } : {}),
      };
  }
}

export function routeRequest(
  b: {
    from: { lat: number; lng: number };
    to: { lat: number; lng: number };
    via: { lat: number; lng: number }[];
    heading?: number;
    costing: string;
  },
  style: Style,
): Record<string, unknown> {
  const locations: Record<string, unknown>[] = [
    {
      lat: b.from.lat,
      lon: b.from.lng,
      type: "break",
      ...(b.heading !== undefined
        ? { heading: Math.round(b.heading), heading_tolerance: 60 }
        : {}),
    },
    ...b.via.map((v) => ({ lat: v.lat, lon: v.lng, type: "break" })),
    { lat: b.to.lat, lon: b.to.lng, type: "break" },
  ];
  return {
    locations,
    costing: b.costing,
    costing_options: { [b.costing]: costingOptions(b.costing, style) },
    directions_options: { units: "kilometers", language: "en-US" },
    turn_lanes: true,
  };
}

// --- Polyline (precision 6), to merge legs the same way the app does.

export function decodePolyline(s: string, precision = 6): [number, number][] {
  const f = Math.pow(10, precision);
  const out: [number, number][] = [];
  let i = 0,
    lat = 0,
    lng = 0;
  while (i < s.length) {
    for (const which of [0, 1]) {
      let shift = 0,
        result = 0,
        b: number;
      do {
        b = s.charCodeAt(i++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      const d = result & 1 ? ~(result >> 1) : result >> 1;
      if (which === 0) lat += d;
      else lng += d;
    }
    out.push([lat / f, lng / f]);
  }
  return out;
}

export function encodePolyline(pts: [number, number][], precision = 6): string {
  const f = Math.pow(10, precision);
  let out = "",
    pLat = 0,
    pLng = 0;
  const enc = (v: number) => {
    let x = v < 0 ? ~(v << 1) : v << 1;
    while (x >= 0x20) {
      out += String.fromCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    out += String.fromCharCode(x + 63);
  };
  for (const [la, ln] of pts) {
    const lat = Math.round(la * f),
      lng = Math.round(ln * f);
    enc(lat - pLat);
    enc(lng - pLng);
    pLat = lat;
    pLng = lng;
  }
  return out;
}

/**
 * Joins a trip's legs into one shape exactly as PlannedRoute.fromValhallaTrip
 * does in the app (each later leg drops its first point), so speed-limit
 * segment indices line up.
 */
export function mergedShape(trip: {
  legs?: { shape?: string }[];
}): [number, number][] {
  const out: [number, number][] = [];
  for (const leg of trip.legs ?? []) {
    const pts = decodePolyline(leg.shape ?? "");
    out.push(...(out.length === 0 ? pts : pts.slice(1)));
  }
  return out;
}

interface TraceEdge {
  speed_limit?: number | string;
  begin_shape_index?: number;
  end_shape_index?: number;
}

/**
 * Turns trace_attributes edges into [from, to, kmh] spans over shape
 * segments, joining neighbours with the same limit. Edges without a known
 * limit are left out, so the app shows no sign there.
 */
export function speedLimitSpans(edges: TraceEdge[]): [number, number, number][] {
  const out: [number, number, number][] = [];
  for (const e of edges) {
    const kmh = typeof e.speed_limit === "number" ? e.speed_limit : 0;
    const a = e.begin_shape_index,
      b = e.end_shape_index;
    if (kmh <= 0 || kmh > 150 || a === undefined || b === undefined || b <= a) {
      continue;
    }
    const last = out[out.length - 1];
    if (last && last[2] === kmh && last[1] === a) last[1] = b;
    else out.push([a, b, kmh]);
  }
  return out;
}

// ---------------------------------------------------------------- proxy

export class Proxy {
  private searchCache: TtlCache<unknown>;
  private routeCache: TtlCache<unknown>;
  private limiter: RateLimiter;
  private now: () => number;

  constructor(
    private readonly cfg: ProxyConfig,
    limits: Record<string, number> = DEFAULT_LIMITS,
  ) {
    this.now = cfg.now ?? Date.now;
    // Place results barely change; routes depend on traffic-free costing
    // only, but keep them short so road changes show up.
    this.searchCache = new TtlCache(5000, 24 * 3600_000, this.now);
    this.routeCache = new TtlCache(500, 10 * 60_000, this.now);
    this.limiter = new RateLimiter(limits, 60_000, this.now);
  }

  async handle(req: ProxyRequest): Promise<ProxyResponse> {
    try {
      if (!this.limiter.allow(req.clientKey, req.endpoint)) {
        return {
          status: 429,
          body: { error: "rate limited" },
          headers: { "Retry-After": "30" },
        };
      }
      switch (req.endpoint) {
        case "suggest":
          return ok(await this.suggest(req));
        case "reverse":
          return ok(await this.reverse(req));
        case "nearby":
          return ok(await this.nearby(req));
        case "route":
          if (req.method !== "POST") throw new HttpError(405, "use POST");
          return ok(await this.route(req.body));
        default:
          throw new HttpError(404, "unknown endpoint");
      }
    } catch (e) {
      if (e instanceof HttpError) {
        return { status: e.status, body: { error: e.message } };
      }
      // Never log the query, only that a provider call failed.
      console.error(`proxy ${req.endpoint} failed: ${(e as Error).message}`);
      return { status: 502, body: { error: "provider failed" } };
    }
  }

  private async getJson(url: string, init?: Parameters<FetchLike>[1]) {
    const r = await this.cfg.fetch(url, init);
    if (!r.ok) {
      if (r.status === 400) throw new HttpError(422, "provider rejected");
      throw new Error(`provider status ${r.status}`);
    }
    return r.json();
  }

  private async cached<T>(
    cache: TtlCache<unknown>,
    key: string,
    load: () => Promise<T>,
  ): Promise<T> {
    const hit = cache.get(key);
    if (hit !== undefined) return hit as T;
    const v = await load();
    cache.set(key, v);
    return v;
  }

  private geoapify(path: string, params: Record<string, string>): string {
    if (!this.cfg.geoapifyKey) throw new HttpError(503, "search not set up");
    const u = new URL(`https://api.geoapify.com${path}`);
    for (const [k, v] of Object.entries(params)) u.searchParams.set(k, v);
    u.searchParams.set("apiKey", this.cfg.geoapifyKey);
    return u.toString();
  }

  async suggest(req: ProxyRequest) {
    const q = (req.query.q ?? "").trim().replace(/\s+/g, " ");
    if (q.length < 3) return { results: [] };
    if (q.length > 120) throw new HttpError(400, "query too long");
    const hasBias = req.query.lat !== undefined && req.query.lng !== undefined;
    const lat = hasBias ? roundCoarse(num(req.query.lat, "lat", -90, 90)) : null;
    const lng = hasBias
      ? roundCoarse(num(req.query.lng, "lng", -180, 180))
      : null;
    const key = `s:${q.toLowerCase()}:${lat}:${lng}`;
    return this.cached(this.searchCache, key, async () => {
      const params: Record<string, string> = {
        text: q,
        filter: "countrycode:in",
        limit: "8",
        format: "json",
        lang: "en",
      };
      if (lat !== null && lng !== null) {
        params.bias = `proximity:${lng},${lat}`;
      }
      const j = (await this.getJson(
        this.geoapify("/v1/geocode/autocomplete", params),
      )) as { results?: GeoapifyResult[] };
      return { results: places(j.results ?? []) };
    });
  }

  async reverse(req: ProxyRequest) {
    // Reverse needs the real spot (a dropped pin), but 4 decimals (~11 m) is
    // plenty and keeps the cache useful.
    const lat = Math.round(num(req.query.lat, "lat", -90, 90) * 1e4) / 1e4;
    const lng = Math.round(num(req.query.lng, "lng", -180, 180) * 1e4) / 1e4;
    return this.cached(this.searchCache, `r:${lat}:${lng}`, async () => {
      const j = (await this.getJson(
        this.geoapify("/v1/geocode/reverse", {
          lat: String(lat),
          lon: String(lng),
          format: "json",
          lang: "en",
        }),
      )) as { results?: GeoapifyResult[] };
      return { results: places(j.results ?? []).slice(0, 1) };
    });
  }

  async nearby(req: ProxyRequest) {
    const kind = req.query.kind ?? "";
    const categories = NEARBY_CATEGORIES[kind];
    if (!categories) throw new HttpError(400, "bad kind");
    // About 110 m: enough to pick the right pump ahead, and cacheable.
    const lat = Math.round(num(req.query.lat, "lat", -90, 90) * 1e3) / 1e3;
    const lng = Math.round(num(req.query.lng, "lng", -180, 180) * 1e3) / 1e3;
    return this.cached(
      this.searchCache,
      `n:${kind}:${lat}:${lng}`,
      async () => {
        const j = (await this.getJson(
          this.geoapify("/v2/places", {
            categories,
            filter: `circle:${lng},${lat},8000`,
            bias: `proximity:${lng},${lat}`,
            limit: "20",
            lang: "en",
          }),
        )) as { features?: { properties?: GeoapifyResult }[] };
        return {
          results: places(
            (j.features ?? []).map((f) => f.properties ?? {}),
          ),
        };
      },
    );
  }

  async route(body: unknown) {
    if (!body || typeof body !== "object") throw new HttpError(400, "no body");
    const b = body as Record<string, unknown>;
    const from = point(b.from, "from");
    const to = point(b.to, "to");
    const viaRaw = Array.isArray(b.via) ? b.via : [];
    if (viaRaw.length > 3) throw new HttpError(400, "too many stops");
    const via = viaRaw.map((v, i) => point(v, `via${i}`));
    const heading =
      b.heading === undefined || b.heading === null
        ? undefined
        : num(b.heading, "heading", 0, 360);
    const costing = PROFILES[String(b.profile ?? "motorcycle")];
    if (!costing) throw new HttpError(400, "bad profile");
    const wanted = (Array.isArray(b.styles) ? b.styles : ["fastest"]).filter(
      (s): s is Style => (STYLES as readonly string[]).includes(String(s)),
    );
    if (wanted.length === 0) throw new HttpError(400, "bad styles");

    const req = { from, to, via, heading, costing };
    const key = `rt:${JSON.stringify(req)}:${wanted.join(",")}`;
    return this.cached(this.routeCache, key, async () => {
      const results = await Promise.all(
        wanted.map(async (s) => [s, await this.oneRoute(req, s)] as const),
      );
      const routes: Record<string, unknown> = {};
      for (const [s, r] of results) if (r) routes[s] = r;
      if (Object.keys(routes).length === 0) {
        throw new HttpError(404, "no route");
      }
      return { routes };
    });
  }

  private valhalla(path: string): string {
    const base = this.cfg.valhallaUrl.replace(/\/+$/, "");
    const u = new URL(`${base}/${path}${this.cfg.valhallaSuffix ?? "/v1"}`);
    if (this.cfg.valhallaKey) u.searchParams.set("api_key", this.cfg.valhallaKey);
    return u.toString();
  }

  private async oneRoute(
    req: Parameters<typeof routeRequest>[0],
    style: Style,
  ): Promise<{ trip: unknown; speedLimits: [number, number, number][] } | null> {
    let j: { trip?: { legs?: { shape?: string }[] } };
    try {
      j = (await this.getJson(this.valhalla("route"), {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(routeRequest(req, style)),
      })) as typeof j;
    } catch (e) {
      // One style failing (e.g. no curvy road nearby) shouldn't drop the
      // others; "no route" for all is reported by the caller.
      if (e instanceof HttpError && e.status === 422) return null;
      throw e;
    }
    if (!j.trip) return null;
    return { trip: j.trip, speedLimits: await this.speedLimits(j.trip, req.costing) };
  }

  /** Best effort: a route without speed limits is still a route. */
  private async speedLimits(
    trip: { legs?: { shape?: string }[] },
    costing: string,
  ): Promise<[number, number, number][]> {
    try {
      const shape = mergedShape(trip);
      if (shape.length < 2) return [];
      const j = (await this.getJson(this.valhalla("trace_attributes"), {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          encoded_polyline: encodePolyline(shape),
          shape_match: "edge_walk",
          costing,
          filters: {
            attributes: [
              "edge.speed_limit",
              "edge.begin_shape_index",
              "edge.end_shape_index",
            ],
            action: "include",
          },
        }),
      })) as { edges?: TraceEdge[] };
      return speedLimitSpans(j.edges ?? []);
    } catch {
      return [];
    }
  }
}

function places(rs: GeoapifyResult[]): PlaceOut[] {
  const out: PlaceOut[] = [];
  for (const r of rs) {
    const p = placeFromGeoapify(r);
    if (p && p.name) out.push(p);
  }
  return out;
}

function ok(body: unknown): ProxyResponse {
  return { status: 200, body };
}
