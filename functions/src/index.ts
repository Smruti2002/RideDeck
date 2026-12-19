// One HTTPS Cloud Function, ridedeckApi, that the app calls for search and
// routing. It holds the provider keys (Secret Manager), so the app ships
// with none. Every call must carry a valid Firebase App Check token.
//
// Endpoints (relative to the function URL):
//   GET  /suggest?q=&lat=&lng=
//   GET  /reverse?lat=&lng=
//   GET  /nearby?kind=fuel|hospital|food&lat=&lng=
//   POST /route  {from, to, via, heading, profile, styles}
//   POST /corridor {shape}  places along a route (Overpass, OpenStreetMap)

import { initializeApp } from "firebase-admin/app";
import { getAppCheck } from "firebase-admin/app-check";
import { defineSecret, defineString } from "firebase-functions/params";
import { onRequest } from "firebase-functions/v2/https";
import { Proxy, hashKey } from "./proxy";

initializeApp();

const GEOAPIFY_KEY = defineSecret("GEOAPIFY_KEY");
const VALHALLA_KEY = defineSecret("VALHALLA_KEY");
const VALHALLA_URL = defineString("VALHALLA_URL", {
  default: "https://api.stadiamaps.com",
  description: "Valhalla server (Stadia Maps, Geoapify or self-hosted)",
});
const OVERPASS_URL = defineString("OVERPASS_URL", {
  default: "https://overpass-api.de/api/interpreter",
  description: "Overpass API for places along a route",
});
const VALHALLA_SUFFIX = defineString("VALHALLA_SUFFIX", {
  default: "/v1",
  description: '"/v1" for Stadia Maps, empty for a plain Valhalla server',
});

let proxy: Proxy | undefined;
function getProxy(): Proxy {
  proxy ??= new Proxy({
    geoapifyKey: GEOAPIFY_KEY.value(),
    valhallaKey: VALHALLA_KEY.value(),
    valhallaUrl: VALHALLA_URL.value(),
    valhallaSuffix: VALHALLA_SUFFIX.value(),
    overpassUrl: OVERPASS_URL.value(),
    fetch: (url, init) => fetch(url, init),
  });
  return proxy;
}

/** Only the local emulator may skip App Check (for emulator tests). */
const skipAppCheck =
  process.env.FUNCTIONS_EMULATOR === "true" &&
  process.env.RIDEDECK_ALLOW_NO_APP_CHECK === "true";

export const ridedeckApi = onRequest(
  {
    region: "asia-south1",
    secrets: [GEOAPIFY_KEY, VALHALLA_KEY],
    // No browser ever calls this; the app is not a web page.
    cors: false,
    memory: "256MiB",
    // The corridor query on a long route can take Overpass a minute.
    timeoutSeconds: 120,
    maxInstances: 5,
    concurrency: 40,
  },
  async (req, res) => {
    res.set("Cache-Control", "no-store");
    const token = req.header("X-Firebase-AppCheck");
    let clientKey: string;
    if (token) {
      try {
        await getAppCheck().verifyToken(token);
      } catch {
        res.status(401).json({ error: "app check failed" });
        return;
      }
      // Rate limits are per install. The App Check token is the only thing
      // tied to the install; it is hashed and kept in memory only.
      clientKey = hashKey(token);
    } else if (skipAppCheck) {
      clientKey = "emulator";
    } else {
      res.status(401).json({ error: "app check required" });
      return;
    }

    const endpoint = req.path.replace(/^\/+|\/+$/g, "");
    const query: Record<string, string | undefined> = {};
    for (const [k, v] of Object.entries(req.query)) {
      if (typeof v === "string") query[k] = v;
    }
    const out = await getProxy().handle({
      method: req.method,
      endpoint,
      query,
      body: req.body,
      clientKey,
    });
    for (const [k, v] of Object.entries(out.headers ?? {})) res.set(k, v);
    res.status(out.status).json(out.body);
  },
);
