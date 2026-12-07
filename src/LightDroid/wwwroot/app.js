const state = { devices: [], toolchain: null, health: null, pendingDeviceIds: new Set(), refreshing: false };
const $ = (selector) => document.querySelector(selector);

async function api(path, options = {}, timeoutMs = 15000) {
  const signal = options.signal || (typeof AbortSignal !== "undefined" && AbortSignal.timeout ? AbortSignal.timeout(timeoutMs) : undefined);
  const response = await fetch(path, {
    ...options,
    signal,
    headers: { "Content-Type": "application/json", ...(options.headers || {}) }
  });
  if (!response.ok) {
    let message = `${response.status} ${response.statusText}`;
    try {
      const problem = await response.json();
      message = problem.detail || problem.message || message;
    } catch { /* keep HTTP status */ }
    throw new Error(message);
  }
  const type = response.headers.get("content-type") || "";
  return type.includes("application/json") ? response.json() : response;
}

async function refresh() {
  if (state.refreshing) return;
  state.refreshing = true;
  try {
    [state.devices, state.toolchain, state.health] = await Promise.all([
      api("/api/devices", {}, 8000),
      api("/api/toolchain", {}, 15000),
      api("/api/health", {}, 8000)
    ]);
    render();
  } catch (error) {
    toast(error.message, true);
    $("#health-pill").textContent = "管理画面に接続できません";
    $("#health-pill").classList.remove("ok");
  } finally {
    state.refreshing = false;
  }
}

function render() {
  if (!state.health || !state.toolchain) return;
  const running = state.devices.filter((d) => ["Running", "Starting", "Recovering"].includes(d.status)).length;
  const queued = state.devices.filter((d) => d.status === "Queued").length;
  $("#metric-total").textContent = state.devices.length;
  $("#metric-running").textContent = running;
  $("#metric-queued").textContent = queued;
  $("#metric-memory").textContent = formatBytes(state.health.availablePhysicalBytes);
  $("#health-pill").textContent = state.health.status === "degraded" ? "管理画面（状態ファイル復旧中）" : "管理画面・ヘルス正常";
  $("#health-pill").classList.toggle("ok", state.health.status !== "degraded");

  const banner = $("#toolchain-banner");
  const ready = state.toolchain.ready;
  const sdkReady = state.toolchain.sdkReady;
  banner.hidden = ready;
  banner.textContent = ready ? "" : `Android実行環境が未準備です。起動・自動操作は実行できません。\n${state.toolchain.blockers.join("\n")}`;
  $("#create-button").disabled = !sdkReady;
  $("#automation-button").disabled = !ready;
  $("#start-all-gui").disabled = !ready || state.devices.length === 0;
  $("#start-all-headless").disabled = !ready || state.devices.length === 0;
  $("#tile-windows").disabled = !state.devices.some((device) => device.status === "Running" && device.requestedMode === "Gui");
  $("#stop-all").disabled = state.devices.length === 0 || !state.devices.some((device) => device.status !== "Stopped");

  const grid = $("#device-grid");
  grid.querySelectorAll("img.screenshot").forEach((img) => {
    if (img.src && img.src.startsWith("blob:")) URL.revokeObjectURL(img.src);
  });
  grid.replaceChildren();
  $("#empty-state").hidden = state.devices.length > 0;
  for (const device of state.devices) grid.append(renderDevice(device, ready));
}

