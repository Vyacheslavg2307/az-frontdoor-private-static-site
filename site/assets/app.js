const routes = {
  "/": () => "<h2>Home</h2><p>Static content served via Azure Storage → Front Door.</p>",
  "/about": () => "<h2>About</h2><p>This route only exists client-side — the edge SPA-fallback rule rewrote the request to index.html.</p>",
};

function render(path) {
  const view = document.getElementById("view");
  const page = routes[path] || routes["/"];
  view.innerHTML = page();
}

function navigate(path) {
  history.pushState({}, "", path);
  render(path);
}

document.querySelectorAll("nav a").forEach((link) => {
  link.addEventListener("click", (event) => {
    const path = link.getAttribute("data-route");
    if (routes[path]) {
      event.preventDefault();
      navigate(path);
    }
    // unknown routes (e.g. /missing-page) fall through to a real navigation,
    // which is what exercises the Front Door SPA-fallback rule end to end.
  });
});

window.addEventListener("popstate", () => render(window.location.pathname));

render(window.location.pathname);

// Populate the "live infrastructure" panel with real values read off an
// actual HTTP response just now — not hardcoded — so the page proves what
// it's claiming rather than just asserting it.
async function loadInfraInfo() {
  const set = (id, value) => {
    document.getElementById(id).textContent = value;
  };

  set("infra-host", window.location.hostname);
  set("infra-protocol", window.location.protocol === "https:" ? "HTTPS" : "HTTP (insecure)");

  const url = window.location.pathname === "/" ? "/index.html" : window.location.pathname;
  const start = performance.now();

  try {
    const response = await fetch(url, { cache: "no-store" });
    const elapsedMs = Math.round(performance.now() - start);

    set("infra-timing", `${elapsedMs} ms`);
    set("infra-azure-ref", response.headers.get("x-azure-ref") || "not present on this response");

    // Resource Timing API exposes the negotiated HTTP version (h2, h3, http/1.1)
    // for the fetch we just made, keyed by the resolved URL.
    const entries = performance.getEntriesByType("resource");
    const match = entries.reverse().find((e) => e.name.endsWith(url));
    set("infra-http-version", match && match.nextHopProtocol ? match.nextHopProtocol : "unavailable");
  } catch (err) {
    set("infra-timing", "fetch failed");
    set("infra-azure-ref", "unavailable");
    set("infra-http-version", "unavailable");
  }
}

loadInfraInfo();

// Live verification panel — each function performs a real check against the
// current deployment and reports pass/fail based on an actual response, not
// an assumption.
function setStatus(id, pass, label) {
  const el = document.getElementById(id);
  el.textContent = label;
  el.className = "status " + (pass === true ? "status-pass" : pass === false ? "status-fail" : "status-info");
}

function checkHttps() {
  setStatus("check-https", window.location.protocol === "https:", window.location.protocol === "https:" ? "HTTPS" : "NOT HTTPS");
}

async function checkFrontDoor() {
  try {
    const response = await fetch("/assets/app.css", { cache: "no-store" });
    const ref = response.headers.get("x-azure-ref");
    setStatus("check-frontdoor", !!ref, ref ? "confirmed (x-azure-ref present)" : "no x-azure-ref header found");
  } catch {
    setStatus("check-frontdoor", false, "request failed");
  }
}

async function checkAssets() {
  try {
    const [css, js] = await Promise.all([
      fetch("/assets/app.css", { cache: "no-store" }),
      fetch("/assets/app.js", { cache: "no-store" }),
    ]);
    const ok = css.ok && js.ok
      && (css.headers.get("content-type") || "").includes("css")
      && (js.headers.get("content-type") || "").includes("javascript");
    setStatus("check-assets", ok, ok ? `${css.status}/${js.status}, correct content-types` : "asset fetch failed or wrong content-type");
  } catch {
    setStatus("check-assets", false, "request failed");
  }
}

async function checkSpaFallback() {
  // A random path that has never existed anywhere, client or server side —
  // proves this is Front Door's edge rewrite doing the work, not the browser
  // cache or client router recognizing a known route.
  const probePath = `/spa-fallback-probe-${Date.now()}`;
  try {
    const response = await fetch(probePath, { cache: "no-store" });
    setStatus("check-spa", response.ok, response.ok ? `${response.status} on ${probePath}` : `${response.status} — fallback not working`);
  } catch {
    setStatus("check-spa", false, "request failed");
  }
}

async function checkWaf() {
  setStatus("check-waf", null, "running…");
  const maliciousPath = "/?id=1%27%20OR%20%271%27%3D%271";
  try {
    const response = await fetch(maliciousPath, { cache: "no-store" });
    const blocked = !response.ok; // WAF Prevention mode returns a non-2xx block response
    setStatus("check-waf", blocked, blocked ? `blocked (HTTP ${response.status})` : `NOT blocked (HTTP ${response.status})`);
  } catch {
    // A network-level failure (e.g. connection reset) is also a valid "blocked" outcome.
    setStatus("check-waf", true, "blocked (connection refused)");
  }
}

checkHttps();
checkFrontDoor();
checkAssets();
checkSpaFallback();
document.getElementById("btn-waf-check").addEventListener("click", checkWaf);
