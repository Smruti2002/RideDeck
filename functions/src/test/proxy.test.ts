import assert from "node:assert/strict";
import { describe, it } from "node:test";
import {
  FetchLike,
  Proxy,
  ProxyRequest,
  RateLimiter,
  TtlCache,
  corridorPlaces,
  costingOptions,
  osmKind,
  overpassQuery,
  simplifyLine,
  decodePolyline,
  encodePolyline,
  mergedShape,
  roundCoarse,
  routeRequest,
  speedLimitSpans,
} from "../proxy";

type Call = { url: URL; body?: Record<string, unknown>; form?: string };

function fakeFetch(
  respond: (c: Call) => { status?: number; json: unknown },
): { fetch: FetchLike; calls: Call[] } {
  const calls: Call[] = [];
  const fetch: FetchLike = async (url, init) => {
    const c: Call = {
      url: new URL(url),
      body: init?.body?.startsWith("{") ? JSON.parse(init.body) : undefined,
      form: init?.body?.startsWith("data=") ? init.body : undefined,
    };
    calls.push(c);
    const r = respond(c);
    const status = r.status ?? 200;
    return { ok: status < 300, status, json: async () => r.json };
  };
  return { fetch, calls };
}

const shape = encodePolyline([
  [12.97, 77.64],
  [12.975, 77.641],
  [12.98, 77.645],
]);
const trip = {
  legs: [{ shape, maneuvers: [] }],
  summary: { length: 1.2, time: 180 },
};

function proxyWith(respond: Parameters<typeof fakeFetch>[0], now = () => 0) {
  const f = fakeFetch(respond);
  const p = new Proxy({
    geoapifyKey: "GEO",
    valhallaKey: "VAL",
    valhallaUrl: "https://valhalla.example",
    fetch: f.fetch,
    now,
  });
  return { p, calls: f.calls };
}

const req = (
  endpoint: string,
  query: Record<string, string> = {},
  body?: unknown,
): ProxyRequest => ({
  method: body ? "POST" : "GET",
  endpoint,
  query,
  body,
  clientKey: "install-a",
});

describe("privacy", () => {
  it("rounds the suggestion bias to about 1 km", () => {
    assert.equal(roundCoarse(12.97654), 12.98);
    assert.equal(roundCoarse(77.64123), 77.64);
  });

  it("sends only the query, rounded bias and our key to Geoapify", async () => {
    const { p, calls } = proxyWith(() => ({
      json: {
        results: [
          {
            name: "Hennur Cafe",
            address_line2: "Hennur Main Road, Bengaluru",
            lat: 13.03,
            lon: 77.64,
            place_id: "abc",
          },
        ],
      },
    }));
    const r = await p.handle(
      req("suggest", { q: "hennur", lat: "12.976543", lng: "77.641234" }),
    );
    assert.equal(r.status, 200);
    assert.deepEqual(r.body, {
      results: [
        {
          name: "Hennur Cafe",
          detail: "Hennur Main Road, Bengaluru",
          lat: 13.03,
          lng: 77.64,
          id: "abc",
        },
      ],
    });
    const u = calls[0].url;
    assert.equal(u.hostname, "api.geoapify.com");
    assert.equal(u.searchParams.get("bias"), "proximity:77.64,12.98");
    assert.equal(u.searchParams.get("filter"), "countrycode:in");
    assert.equal(u.searchParams.get("apiKey"), "GEO");
    // Nothing about the rider beyond the text and rounded bias.
    assert.deepEqual(
      [...u.searchParams.keys()].sort(),
      ["apiKey", "bias", "filter", "format", "lang", "limit", "text"],
    );
  });
});

describe("suggest", () => {
  it("ignores fewer than 3 characters without calling the provider", async () => {
    const { p, calls } = proxyWith(() => ({ json: {} }));
    const r = await p.handle(req("suggest", { q: "he" }));
    assert.deepEqual(r.body, { results: [] });
    assert.equal(calls.length, 0);
  });

  it("caches popular results", async () => {
    const { p, calls } = proxyWith(() => ({ json: { results: [] } }));
    await p.handle(req("suggest", { q: "Hennur  " }));
    await p.handle(req("suggest", { q: "hennur" }));
    assert.equal(calls.length, 1);
  });

  it("maps provider failure to 502 and never echoes the query", async () => {
    const { p } = proxyWith(() => ({ status: 500, json: {} }));
    const logged: string[] = [];
    const orig = console.error;
    console.error = (m: string) => logged.push(m);
    try {
      const r = await p.handle(req("suggest", { q: "secret home street" }));
      assert.equal(r.status, 502);
    } finally {
      console.error = orig;
    }
    assert.ok(logged.every((l) => !l.includes("secret home street")));
  });

  it("rejects bad coordinates", async () => {
    const { p } = proxyWith(() => ({ json: {} }));
    const r = await p.handle(req("suggest", { q: "abc", lat: "x", lng: "1" }));
    assert.equal(r.status, 400);
  });
});