function renderDevice(device, toolchainReady) {
  const card = $("#device-card-template").content.firstElementChild.cloneNode(true);
  card.dataset.id = device.id;
  card.querySelector("h3").textContent = device.displayName;
  card.querySelector(".device-id").textContent = device.id;
  card.querySelector(".kind-badge").textContent = device.kind === "Persistent" ? "永続" : "使い捨て";
  const status = card.querySelector(".status-badge");
  status.textContent = statusLabel(device.status);
  status.classList.add(device.status.toLowerCase());
  card.querySelector(".serial").textContent = device.serial || "—";
  card.querySelector(".memory").textContent = device.effectiveMemoryMb !== device.memoryMb
    ? `${device.effectiveMemoryMb} MB (要求 ${device.memoryMb})`
    : `${device.effectiveMemoryMb} MB`;
  card.querySelector(".groups").textContent = device.groups.length ? device.groups.join(", ") : "—";
  const error = card.querySelector(".device-error");
  error.hidden = !device.lastError;
  error.textContent = device.lastError || "";

  const pending = state.pendingDeviceIds.has(device.id);
  const active = ["Running", "Starting", "Recovering", "Stopping"].includes(device.status);
  card.querySelector('[data-action="start-gui"]').disabled = pending || !toolchainReady || active;
  card.querySelector('[data-action="start-headless"]').disabled = pending || !toolchainReady || active;
  card.querySelector('[data-action="stop"]').disabled = pending || (!active && device.status !== "Queued" && device.status !== "Failed");
  card.querySelector('[data-action="recover"]').disabled = pending || !toolchainReady || device.status === "Recovering" || device.status === "Stopping";
  card.querySelector('[data-action="screenshot"]').disabled = pending || device.status !== "Running";
  card.querySelector('[data-action="ocr"]').disabled = pending || device.status !== "Running";
  card.querySelectorAll("button[data-action]").forEach((button) => {
    button.addEventListener("click", () => deviceAction(device, button.dataset.action, card));
  });
  return card;
}

async function deviceAction(device, action, card) {
  if (action === "ocr") {
    const output = card.querySelector(".ocr-result");
    output.hidden = false;
    output.textContent = "OCR実行中…";
    try {
      const results = await api("/api/ocr", {
        method: "POST",
        body: JSON.stringify({ target: { deviceIds: [device.id] }, timeoutSeconds: 30 })
      }, 40000);
      const result = results[0];
      output.textContent = result.outcome === "success" ? result.text || "（文字は検出されませんでした）" : `${result.outcome}: ${result.error}`;
    } catch (error) {
      output.textContent = `失敗: ${error.message}`;
    }
    return;
  }

  if (action === "screenshot") {
    try {
      const response = await api(`/api/devices/${device.id}/screenshot`, {}, 15000);
      const image = card.querySelector(".screenshot");
      if (image.src && image.src.startsWith("blob:")) URL.revokeObjectURL(image.src);
      image.src = URL.createObjectURL(await response.blob());
      image.hidden = false;
    } catch (error) {
      toast(error.message, true);
    }
    return;
  }

  if (state.pendingDeviceIds.has(device.id)) return;
  state.pendingDeviceIds.add(device.id);
  const buttons = card.querySelectorAll("button");
  buttons.forEach((button) => button.disabled = true);
  try {
    const operations = {
      "start-gui": ["start", { mode: "Gui", queueIfInsufficientMemory: true }, 400000],
      "start-headless": ["start", { mode: "Headless", queueIfInsufficientMemory: true }, 400000],
      "stop": ["stop", {}, 60000],
      "recover": ["recover", {}, 240000]
    };
    const [endpoint, body, timeoutMs] = operations[action];
    const result = await api(`/api/devices/${device.id}/${endpoint}`, { method: "POST", body: JSON.stringify(body) }, timeoutMs);
    toast(result.message, !result.success);
    if (action === "start-gui" && result.success) {
      try {
        await api("/api/windows/tile", { method: "POST", body: "{}" }, 15000);
      } catch (tileError) {
        console.warn("Window tiling failed:", tileError);
      }
    }
    await refresh();
  } catch (error) {
    toast(error.message, true);
  } finally {
    state.pendingDeviceIds.delete(device.id);
    render();
  }
}

$("#create-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const formElement = event.currentTarget;
  const form = new FormData(formElement);
  const body = {
    displayName: form.get("displayName"),
    kind: form.get("kind"),
    memoryMb: Number(form.get("memoryMb")),
    groups: String(form.get("groups") || "").split(",").map((s) => s.trim()).filter(Boolean)
  };
  $("#create-button").disabled = true;
  try {
    const result = await api("/api/devices", { method: "POST", body: JSON.stringify(body) }, 330000);
    const token = $("#token-result");
    token.hidden = false;
    token.textContent = `Agent token（この端末専用・再表示なし）: ${result.agentToken}`;
    formElement.reset();
    toast("独立AVDを作成しました。");
    await refresh();
  } catch (error) {
    toast(error.message, true);
  } finally {
    $("#create-button").disabled = !state.toolchain?.sdkReady;
  }
});

