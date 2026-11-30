// Arisan web UI — plain JS + ethers v6 (loaded from CDN in index.html).
// Talks to MetaMask and the ArisanFactory / ArisanCircle contracts.
// Aevum has no WebSocket RPC, so state is polled (refresh button + 20s timer).
"use strict";

const $ = (id) => document.getElementById(id);
const logEl = $("log");

function log(msg, cls) {
  const line = document.createElement("div");
  if (cls) line.className = cls;
  line.textContent = `[${new Date().toLocaleTimeString()}] ${msg}`;
  logEl.prepend(line);
}

const STATUS = ["Open", "Active", "Finished", "Cancelled"];
const STATUS_CLASS = ["open", "active", "finished", "cancelled"];

let provider = null;
let signer = null;
let account = null;
let networkKey = "aevum";
let token = null;
let factory = null;
let selectedCircle = null;
let selectedCircleAddr = null;
let refreshTimer = null;

function cfg() {
  return window.ARISAN_CONFIG[networkKey];
}

function fmt(amount) {
  // tUSD8 / MockUSD8 both use 6 decimals.
  return ethers.formatUnits(amount, 6);
}

function parseTusd(value) {
  return ethers.parseUnits(String(value), 6);
}

function short(addr) {
  return addr ? `${addr.slice(0, 6)}…${addr.slice(-4)}` : "—";
}

function explorerLink(addr) {
  const base = cfg().explorerUrl;
  if (!base) return `<code>${addr}</code>`;
  return `<a href="${base}/address/${addr}" target="_blank" rel="noopener">${short(addr)}</a>`;
}

function explorerTxLink(hash) {
  const base = cfg().explorerUrl;
  if (!base) return `<code>${hash}</code>`;
  return `<a href="${base}/tx/${hash}" target="_blank" rel="noopener">${short(hash)}</a>`;
}

async function refreshBalances() {
  if (!token || !account) return;
  try {
    const bal = await token.balanceOf(account);
    $("tusdbalance").textContent = `${fmt(bal)} tUSD8`;
    const native = await provider.getBalance(account);
    $("nativebalance").textContent = `${ethers.formatEther(native)} ${cfg().nativeCurrency.symbol}`;
  } catch (e) {
    log(`Balance refresh failed: ${e.message}`, "err");
  }
}

function readAddresses() {
  const tokenAddr = $("tokenAddr").value.trim();
  const factoryAddr = $("factoryAddr").value.trim();
  if (tokenAddr && ethers.isAddress(tokenAddr)) {
    token = new ethers.Contract(tokenAddr, window.ARISAN_ABI.token, signer ?? provider);
  } else {
    token = null;
  }
  if (factoryAddr && ethers.isAddress(factoryAddr)) {
    factory = new ethers.Contract(factoryAddr, window.ARISAN_ABI.factory, signer ?? provider);
  } else {
    factory = null;
  }
}

async function switchNetwork() {
  const c = cfg();
  try {
    await window.ethereum.request({
      method: "wallet_switchEthereumChain",
      params: [{ chainId: c.chainIdHex }],
    });
  } catch (e) {
    if (e.code === 4902) {
      await window.ethereum.request({
        method: "wallet_addEthereumChain",
        params: [{
          chainId: c.chainIdHex,
          chainName: c.chainName,
          rpcUrls: [c.rpcUrl],
          nativeCurrency: c.nativeCurrency,
          blockExplorerUrls: c.explorerUrl ? [c.explorerUrl] : [],
        }],
      });
    } else {
      throw e;
    }
  }
}

async function connect() {
  if (!window.ethereum) {
    log("No injected wallet found. Install MetaMask and reload.", "err");
    return;
  }
  networkKey = $("network").value;
  provider = new ethers.BrowserProvider(window.ethereum);
  await provider.send("eth_requestAccounts", []);
  signer = await provider.getSigner();
  account = await signer.getAddress();
  const net = await provider.getNetwork();
  $("walletInfo").innerHTML =
    `Connected as <code>${account}</code> on chain ${net.chainId} (${net.name ?? ""}).`;
  $("switchBtn").disabled = false;
  $("createBtn").disabled = false;
  $("refreshBtn").disabled = false;
  if (Number(net.chainId) !== cfg().chainId) {
    log(`Wallet is on chain ${net.chainId}, but ${cfg().chainName} is ${cfg().chainId}. Use "Switch network".`, "err");
  }
  readAddresses();
  await refreshBalances();
  await loadCircles();
  if (refreshTimer) clearInterval(refreshTimer);
  refreshTimer = setInterval(() => { loadSelectedCircle(true); refreshBalances(); }, 20000);
  log(`Connected: ${account}`);
}