describe("nearby and reverse", () => {
  it("maps kinds to Geoapify categories", async () => {
    const { p, calls } = proxyWith(() => ({
      json: {
        features: [
          { properties: { name: "Indian Oil", lat: 12.98, lon: 77.63 } },
          { properties: { lat: 12.9, lon: 77.6 } }, // no name: dropped
        ],
      },
    }));
    const r = await p.handle(
      req("nearby", { kind: "fuel", lat: "12.97", lng: "77.64" }),
    );
    assert.equal((r.body as { results: unknown[] }).results.length, 1);
    assert.equal(calls[0].url.searchParams.get("categories"), "service.vehicle.fuel");
    const bad = await p.handle(
      req("nearby", { kind: "casino", lat: "12.97", lng: "77.64" }),
    );
    assert.equal(bad.status, 400);
  });

  it("reverse returns one place", async () => {
    const { p } = proxyWith(() => ({
      json: {
        results: [
          { formatted: "12th Main Road, Bengaluru", lat: 12.97, lon: 77.64 },
          { formatted: "Other", lat: 1, lon: 1 },
        ],
      },
    }));
    const r = await p.handle(req("reverse", { lat: "12.97", lng: "77.64" }));
    assert.deepEqual((r.body as { results: unknown[] }).results.length, 1);
  });
});

describe("rate limit", () => {
  it("limits per install and endpoint", () => {
    let t = 0;
    const l = new RateLimiter({ route: 2 }, 60_000, () => t);
    assert.ok(l.allow("a", "route"));
    assert.ok(l.allow("a", "route"));
    assert.ok(!l.allow("a", "route"));
    assert.ok(l.allow("b", "route"));
    t = 60_000;
    assert.ok(l.allow("a", "route"));
  });

  it("answers 429 with Retry-After", async () => {
    const f = fakeFetch(() => ({ json: { results: [] } }));
    const p = new Proxy(
      { geoapifyKey: "G", valhallaKey: "", valhallaUrl: "https://v.example", fetch: f.fetch },
      { suggest: 1 },
    );
    await p.handle(req("suggest", { q: "abc" }));
    const r = await p.handle(req("suggest", { q: "abd" }));
    assert.equal(r.status, 429);
    assert.equal(r.headers?.["Retry-After"], "30");
  });
});

describe("cache", () => {
  it("expires and evicts the oldest", () => {
    let t = 0;
    const c = new TtlCache<number>(2, 100, () => t);
    c.set("a", 1);
    c.set("b", 2);
    c.get("a");
    c.set("c", 3); // evicts b, the least recently used
    assert.equal(c.get("b"), undefined);
    assert.equal(c.get("a"), 1);
    t = 200;
    assert.equal(c.get("a"), undefined);
  });
});

describe("route styles", () => {
  it("fastest uses defaults", () => {
    assert.deepEqual(costingOptions("motorcycle", "fastest"), {});
  });

  it("fun: curvy, off highways, off unpaved", () => {
    const o = costingOptions("motorcycle", "fun");
    assert.ok(o.use_curvature >= 0.8);
    assert.ok(o.use_highways <= 0.2);
    assert.equal(o.use_trails, 0);
  });

  it("simple: main roads and a turn penalty", () => {
    const o = costingOptions("motorcycle", "simple");
    assert.ok(o.use_highways >= 0.8);
    assert.ok(o.maneuver_penalty > 5); // Valhalla default is 5 s
  });

  it("scooter never gets highway options it can't use", () => {
    const o = costingOptions("motor_scooter", "simple");
    assert.equal(o.use_highways, undefined);
  });

  it("builds the Valhalla request with heading, stops and lanes", () => {
    const r = routeRequest(
      {
        from: { lat: 1, lng: 2 },
        to: { lat: 3, lng: 4 },
        via: [{ lat: 5, lng: 6 }],
        heading: 91.6,
        costing: "motorcycle",
      },
      "fun",
    );
    const locs = r.locations as Record<string, number>[];
    assert.equal(locs.length, 3);
    assert.equal(locs[0].heading, 92);
    assert.equal(locs[1].lat, 5);
    assert.equal(r.turn_lanes, true);
    assert.ok("motorcycle" in (r.costing_options as object));
  });
});

