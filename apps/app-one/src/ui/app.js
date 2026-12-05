/* App One dashboard: probes this container's own endpoints and renders them.
   No framework and no build step - the file is served straight from src/ui. */

(() => {
  "use strict";

  const ENDPOINTS = [
    { path: "/app-one", note: "ALB default action" },
    { path: "/app-one/health", note: "ALB + Docker health check" },
    { path: "/app-one/ui", note: "this page" },
    { path: "/health", note: "container root" },
    { path: "/info", note: "metadata" }
  ];

  const REFRESH_MS = 20000;

  const pill = document.getElementById("status-pill");
  const updated = document.getElementById("updated");
  const button = document.getElementById("refresh");
  const tbody = document.getElementById("endpoint-rows");
  const summary = document.getElementById("summary");

  function setPill(text, state) {
    pill.textContent = text;
    pill.className = `pill pill--${state}`;
  }

  function setField(field, value) {
    const node = summary.querySelector(`[data-field="${field}"]`);
    if (node) {
      node.textContent = value === undefined || value === null || value === "" ? "—" : value;
    }
  }

  async function probe(path) {
    const started = performance.now();
    try {
      const response = await fetch(path, {
        cache: "no-store",
        headers: { Accept: "application/json" }
      });
      const text = await response.text();
      return {
        ok: response.ok,
        status: response.status,
        ms: Math.round(performance.now() - started),
        body: text
      };
    } catch (error) {
      return {
        ok: false,
        status: 0,
        ms: Math.round(performance.now() - started),
        body: String(error)
      };
    }
  }

  function summarize(result, path) {
    if (path === "/app-one/ui") {
      return result.ok ? "HTML page served" : "not served";
    }
    const text = result.body.replace(/\s+/g, " ").trim();
    return text.length > 110 ? `${text.slice(0, 107)}…` : text;
  }

  function renderRow(path, note, result) {
    const row = document.createElement("tr");

    const request = document.createElement("td");
    const code = document.createElement("code");
    code.textContent = path;
    request.append(code);
    const hint = document.createElement("div");
    hint.className = "muted";
    hint.textContent = note;
    request.append(hint);

    const status = document.createElement("td");
    status.textContent = result.status === 0 ? "no response" : String(result.status);
    status.className = result.ok ? "status--ok" : "status--bad";

    const latency = document.createElement("td");
    latency.textContent = `${result.ms} ms`;

    const body = document.createElement("td");
    body.textContent = summarize(result, path);

    row.append(request, status, latency, body);
    return row;
  }

  async function refresh() {
    button.disabled = true;
    setPill("checking…", "pending");

    const results = await Promise.all(ENDPOINTS.map((endpoint) => probe(endpoint.path)));

    tbody.replaceChildren(
      ...ENDPOINTS.map((endpoint, index) => renderRow(endpoint.path, endpoint.note, results[index]))
    );

    const health = results[0];
    setPill(health.ok ? "healthy" : "unhealthy", health.ok ? "ok" : "bad");

    if (health.ok) {
      try {
        const info = await (await fetch("/info", { cache: "no-store" })).json();
        setField("application", info.application);
        setField("version", info.version);
        setField("api_version", info.api_version);
        setField("environment", info.environment);
        setField("started_at", info.started_at);
      } catch (error) {
        setField("application", "unavailable");
      }
    }

    updated.textContent = new Date().toLocaleTimeString();
    button.disabled = false;
  }

  button.addEventListener("click", refresh);
  refresh();
  setInterval(refresh, REFRESH_MS);
})();
