# Aevum / QDay Builder Challenge #1 — Research

Source: DoraHacks detail page, qday.io, QDay wiki, GitHub — read live 30 Nov 2026.
Detail page: https://dorahacks.io/hackathon/qday/detail
Organizer: QDay (Hong Kong). Virtual, free, 618 hackers, 11 days left at check time.

## What to build

A stablecoin payment app on the QDay Aevum testnet (chain ID 44005) that uses
tUSD8 for every payment — for humans and AI agents. Must have:
(a) a Solidity smart contract deployed on the Aevum testnet,
(b) a web interface or a runnable script,
(c) a live demo judges can try.

Forbidden: local-only projects, private repos, fake/mock balances, settlement
only on another chain, prebuilt code, closed-source dependencies, harmful code.
Starter kit may be used as boilerplate if its license is kept.
Bonus track: "agent-first", 100% on Aevum, tUSD8 for all payments.

## Submission requirements

- Public GitHub repo (MIT/Apache 2.0 suggested) with full code + passing tests.
- README: project explanation, setup, architecture, contract address on Aevum
  with explorer link and demo transaction hash, honest attribution/credits
  (incl. third-party deps and licenses).
- Live URL (e.g. Vercel) or runnable demo.
- Demo video (required; page sets no max duration).
- Top 5 are invited to a live 3–5 min Demo Day presentation (video call).

Contract must be public and verifiable; explorer verification currently does
NOT work, so the contract address + deployed commit must be listed in README.

## Judging (7 criteria, no weights shown)

Functional completeness; code quality; innovation & relevance; demo &
presentation; documentation quality; security & resilience; real-world value.

## Prizes

Total $1,500 USDT: 1st $800, 2nd $500, 3rd $200, paid in USDT.
Bonus track: USDT 500 + 3 months free QDay API access (worth up to $4,000).

## Timeline (WIB)

- Submission deadline: Fri 11 Dec 2026, 15:00 WIB (16:00 HKT = 15:00 WIB).
- Judging: 12–14 Dec 2026.
- Demo Day: 15 Dec 2026, 13:00 WIB (14:00 HKT), Top 5 live 3–5 min.
- Open to all, no region limit, no fee, teams 1–5 (solo allowed), one entry
  per team; QDay core team and judges cannot enter.

## Links