describe("route", () => {
  const body = {
    from: { lat: 12.97, lng: 77.64 },
    to: { lat: 12.98, lng: 77.645 },
    via: [],
    profile: "motorcycle",
    styles: ["fastest", "fun", "simple"],
  };

  it("returns each style with speed limits", async () => {
    const { p, calls } = proxyWith((c) =>
      c.url.pathname.startsWith("/trace_attributes")
        ? {
            json: {
              edges: [
                { speed_limit: 40, begin_shape_index: 0, end_shape_index: 1 },
                { speed_limit: 40, begin_shape_index: 1, end_shape_index: 2 },
              ],
            },
          }
        : { json: { trip } },
    );
    const r = await p.handle(req("route", {}, body));
    assert.equal(r.status, 200);
    const routes = (r.body as { routes: Record<string, { speedLimits: unknown }> })
      .routes;
    assert.deepEqual(Object.keys(routes).sort(), ["fastest", "fun", "simple"]);
    assert.deepEqual(routes.fastest.speedLimits, [[0, 2, 40]]);
    const routeCall = calls.find((c) => c.url.pathname === "/route/v1")!;
    assert.equal(routeCall.url.searchParams.get("api_key"), "VAL");
    assert.equal(routeCall.body?.costing, "motorcycle");
  });

  it("still returns the route when speed limits fail", async () => {
    const { p } = proxyWith((c) =>
      c.url.pathname.startsWith("/trace_attributes")
        ? { status: 500, json: {} }
        : { json: { trip } },
    );
    const r = await p.handle(req("route", {}, { ...body, styles: ["fastest"] }));
    assert.equal(r.status, 200);
  });

  it("drops a style the router can't make, 404 when none", async () => {
    const { p } = proxyWith(() => ({ status: 400, json: {} }));
    const r = await p.handle(req("route", {}, body));
    assert.equal(r.status, 404);
  });

  it("validates input", async () => {
    const { p } = proxyWith(() => ({ json: { trip } }));
    assert.equal(
      (await p.handle(req("route", {}, { ...body, to: { lat: 200, lng: 0 } })))
        .status,
      400,
    );
    assert.equal(
      (await p.handle(req("route", {}, { ...body, profile: "tank" }))).status,
      400,
    );
    assert.equal(
      (
        await p.handle(
          req("route", {}, { ...body, via: [body.to, body.to, body.to, body.to] }),
        )
      ).status,
      400,
    );
    assert.equal((await p.handle(req("route"))).status, 405);
    assert.equal((await p.handle(req("nope"))).status, 404);
  });

  it("uses a plain Valhalla path when configured", async () => {
    const f = fakeFetch(() => ({ json: { trip } }));
    const p = new Proxy({
      geoapifyKey: "",
      valhallaKey: "",
      valhallaUrl: "http://valhalla:8002/",
      valhallaSuffix: "",
      fetch: f.fetch,
    });
    await p.handle(req("route", {}, { ...body, styles: ["fastest"] }));
    assert.equal(f.calls[0].url.toString(), "http://valhalla:8002/route");
  });

  it("search without a key says not set up", async () => {
    const f = fakeFetch(() => ({ json: {} }));
    const p = new Proxy({
      geoapifyKey: "",
      valhallaKey: "",
      valhallaUrl: "http://v",
      fetch: f.fetch,
    });
    assert.equal((await p.handle(req("suggest", { q: "abc" }))).status, 503);
  });
});

describe("shapes and limits", () => {
  it("polyline round trip", () => {
    const pts: [number, number][] = [
      [12.971599, 77.594566],
      [12.9716, 77.6],
      [-33.5, 151.25],
    ];
    assert.deepEqual(decodePolyline(encodePolyline(pts)), pts);
  });

  it("merges legs like the app (later legs drop their first point)", () => {
    const a = encodePolyline([
      [1, 1],
      [1, 2],
    ]);
    const b = encodePolyline([
      [1, 2],
      [1, 3],
      [1, 4],
    ]);
    assert.equal(mergedShape({ legs: [{ shape: a }, { shape: b }] }).length, 4);
  });

  it("joins equal limits and skips unknown ones", () => {
    assert.deepEqual(
      speedLimitSpans([
        { speed_limit: 50, begin_shape_index: 0, end_shape_index: 3 },
        { speed_limit: 50, begin_shape_index: 3, end_shape_index: 5 },
        { speed_limit: 0, begin_shape_index: 5, end_shape_index: 6 },
        { speed_limit: "unlimited", begin_shape_index: 6, end_shape_index: 7 },
        { speed_limit: 80, begin_shape_index: 7, end_shape_index: 9 },
      ]),
      [
        [0, 5, 50],
        [7, 9, 80],
      ],
    );
  });
});

