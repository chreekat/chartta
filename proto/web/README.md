# chartta: web / PWA prototype

Plain HTML, CSS and JavaScript, no framework, served by Vite for live reload.
The phone runs it in Chrome; "Add to Home screen" gives it an icon and a
standalone window. Nothing is installed on the laptop beyond Node, and nothing
on the phone beyond a browser.

## Phone setup (once)

Nothing. The phone needs to reach the laptop over the network: same Wi-Fi, or
Tailscale on both.

## Dev loop

    direnv allow          # or: nix develop
    npm install           # once, and after package.json changes
    npm run dev

Vite prints a `Network:` URL. Open it on the phone, in Chrome. Edit `main.js`,
`style.css` or `index.html`; the page on the phone updates on save (CSS is hot
swapped, JS and HTML trigger a reload).

When the phone is not on the same Wi-Fi, open the Tailscale URL instead:
`http://100.68.0.118:5173/`.

### Install on the home screen

Chrome menu, "Add to Home screen". Over plain HTTP this makes a shortcut, not an
installed PWA: no offline, no standalone window. For the real thing the page
must be served over HTTPS. The low-effort way with Tailscale:

    tailscale serve --bg 5173

which proxies `https://kuusi.<tailnet>.ts.net/` to the dev server with a valid
certificate. Not tried yet.

## Beyond the browser

- **Offline**: a service worker caching the app shell and map tiles. Essential
  for a wilderness app, and purely web-side work (`vite-plugin-pwa`).
- **Real APK**: Capacitor wraps this same code in a WebView with access to
  native APIs (GPS, files, background location). That reintroduces the Android
  SDK and Gradle for the final build, but the daily loop stays the one above.
- **Hard limits**: background GPS tracking and reliable offline storage of
  large tile sets are where PWAs on Android get awkward. Foreground GPS via the
  Geolocation API works fine (over HTTPS).

## Rough edges

- HTTPS is required for installability and for the Geolocation API, so the
  Tailscale (or mkcert) step becomes mandatory as soon as the app does anything
  real.