async function sendTx(promiseFn, label) {
  try {
    log(`${label} — sending transaction…`);
    const tx = await promiseFn();
    log(`${label} — tx sent: ${tx.hash}`);
    const receipt = await tx.wait();
    if (receipt.status === 1n || receipt.status === 1) {
      log(`${label} — confirmed in block ${receipt.blockNumber}.`, "ok");
    } else {
      log(`${label} — transaction reverted.`, "err");
    }
    return receipt;
  } catch (e) {
    const reason = e.reason ?? e.shortMessage ?? e.message;
    log(`${label} — failed: ${reason}`, "err");
    throw e;
  }
}

async function createCircle() {
  if (!factory) { log("Set a valid factory address first.", "err"); return; }
  const name = $("circleName").value.trim() || "Arisan";
  const contribution = parseTusd($("contribution").value);
  const maxMembers = Number($("maxMembers").value);
  const roundDuration = Math.floor(Number($("roundDays").value) * 86400);
  if (contribution <= 0n) { log("Contribution must be > 0.", "err"); return; }
  if (maxMembers < 2 || maxMembers > 20) { log("Max members must be 2–20.", "err"); return; }
  if (roundDuration < 60) { log("Round length must be at least 1 minute.", "err"); return; }
  const factoryWithSigner = factory.connect(signer);
  await sendTx(
    () => factoryWithSigner.createCircle(name, contribution, maxMembers, roundDuration),
    `Create circle "${name}"`,
  );
  await loadCircles();
}

async function loadCircles() {
  if (!factory) {
    $("circlesList").innerHTML = `<p class="muted">Set the factory address above to list circles.</p>`;
    $("circlesCount").textContent = "";
    return;
  }
  try {
    const addrs = await factory.getCircles();
    $("circlesCount").textContent = `${addrs.length} circle(s)`;
    if (addrs.length === 0) {
      $("circlesList").innerHTML = `<p class="muted">No circles yet — create the first one above.</p>`;
      return;
    }
    const rows = [];
    for (const addr of addrs) {
      const c = new ethers.Contract(addr, window.ARISAN_ABI.circle, provider);
      const [name, status, members, round] = await Promise.all([
        c.name(), c.status(), c.memberCount(), c.currentRound(),
      ]);
      rows.push(`<tr>
        <td>${name} <span class="muted">(${short(addr)})</span></td>
        <td><span class="pill ${STATUS_CLASS[Number(status)]}">${STATUS[Number(status)]}</span></td>
        <td>${members} member(s)</td><td>round ${round}</td>
        <td><button data-addr="${addr}" class="secondary selectBtn">Open</button></td>
      </tr>`);
    }
    $("circlesList").innerHTML = `<table><tr><th>Circle</th><th>Status</th><th>Members</th><th>Round</th><th></th></tr>${rows.join("")}</table>`;
    document.querySelectorAll(".selectBtn").forEach((b) => {
      b.addEventListener("click", () => selectCircle(b.dataset.addr));
    });
  } catch (e) {
    log(`Loading circles failed: ${e.message}`, "err");
  }
}

async function selectCircle(addr) {
  selectedCircleAddr = addr;
  selectedCircle = new ethers.Contract(addr, window.ARISAN_ABI.circle, provider);
  await loadSelectedCircle(false);
}