describe("corridor (places along a route)", () => {
  const line = encodePolyline([
    [12.97, 77.64],
    [12.99, 77.65],
    [13.05, 77.66],
  ]);

  it("asks Overpass for every kind within 2 km and keeps only used tags", async () => {
    const { p, calls } = proxyWith(() => ({
      json: {
        elements: [
          {
            type: "node",
            id: 1,
            lat: 12.98,
            lon: 77.645,
            tags: { amenity: "fuel", name: "HP Hennur", brand: "HP", toilets: "yes", "addr:street": "x" },
          },
          {
            type: "way",
            id: 2,
            center: { lat: 13.0, lon: 77.65 },
            bounds: { minlat: 13.0, minlon: 77.65, maxlat: 13.0003, maxlon: 77.6003 + 0.05 },
            tags: { highway: "services", name: "Food plaza" },
          },
          { type: "node", id: 3, lat: 13, lon: 77.6, tags: { amenity: "bench" } },
        ],
      },
    }));
    const r = await p.handle(req("corridor", {}, { shape: line }));
    assert.equal(r.status, 200);
    const places = (r.body as { places: Record<string, unknown>[] }).places;
    assert.equal(places.length, 2);
    assert.deepEqual(places[0], {
      id: "n1",
      kind: "fuel",
      name: "HP Hennur",
      lat: 12.98,
      lng: 77.645,
      tags: { amenity: "fuel", brand: "HP", toilets: "yes" },
    });
    assert.equal(places[1].kind, "services");
    assert.ok((places[1].areaM2 as number) > 0);
    assert.equal(calls.length, 1);
    assert.equal(calls[0].url.host, "overpass-api.de");
    assert.ok(decodeURIComponent(calls[0].form!).includes("around:2000"));
    // A second call for the same route is served from the cache.
    await p.handle(req("corridor", {}, { shape: line }));
    assert.equal(calls.length, 1);
  });

  it("query covers pumps, food, toilets, hospitals, police, mechanics", () => {
    const q = overpassQuery([
      [12.97, 77.64],
      [12.98, 77.65],
    ]);
    for (const k of ["fuel", "toilets", "hospital", "police", "services", "motorcycle_repair", "around:2000,12.97000,77.64000,12.98000,77.65000"]) {
      assert.ok(q.includes(k), k);
    }
  });

  it("maps OSM tags to kinds", () => {
    assert.equal(osmKind({ amenity: "fuel" }), "fuel");
    assert.equal(osmKind({ highway: "rest_area" }), "services");
    assert.equal(osmKind({ amenity: "fast_food" }), "food");
    assert.equal(osmKind({ amenity: "clinic", emergency: "yes" }), "hospital");
    assert.equal(osmKind({ amenity: "clinic" }), null);
    assert.equal(osmKind({ shop: "motorcycle_repair" }), "mechanic");
    assert.equal(corridorPlaces([{ type: "node", id: 9, tags: { amenity: "fuel" } }]).length, 0);
  });

  it("simplifies long routes to at most 150 points", () => {
    const pts: [number, number][] = [];
    for (let i = 0; i < 5000; i++) {
      pts.push([12 + i * 0.001, 77 + Math.sin(i / 30) * 0.01]);
    }
    const s = simplifyLine(pts, 150);
    assert.ok(s.length <= 150 && s.length > 10);
    assert.deepEqual(s[0], pts[0]);
    assert.deepEqual(s[s.length - 1], pts[pts.length - 1]);
  });

  it("rejects a bad shape and GET", async () => {
    const { p } = proxyWith(() => ({ json: {} }));
    assert.equal((await p.handle(req("corridor", {}, { shape: 5 }))).status, 400);
    assert.equal((await p.handle(req("corridor"))).status, 405);
  });

  it("nearby knows police and mechanics", async () => {
    const { p, calls } = proxyWith(() => ({ json: { features: [] } }));
    await p.handle(req("nearby", { kind: "police", lat: "12.9", lng: "77.6" }));
    await p.handle(req("nearby", { kind: "mechanic", lat: "12.9", lng: "77.6" }));
    assert.equal(calls[0].url.searchParams.get("categories"), "service.police");
    assert.equal(calls[1].url.searchParams.get("categories"), "service.vehicle.repair");
  });
});