$("#automation-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const output = $("#automation-result");
  output.textContent = "実行中…";
  try {
    const form = new FormData(event.currentTarget);
    const targetType = form.get("targetType");
    const targetValue = String(form.get("targetValue") || "").trim();
    const value = String(form.get("actionValue") || "");
    const target = targetType === "all"
      ? { all: true }
      : targetType === "group"
        ? { group: targetValue }
        : { deviceIds: targetValue.split(",").map((s) => s.trim()).filter(Boolean) };
    const kind = form.get("actionKind");
    const timeoutSeconds = Number(form.get("timeoutSeconds")) || 30;
    const action = { kind, timeoutSeconds };
    if (kind === "tap") [action.x, action.y] = parseNumbers(value, 2);
    if (kind === "swipe") [action.x, action.y, action.x2, action.y2] = parseNumbers(value, 4);
    if (["keyevent", "text"].includes(kind)) action.value = value;
    const result = await api("/api/automation", { method: "POST", body: JSON.stringify({ target, action }) }, (timeoutSeconds + 15) * 1000);
    output.textContent = JSON.stringify(result, null, 2);
  } catch (error) {
    output.textContent = `失敗: ${error.message}`;
  }
});

$("#refresh-button").addEventListener("click", refresh);
$("#start-all-gui").addEventListener("click", () => fleetAction("start", { target: { all: true }, mode: "Gui", queueIfInsufficientMemory: true }));
$("#start-all-headless").addEventListener("click", () => fleetAction("start", { target: { all: true }, mode: "Headless", queueIfInsufficientMemory: true }));
$("#tile-windows").addEventListener("click", async () => {
  try {
    const results = await api("/api/windows/tile", { method: "POST", body: "{}" }, 15000);
    const succeeded = results.filter((item) => item.success).length;
    toast(`${results.length}台中 ${succeeded}台のウィンドウを整列しました。`, succeeded !== results.length);
  } catch (error) {
    toast(error.message, true);
  }
});
$("#stop-all").addEventListener("click", () => fleetAction("stop", { target: { all: true } }));

async function fleetAction(endpoint, body) {
  try {
    const timeoutMs = endpoint === "start" ? 400000 : 60000;
    const results = await api(`/api/fleet/${endpoint}`, { method: "POST", body: JSON.stringify(body) }, timeoutMs);
    const succeeded = results.filter((item) => item.success).length;
    toast(`${results.length}台中 ${succeeded}台の要求が成功しました。`, succeeded !== results.length);
    if (endpoint === "start" && body.mode === "Gui") {
      try {
        await api("/api/windows/tile", { method: "POST", body: "{}" }, 15000);
      } catch (tileError) {
        console.warn("Window tiling failed:", tileError);
      }
    }
    await refresh();
  } catch (error) {
    toast(error.message, true);
  }
}

function parseNumbers(value, count) {
  const parts = value.split(",").map((item) => item.trim());
  if (parts.length !== count || parts.some((item) => item.length === 0)) {
    throw new Error(`${count}個の整数をカンマ区切りで入力してください。`);
  }
  const values = parts.map((item) => Number(item));
  if (values.some((item) => !Number.isInteger(item) || item < 0 || item > 100000)) {
    throw new Error(`${count}個の0〜100000の整数をカンマ区切りで入力してください。`);
  }
  return values;
}

function formatBytes(value) {
  if (!Number.isFinite(value)) return "—";
  return `${(value / 1024 / 1024 / 1024).toFixed(1)} GB`;
}

function statusLabel(status) {
  return ({ Stopped: "停止", Queued: "待機列", Starting: "起動中", Running: "稼働中", Stopping: "停止中", Unhealthy: "異常", Recovering: "復旧中", Failed: "失敗" })[status] || status;
}

let toastTimer;
function toast(message, error = false) {
  const element = $("#toast");
  element.textContent = message;
  element.classList.toggle("error", error);
  element.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => element.classList.remove("show"), 5000);
}

async function pollLoop() {
  await refresh();
  setTimeout(pollLoop, 5000);
}

pollLoop();
