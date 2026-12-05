/* App Two console: probes the app and its PostgreSQL dependency.

   Every path is prefixed with /app-two so requests cannot fall through to App
   One, which owns the ALB's default action. A 503 from /app-two/db-health is a
   real answer, not a failure of this page. */

(() => {
  "use strict";

  const ENDPOINTS = [
    { path: "/app-two", note: "listener rule priority 20" },
    { path: "/app-two/health", note: "target group health check" },
    { path: "/app-two/info", note: "metadata, no secrets" },
    { path: "/app-two/db-health", note: "live SELECT version()" }
  ];

  const REFRESH_MS = 20000;

  const pill = document.getElementById("status-pill");
  const updated = document.getElementById("updated");
  const refreshButton = document.getElementById("refresh");
  const dbButton = document.getElementById("check-db");
  const tbody = document.getElementById("endpoint-rows");
  const summary = document.getElementById("summary");
  const dbStatus = document.getElementById("db-status");
  const dbVersion = document.getElementById("db-version");
  const dbConfig = document.getElementById("db-config");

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
      let body = null;
      try {
        body = JSON.parse(text);
      } catch (error) {
        body = null;
      }
      return {
        ok: response.ok,
        status: response.status,
        ms: Math.round(performance.now() - started),
        text,
        body
      };
    } catch (error) {
      return { ok: false, status: 0, ms: Math.round(performance.now() - started), text: String(error), body: null };
    }
  }

  function summarize(result) {
    const text = result.text.replace(/\s+/g, " ").trim();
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
    body.textContent = summarize(result);

    row.append(request, status, latency, body);
    return row;
  }

  function renderDatabase(result) {
    const body = result.body || {};
    dbStatus.className = "";

    if (body.status === "healthy") {
      dbStatus.textContent = "connected";
      dbStatus.classList.add("is-ok");
      dbVersion.textContent = body.version || "reported";
    } else if (body.status === "degraded") {
      dbStatus.textContent = "degraded";
      dbStatus.classList.add("is-warn");
      dbVersion.textContent = "not queried";
    } else {
      dbStatus.textContent = "unhealthy";
      dbStatus.classList.add("is-bad");
      dbVersion.textContent = "unreachable";
    }

    dbConfig.textContent = body.status === "degraded" ? "missing" : "present";
  }

  async function refresh() {
    refreshButton.disabled = true;
    dbButton.disabled = true;
    setPill("checking…", "pending");

    const results = await Promise.all(ENDPOINTS.map((endpoint) => probe(endpoint.path)));

    tbody.replaceChildren(
      ...ENDPOINTS.map((endpoint, index) => renderRow(endpoint.path, endpoint.note, results[index]))
    );

    const health = results[1];
    setPill(health.ok ? "healthy" : "unhealthy", health.ok ? "ok" : "bad");

    const info = results[2].body;
    if (info) {
      setField("application", info.application);
      setField("version", info.version);
      setField("environment", info.environment);
      setField("started_at", info.started_at);
      dbConfig.textContent = info.database_configured ? "present" : "missing";
    }

    renderDatabase(results[3]);

    updated.textContent = new Date().toLocaleTimeString();
    refreshButton.disabled = false;
    dbButton.disabled = false;
  }

  async function checkDatabase() {
    dbButton.disabled = true;
    dbStatus.textContent = "querying…";
    dbStatus.className = "";
    const result = await probe("/app-two/db-health");
    renderDatabase(result);
    updated.textContent = new Date().toLocaleTimeString();
    dbButton.disabled = false;
  }

  refreshButton.addEventListener("click", refresh);
  dbButton.addEventListener("click", checkDatabase);
  refresh();
  setInterval(refresh, REFRESH_MS);
})();
