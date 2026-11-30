# Arisan — a rotating savings circle in tUSD8 on Aevum

An on-chain **arisan** (rotating savings circle) for the
[Aevum / QDay Builder Challenge #1](https://dorahacks.io/hackathon/qday/detail)
on DoraHacks. A group of members agrees on a fixed contribution per round;
every round each member contributes that amount of tUSD8, and the whole pot
goes to one member, rotating in join order, until every member has received
the pot once. Human-first — and an AI agent can join a circle exactly like
a human member.

This is deliberately **not** another invoice, escrow, or spending-allowance
app: ~28 existing Builds in this challenge already cover those three
patterns. Arisan is a different, real-world payment pattern — huge in
Indonesia and Southeast Asia — and none of the existing submissions do it.

## How it works

- `ArisanFactory` deploys `ArisanCircle` contracts (one per circle) and
  indexes them. The factory holds no funds and takes no fees.
- `ArisanCircle` (Solidity ^0.8.20, EVM Shanghai — see below):
  - Creator makes a circle: name, fixed contribution (tUSD8, 6 decimals),
    max members (2–20), round length. The creator is member #0 and receives
    the first pot.
  - Members `join()` while the circle is Open. It auto-starts when full, or
    the creator can `start()` early with at least 2 members.
  - Each round a member calls `contribute()` (after approving the circle to
    pull the fixed amount via `transferFrom`).
  - Anyone can call `advanceRound()` once every member contributed **or**
    the round deadline passed. The pot goes to the member whose turn it is;
    if that member missed the round, the pot goes to the next member in
    rotation who did contribute. A missed turn is recorded
    (`missedRounds`) but the member stays in the circle. If nobody
    contributed, the round advances with no payout.
  - After one scheduled turn per member the circle is `Finished`. The pot
    is paid out in full every round, so the contract never holds funds
    after a round settles.
  - The creator can `cancel()` only while Open — before any contribution is
    possible — so no funds can ever be trapped by a cancel.
- Security: OpenZeppelin `ReentrancyGuard` + `SafeERC20`,
  checks-effects-interactions (all state updates happen before the payout
  transfer), no owner backdoor, no upgradeability, bounded loops
  (max 20 members). Full test suite: `forge test` (25 tests).

## Live deployment (Aevum testnet)

- Status: **deployed and demoed live 30 Nov 2026 ~12:40 WIB.**
- ArisanFactory address: `0xE9bb2bBa5e69454ff17113aF282B2Fd86172b2eb`
- Explorer link: https://explorer-test.qday.info/address/0xE9bb2bBa5e69454ff17113aF282B2Fd86172b2eb
- Factory deploy tx: https://explorer-test.qday.info/tx/0xb5619d23b104c4beeb25aed55d9e85b79b832b88c7fe3180ca51d2a9a5dcefdd
- Demo circle "Arisan Demo": `0x829dBDfDfee5EC4117296fEb8484C1DaA562a38e` (creation tx https://explorer-test.qday.info/tx/0xcdafd509c4716087c38c33950c6d9276e0db3e759c9feb411094581335efb3be) — full 3-round rotation on testnet: round 1 pot 3,000 → Alice; round 2 pot 2,000 → Carol (Bob missed, skipped); round 3 pot 3,000 → Carol; status Finished, total paid out 8,000 base units (0.008 tUSD8), contract balance 0. Full transcript: `out/live-demo.log` (also `scripts/live-demo.sh`).
- Deployed commit: `48dbe82a22142d5d16a9d90af25ac8f6c932569b` (https://github.com/Angklers/arisan-aevum/commit/48dbe82a22142d5d16a9d90af25ac8f6c932569b; explorer verification is currently broken on
  Aevum, so the address + commit are listed here instead, per the rules)
- Demo video (100 s, from the live testnet run): https://github.com/Angklers/arisan-aevum/blob/main/out/demo.mp4

## Setup

Prerequisites: [Foundry](https://book.getfoundry.sh/getting-started/installation)
(`forge`, `cast`, `anvil`), Node 18+ (only for `scripts/gen-abi.mjs`), and
a browser wallet (MetaMask) for the web UI.

```bash
git clone <this repo>
cd arisan
forge install        # installs forge-std + openzeppelin-contracts
forge build
forge test           # 25 tests, all must pass
```

## Run locally (full demo on anvil)

```bash
bash scripts/local-demo.sh
```

This starts a fresh anvil, deploys `MockUSD8` (a test-only 6-decimal ERC20
stand-in for tUSD8) and the factory, mints 1,000 mUSD8 to three members,
runs a full 3-round rotation — including a round where the scheduled
recipient misses and the pot skips to the next contributor — and prints the
balances at every step. Transcript: `out/local-demo.log`.

Expected outcome: Alice pays 30 and receives 30 (net 1,000), Bob pays 20
and receives 0 (he missed round 2), Carol pays 30 and receives 50
(net 1,020). Total paid out 80 tUSD8; the contract holds 0 afterwards.

## Web UI

A plain HTML + ethers.js page (no build step) in `web/`:

```bash
cd web
python3 -m http.server 8000   # or: npx serve .
# open http://127.0.0.1:8000
```

It connects MetaMask to the **Aevum testnet (chain 44005)** by default and
lets you create a circle, join, approve + contribute, advance the round,
and see circle state (members, round, pot, next recipient, missed rounds,
past payouts). Switch the network dropdown to **Local anvil** to test
against the local demo — paste the MockUSD8 and factory addresses from
`out/local-demo.log` into the token/factory fields (or set them in
`web/config.js`).

Regenerate the ABIs after changing the contracts:

```bash
forge build && node scripts/gen-abi.mjs   # writes web/abi.js
```

## Deploy to the Aevum testnet

```bash
# 1. Get testnet funds (no real money):
#    - Web faucet https://faucet.qday.info → 5 tQDAY per claim (gas only)
#    - QDay Discord https://discord.gg/bYPhjmrSfK → react ✅ in #verify,
#      then `/faucet <address>` → 1 tQDAY + 5 tUSD8
# 2. Deploy the factory (NEVER commit the key; keep it in your shell only):
export PRIVATE_KEY=<deployer key>
forge script script/Deploy.s.sol:Deploy \
  --rpc-url https://rpc-test.qday.info --broadcast --legacy
# 3. Paste the factory address into web/config.js (FACTORY_ADDRESS),
#    re-run `node scripts/gen-abi.mjs` if the contracts changed,
#    and deploy web/ to Vercel (Root Directory: web) or any static host.
# 4. Fill in the "Live deployment" section above, record a demo
#    transaction hash, and cut the demo video from the live run.
```

Network facts: Aevum testnet, chain ID 44005 (0xABE5),
RPC https://rpc-test.qday.info, explorer https://explorer-test.qday.info,
gas ~1 gwei, gas token tQDAY (18 decimals).
tUSD8: `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals, USDC-style,
EIP-2612 permit + EIP-3009). Aevum is EVM **Shanghai** — no Cancun opcodes
(`evm_version = "shanghai"` in `foundry.toml`); `eth_getLogs` is limited
to 1,000 blocks; there is no WebSocket RPC (the UI polls instead); use
legacy (type 0) transactions.

## Project layout

```
src/
  ArisanCircle.sol    the circle contract
  ArisanFactory.sol   deploys + indexes circles
  MockUSD8.sol        test-only 6-decimal ERC20 (NEVER deploy on testnet)
test/
  Arisan.t.sol        25 tests: full rotation + edge cases
script/
  Deploy.s.sol        deploy the factory (testnet or local mock)
scripts/
  local-demo.sh       scripted end-to-end anvil demo (cast)
  gen-abi.mjs         regenerate web/abi.js from forge output
web/
  index.html app.js config.js abi.js   the UI (ethers.js via CDN)
docs/
  RESEARCH.md         verified challenge facts + the saturated field
  DESIGN.md           design decisions, round rules, test coverage
out/
  local-demo.log      transcript of the local demo run
```

## License

MIT. The starter-kit patterns from
https://github.com/qday-io/aevum-starter-kit were used as reference only;
the Arisan contracts are original code. Third-party dependencies:
OpenZeppelin Contracts v5.7.0 (MIT), forge-std (MIT), ethers.js v6
(MIT, loaded from CDN in the UI).
