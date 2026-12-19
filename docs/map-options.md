# RideDeck: in-app map options

Dec 19, 2026. Research for the SDD redraft. Prices and limits checked on the providers' own pages today.

## Verdict

Yes, build the map into the app. The parts are mature and free to start with:

- **Map:** MapLibre Native through the `maplibre_gl` Flutter plugin, with free OpenStreetMap vector tiles from OpenFreeMap. The same map later shows group riders, replays and stops.
- **Search with suggestions:** a geocoding service behind our own interface, starting with Geoapify (OpenStreetMap data) and self-hosted Photon later. Ola Maps has better Indian addresses but its terms bar mixing its data with other datasets or building other products on it, so it can be display-only and never feed stored data or insights.
- **Routing:** Valhalla, because it has `motorcycle` and `motor_scooter` profiles. Start on a hosted free tier, self-host later.
- **Turn-by-turn:** possible with Ferrostar (open source, built for MapLibre and Valhalla), but its Flutter plugin is very young. This is the main decision.

The one thing open data can't match is **live traffic**. No open router has it, so Google Maps stays as an optional "open in Google Maps" button.

## 1. Map rendering

| Option | Fits Flutter? | Status | Licence | Verdict |
| --- | --- | --- | --- | --- |
| MapLibre Native via `maplibre_gl` | Yes, official plugin (Android, iOS, web) | v0.27, verified publisher maplibre.org, offline regions on Android and iOS | BSD | **Pick** |
| `flutter_map` (pure Dart) | Yes | Active, simpler, raster-first; vector tiles via plugins | BSD | Fallback if MapLibre's platform view causes trouble |
| osmdroid | No, Android-only Java view | **Archived Nov 2024**, last release 6.1.20 | Apache 2.0 | Rule out |
| Organic Maps code | No, large C++ engine tied to its own app | Active, governance disputes, CoMaps fork | Code Apache 2.0; map data files non-free since Aug 2025 | Can reuse ideas or small pieces, not embed |
| OsmAnd code | No, Android Java app | Active | GPLv3 with exception; **Play Store release needs OsmAnd's written permission**; graphics CC BY-NC-ND | Rule out |
| Google Maps SDK (current SDD) | Yes | Mature | Proprietary, paid beyond free tier | Drop: closed, and can't be paired with Google routing without Google's paid Navigation SDK |

**Tiles:** OpenFreeMap has no API key, no request limits, and allows commercial use. Offline downloads are allowed up to 3,000 tiles or 50 MB per download, with a unique User-Agent. Self-hosting is possible later (weekly planet PMTiles). Never use tile.openstreetmap.org in an app.

## 2. Address search with suggestions

| Option | Autocomplete? | Free use | Licence / hosting | Notes |
| --- | --- | --- | --- | --- |
| Nominatim (public OSM server) | **Forbidden** for autocomplete | 1 request per second for the whole app | GPL server, self-host possible | Only for one-off reverse geocoding (stop names), through a cache |
| Photon (komoot) | Yes, built for it | Public server only for "very occasional" use | Apache 2.0; planet needs ~95 GB SSD and 64 GB RAM, country extracts smaller | Best open autocomplete; self-host an India extract later |
| Pelias | Yes | Hosted via Geocode.earth (paid) | MIT; heavy to self-host (Elasticsearch, several importers) | Too much to run for a small team |
| Geoapify (hosted) | Yes | 3,000 credits a day free, **commercial use allowed**, 5 req/s | Proprietary service on OSM data | **Start here** |
| Stadia Maps (hosted) | Yes, 1 credit per v2 request | 200,000 credits a month, **non-commercial only**; $20/month for 1M | Proprietary on open stack | Good once paying |
| Ola Maps (India) | Yes | 100,000 calls a month free, then about ₹0.056 per suggestion | Proprietary; terms bar mixing with other datasets and building other products | Display-only fallback; not for stored or resold data |

Suggestions fire as the rider types, so debounce (300 ms, 3+ characters) and bias results to the rider's location. Saved places and recent searches work offline.

## 3. Routing and turn-by-turn

| Option | Two-wheeler profile | Free use | Licence / hosting | Notes |
| --- | --- | --- | --- | --- |
| OSRM | No (car, bike, foot) | Demo server 1 req/s, no heavy use | BSD-2; fast, profiles fixed at build time | Car only; fine as fallback |
| GraphHopper | Motorcycle on paid plans | 500 credits a day, **non-commercial**; €69/month | Apache 2.0 engine | OK, but pricier |
| Valhalla | **Yes: `motorcycle` and `motor_scooter`**, with avoid-highways and hill options | Hosted via Stadia or Geoapify; FOSSGIS public server for light use | MIT; India extract fits a small server; can also run on the phone for offline routing | **Pick** |
| Ferrostar (navigation layer) | Uses Valhalla or any OSRM-format router | Free | BSD-3; Flutter plugin `ferrostar_flutter` is v0.1.4, unverified, not yet road-tested | Path to full turn-by-turn |
| Google Maps hand-off | Yes, with live traffic | Free | Closed, leaves our app | Keep as an optional button |

## 4. Rough running costs

- Up to a few hundred riders: **₹0 a month** on free tiers (OpenFreeMap, Geoapify, Ola Maps free allowance).
- Past the free tiers: either a hosted plan (Stadia $20/month, Geoapify $59/month) or self-hosting Valhalla plus Photon for India on one 16 GB server, roughly $20 to $40 a month (estimate, not quoted).
- All calls go through one `MapServices` interface in the app, so the provider can change without touching screens; later a thin backend proxy hides keys and caches.

## 5. Data rights for later insights

OSM data is ODbL: single results can be stored beside our own data; a systematic city-wide collection of OSM places becomes a database we must share under ODbL; reports drawn from it need only OSM credit. Ola Maps and Google Maps restrict storing or combining their results, so they stay out of anything we keep.

## Sources

- maplibre_gl: https://pub.dev/packages/maplibre_gl
- osmdroid status: https://wiki.openstreetmap.org/wiki/Osmdroid
- Organic Maps licence: https://isitreallyfoss.com/projects/organic-maps/
- OsmAnd licence: https://docs.osmand.net/docs/legal/license
- OpenFreeMap terms: https://openfreemap.org
- Nominatim policy: https://operations.osmfoundation.org/policies/nominatim/
- Photon: https://github.com/komoot/photon
- Geoapify pricing: https://geoapify.com/pricing
- Stadia pricing: https://stadiamaps.com/pricing/
- Ola Maps pricing: https://maps.olakrutrim.com/pricing
- Ola Maps terms: https://maps.olakrutrim.com/legal-docs/terms-conditions-2026.pdf
- OSM geocoding guideline: https://osmfoundation.org/wiki/Licence/Community_Guidelines/Geocoding_-_Guideline
- DPDP Rules 2025 summary: https://www.scconline.com/blog/post/2025/12/26/digital-personal-data-protection-rules-2025-key-highlights/
- OSRM demo policy: https://map.project-osrm.org/about.html
- GraphHopper pricing: https://www.graphhopper.com/pricing/
- Valhalla API: https://valhalla.github.io/valhalla/api/turn-by-turn/api-reference
- Ferrostar Flutter: https://pub.dev/packages/ferrostar_flutter