- Starter kit: https://github.com/qday-io/aevum-starter-kit
  (live demo: https://aevum-starter-kit.vercel.app)
- QDay site: https://qday.io — Build page: https://qday.io/build
- Docs/wiki: https://wiki.qday.info/Knowledge/technical/developer-guide/getting-started/
- Tokens: https://wiki.qday.info/Knowledge/reference/tokens
- Contracts: https://wiki.qday.info/Knowledge/reference/contracts
- GitHub org: https://github.com/qday-io
- RPC testnet: https://rpc-test.qday.info (HTTPS only; WS: wss://rpc-test.qday.info)
- Explorer: https://explorer-test.qday.info
- Faucet web: https://faucet.qday.info — 5 tQDAY per claim, once per 24h/address
- Discord (only official comms channel): https://discord.gg/bYPhjmrSfK
  Discord faucet: join, react ✅ in #verify, then `/faucet <address>` →
  1 tQDAY + 5 tUSD8 (once per Discord account and once per address).
  Help in Builder Challenge channel, Mon–Fri 10:00–18:00 HKT.
- Telegram (from qday.io footer): https://t.me/+kv0rv6T6Iiw4YzBl

## Network facts (from starter kit + docs)

- Aevum Testnet, chain ID 44005 (0xABE5), RPC https://rpc-test.qday.info,
  explorer https://explorer-test.qday.info, gas ~1 gwei, gas token tQDAY
  (18 decimals).
- tUSD8: 0x456569838f1d43009A91ebA4263147Afd7233483, 6 decimals, USDC-style
  (EIP-2612 permit, EIP-3009, EIP-712 domain name "tUSD8", version "2").
- Other tokens: WQDAY 0x915E807e7EC1665889172902781FB851202A54dF,
  WABEL 0x4668107253E28C2b569E76Edb14B1E88c3b93de1.
- Setup: Node 22+, pnpm, Foundry (foundryup). Clone starter kit recursive,
  `make install`. Local try without funds: `make fork` (local Aevum copy on
  127.0.0.1:8555, chain 440050) + `make deploy-fork`; or `make anvil` +
  `make deploy-local` (MockUSD8, `make mint`). Testnet deploy:
  `cast wallet import aevum-deployer --interactive`, then `make deploy-aevum`;
  set `NEXT_PUBLIC_CHECKOUT_AEVUM` in `web/.env.local`; deploy web to Vercel
  with Root Directory `web` (optional `RELAYER_PRIVATE_KEY` for gasless
  checkout).
- Quirks vs Ethereum: EVM Shanghai (NO Cancun opcodes — set
  `evm_version = "shanghai"`), `eth_getLogs` limit 1,000 blocks (use
  `getLogsChunked`), no WebSocket RPC (poll over HTTPS), legacy transactions
  (type 0), explorer contract verification broken (list address + commit in
  README), official SDK/CLI (@qday-io/sdk, @qday-io/cli) only in Q1 2027 —
  use Foundry/Hardhat/Remix + ethers.js/viem/wagmi for now.
- Starter kit contains: `Checkout.sol` (standard approve+pay and gasless
  EIP-3009), Next.js app (setup checker, standard & gasless checkout,
  on-chain receipt, activity feed), TypeScript examples (pay-gasless,
  reading events past the 1,000-block limit).

## Existing submissions — the field is SATURATED in 3 patterns

The hackathon page's own Builds tab hides the list ("organizer is reviewing
Builds"), so the list was verified via global DoraHacks Builds search
(keyword "Aevum"): ~28 Aevum-themed Builds. Almost all follow the same
patterns — DO NOT duplicate: tUSD8 invoice, escrow, and scoped spending
allowance for AI agents.

- Lamplight Escrow (https://dorahacks.io/build/51311, Ellis Lamplight):
  agent-to-agent escrow; single-signature funding via EIP-2612 permit;
  disputes by a 3-juror panel (2-of-3 signatures), 20% dispute bond
  (min $1, max $50), full refund if no ruling in 72h; contract
  0x5D8508FB91f6f7CF5B8934115AD2b873E44D5372; 47 Foundry tests pass.
  Demo https://lamplightpay.com/aevum, video https://youtu.be/1xbxkUnesFQ,
  repo https://github.com/queenellis2026-hash/aevum-agent-escrow
- RelayPay (https://dorahacks.io/build/47814, Webghost-prop): merchant
  invoice dashboard + on-chain payment verification — BUT its page shows
  deployment on Flare Coston2 and XRPL, last updated ~107 days ago, no
  visible link to the Aevum challenge; likely an old Build from another
  hackathon, not this challenge.
- Others (one line each): AgentBudget — revocable tUSD8 spending allowance
  for AI agents; RenewPay — recurring subscription/billing engine for SaaS;
  PaySentry — trustless Confirmation of Payee for AI agents; Tab402 —
  shopping tab (x402) with agent budget; AevumEscrow — milestone escrow
  tUSD8 gasless + agent settlement hub; Aevum Invoice Payments — exact-amount
  tUSD8 invoice, gasless EIP-3009 payment; Quire — AI accounts payable that
  only pays after on-chain verification; SattleBot — AI payment assistant
  for Aevum invoices; AgentEscrow Pay — trustless escrow for AI agents;
  AgentPay (invoices) — end-to-end tUSD8 invoice flow with EIP-712 quote;
  AgentPay (allowances) — limited, time-bound agent payment allowance;
  Aevumpay — invoice payment + spending mandate; AevumGuard — tUSD8 vault
  with session key, spend cap, Confirmation of Payee, gasless settlement;
  PayGuard Invoice — exact-amount tUSD8 invoice + Confirmation of Payee;
  AgentMeter — agent-operated recurring tUSD8 subscription; StreamPay —
  per-second tUSD8 salary streaming; SeatRelay — face-value ticket resale
  with instant tUSD8 payout; anipay — limited gasless stablecoin payment
  for AI agents; Invoice Payment on Aevum — on-chain tUSD8 invoice system;
  AgentPay Invoices — agent pays merchant invoices without holding funds;
  PayWarden — AI-prepared stablecoin payroll, owner-only signing;
  Aevum Pay Agent — tUSD8 invoice & settlement app (human UI + agent);
  AgentPay (vault) — payment vault with limited session key and instant
  revoke; Aevum Payee — Confirmation of Payee + tUSD8 escrow until
  delivery confirmed.

## Registration

No extra requirements beyond the standard DoraHacks profile — no wallet
address or team info at registration; standard "Register" button and an
optional "Join a Team" tab (teams 1–5). Pre-registration steps in the rules:
join Discord and download the starter kit. NOT registered yet (30 Nov).

## Chosen angle (proposed 30 Nov, awaiting user go-ahead)

**Arisan — on-chain rotating savings circle in tUSD8.** Members join a
circle, contribute a fixed tUSD8 amount each round, and one member takes
the whole pot each round in rotation, enforced by the contract. Human-first
(and agents can join too), a real-world pattern huge in Indonesia/SE Asia,
and NOT present in any of the ~28 existing Builds. Contract: create circle,
join, contribute per round, rotate payout, handle late/missed contributions.
Demo: create a circle, members join, contribute, pot rotates.
Backup angle: team treasury with M-of-N approval workflow for tUSD8
payments (propose → approve → execute, role spending limits).