async function loadSelectedCircle(quiet) {
  if (!selectedCircle) return;
  const c = selectedCircle;
  try {
    const [name, status, contribution, maxMembers, round, deadline, pot, members] = await Promise.all([
      c.name(), c.status(), c.contribution(), c.maxMembers(), c.currentRound(),
      c.roundDeadline(), c.currentPot(), c.getMembers(),
    ]);
    const st = Number(status);
    let rows = "";
    for (const m of members) {
      const s = await c.memberStatus(m);
      const contributed = st === 1 ? await c.hasContributed(m) : false;
      rows += `<tr><td>${short(m)}${m.toLowerCase() === account?.toLowerCase() ? " (you)" : ""}</td>
        <td>${s[0] ? Number(s[1]) : "—"}</td>
        <td>${contributed ? "yes" : "no"}</td><td>${s[2]}</td></tr>`;
    }
    let history = "";
    if (Number(round) > 1) {
      const items = [];
      for (let r = 1; r < Number(round); r++) {
        const [rec, pay] = await Promise.all([c.roundRecipient(r), c.roundPayout(r)]);
        items.push(`<tr><td>${r}</td><td>${rec === ethers.ZeroAddress ? "—" : short(rec)}</td><td>${fmt(pay)} tUSD8</td></tr>`);
      }
      history = `<h3>Past rounds</h3><table><tr><th>Round</th><th>Recipient</th><th>Payout</th></tr>${items.join("")}</table>`;
    }
    const deadlineText = st === 1
      ? new Date(Number(deadline) * 1000).toLocaleString()
      : "—";
    const scheduled = st === 1 ? await c.scheduledRecipient() : null;
    const canAdv = st === 1 ? await c.canAdvance() : false;
    const isMember = account ? await c.isMember(account) : false;
    const contributedNow = account && st === 1 ? await c.hasContributed(account) : false;

    $("circleCard").innerHTML = `
      <h3 style="margin-top:0">${name} <span class="pill ${STATUS_CLASS[st]}">${STATUS[st]}</span></h3>
      <p class="muted">${explorerLink(selectedCircleAddr)} · contribution ${fmt(contribution)} tUSD8 · max ${maxMembers} members</p>
      <table>
        <tr><td>Current round</td><td><b>${round}</b> of ${members.length} total</td></tr>
        <tr><td>Pot this round</td><td><b>${fmt(pot)} tUSD8</b></td></tr>
        <tr><td>Round deadline</td><td>${deadlineText}</td></tr>
        <tr><td>Scheduled recipient</td><td>${scheduled ? short(scheduled) : "—"}</td></tr>
        <tr><td>Can advance now</td><td>${canAdv ? "yes" : "no"}</td></tr>
      </table>
      <h3>Members</h3>
      <table><tr><th>Member</th><th>Turn #</th><th>Contributed</th><th>Missed rounds</th></tr>${rows}</table>
      ${history}
      <div class="row" style="margin-top:14px">
        <button id="joinBtn" ${st === 0 && !isMember ? "" : "disabled"}>Join circle</button>
        <button id="startBtn" ${st === 0 ? "" : "disabled"}>Start circle</button>
        <button id="approveBtn" ${st === 1 && isMember && !contributedNow ? "" : "disabled"}>1. Approve tUSD8</button>
        <button id="contributeBtn" ${st === 1 && isMember && !contributedNow ? "" : "disabled"}>2. Contribute ${fmt(contribution)} tUSD8</button>
        <button id="advanceBtn" ${st === 1 && canAdv ? "" : "disabled"}>Advance round</button>
      </div>
      <p class="muted">Contribute needs an approval first (step 1), then the contribution (step 2).
      Anyone can advance a round once everyone contributed or the deadline passed.</p>`;

    $("joinBtn").addEventListener("click", async () => {
      await sendTx(() => selectedCircle.connect(signer).join(), "Join circle");
      await loadSelectedCircle(false); await loadCircles();
    });
    $("startBtn").addEventListener("click", async () => {
      await sendTx(() => selectedCircle.connect(signer).start(), "Start circle");
      await loadSelectedCircle(false); await loadCircles();
    });
    $("approveBtn").addEventListener("click", async () => {
      const tk = token.connect(signer);
      await sendTx(() => tk.approve(selectedCircleAddr, ethers.MaxUint256), "Approve tUSD8");
      await loadSelectedCircle(false);
    });
    $("contributeBtn").addEventListener("click", async () => {
      await sendTx(() => selectedCircle.connect(signer).contribute(), "Contribute");
      await loadSelectedCircle(false); await refreshBalances();
    });
    $("advanceBtn").addEventListener("click", async () => {
      await sendTx(() => selectedCircle.connect(signer).advanceRound(), "Advance round");
      await loadSelectedCircle(false); await loadCircles(); await refreshBalances();
    });
  } catch (e) {
    if (!quiet) log(`Loading circle failed: ${e.message}`, "err");
  }
}

$("connectBtn").addEventListener("click", () => connect().catch((e) => log(`Connect failed: ${e.message}`, "err")));
$("switchBtn").addEventListener("click", () => switchNetwork().then(() => location.reload()).catch((e) => log(`Switch failed: ${e.message}`, "err")));
$("createBtn").addEventListener("click", () => createCircle().catch(() => {}));
$("refreshBtn").addEventListener("click", () => { loadCircles(); if (selectedCircleAddr) loadSelectedCircle(false); });
$("network").addEventListener("change", () => {
  networkKey = $("network").value;
  const c = cfg();
  $("tokenAddr").value = c.tokenAddress;
  $("factoryAddr").value = c.factoryAddress;
  log(`Network preset: ${c.chainName} (chain ${c.chainId}).`);
});
$("tokenAddr").addEventListener("change", () => { readAddresses(); refreshBalances(); });
$("factoryAddr").addEventListener("change", () => { readAddresses(); loadCircles(); });

// Defaults for the Aevum preset on first load.
$("tokenAddr").value = window.ARISAN_CONFIG.aevum.tokenAddress;
$("factoryAddr").value = window.ARISAN_CONFIG.aevum.factoryAddress;
log("Arisan UI ready. Connect a wallet to begin.");
