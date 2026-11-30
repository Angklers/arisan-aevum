# Arisan — design notes

## Why arisan

The Aevum / QDay challenge asks for a stablecoin payment app on the Aevum
testnet using tUSD8, for humans and AI agents. A scan of ~28 existing
Builds (see `RESEARCH.md`) shows the field is saturated with three
patterns: tUSD8 invoices, escrow, and scoped spending allowances for AI
agents. Arisan — a rotating savings circle — is a fourth pattern that
nobody in the field is doing, is instantly understandable, and is a
real-world payment habit for hundreds of millions of people in Indonesia
and Southeast Asia. An AI agent can join a circle exactly like a human
member, so the "agent-first" bonus track still applies.

## Round and payout rules (the contract's source of truth)

1. **Creation.** `ArisanFactory.createCircle(name, contribution, maxMembers,
   roundDuration)` deploys an `ArisanCircle`. The caller is the creator
   and member #0, so they receive the first round's pot. Validated:
   contribution > 0, 2 ≤ maxMembers ≤ 20, roundDuration ≥ 60 seconds.
2. **Joining.** Members `join()` while the circle is `Open`. The circle
   auto-starts when it fills; otherwise the creator can `start()` early
   with ≥ 2 members. No joining after start.
3. **Contributing.** While `Active`, a member calls `contribute()` once
   per round, paying exactly `contribution` via `transferFrom` (so a token
   approval is needed first — the UI does approve-then-contribute).
   Contributions are still accepted after the round deadline until the
   round is advanced, so a late payer keeps their turn.
4. **Advancing.** Anyone can call `advanceRound()` when every member has
   contributed **or** the round deadline has passed. The pot is the sum of
   this round's contributions and is paid out in full.
5. **Recipient rotation.** The scheduled recipient for round `r` is
   `members[(r-1) % memberCount]`. If that member did not contribute this
   round, the pot goes to the next member in rotation order who did. The
   missed turn is recorded in `missedRounds`; the member is **not**
   expelled and keeps later turns. If nobody contributed, the round
   advances with no payout and no recipient.
6. **Finish.** After `memberCount` rounds every member has had one
   scheduled turn and the circle is `Finished`. The contract holds 0
   tokens after every settled round (verified in tests and in the demo).
7. **Cancel.** The creator can `cancel()` only while `Open`, i.e. before
   any contribution is possible — so a cancel can never trap funds.

## Design decisions

- **One contract per circle + a factory**, instead of one contract holding
  many circles: simpler accounting per circle, no cross-circle fund risk,
  and each circle's address is a clean unit for the UI and the README.
- **Fixed contribution, exact amounts only.** No partial payments, no
  variable rounds — the rules fit in one screen and the tests can assert
  exact balances.
- **Missed turn = skipped payout, not expulsion or debt.** Expulsion would
  need a governance vote; debt would need a repayment flow. Skipping keeps
  the circle un-brickable and the accounting trivial (pot = sum of what
  was actually contributed this round).
- **Anyone may advance a round.** No keeper role and no reliance on the
  creator staying online; the round only needs one honest caller.
- **No permit / gasless flow in v1.** The starter kit's gasless checkout
  (EIP-3009) is a nice-to-have; the core demo is approve + contribute,
  which is simpler to verify on a chain whose explorer verification is
  broken. A permit-based one-transaction contribution is a natural v2.
- **EVM Shanghai.** Aevum has no Cancun opcodes, so `foundry.toml` sets
  `evm_version = "shanghai"` and solc 0.8.20 (pre-Cancun features only).
- **6-decimal token everywhere.** tUSD8 is 6 decimals like USDC; the mock
  matches it, and the UI formats/parses with 6 decimals.

## Security notes

- `ReentrancyGuard` on `contribute()` and `advanceRound()`; all state
  changes happen before the payout `safeTransfer` (checks-effects-
  interactions); `SafeERC20` is used because tUSD8 is USDC-style.
- No owner backdoor, no upgradeability, no fees taken by the factory.
- Bounded loops: at most 20 members, so the recipient search and the
  missed-round accounting are cheap.
- `block.timestamp` is used only for round deadlines (day-scale). A
  validator shifting a block by a few seconds cannot change an outcome;
  the forge linter flags it and the flag is accepted deliberately.
- Known limitation: if the scheduled recipient and every later member in
  rotation miss a round, the pot is simply not paid that round — but the
  pot is 0 in that case (nobody contributed), so nothing is ever stuck.
  A member who never contributes still occupies a turn slot; the circle
  finishes on schedule regardless.

## What was tested (locally, 30 Nov 2026)

- `forge test`: **25/25 pass** (`test/Arisan.t.sol`). Coverage: full
  3-member rotation (exact balances, pot drained to 0 each round, Finished
  state, total paid out); missed-recipient turn skipped to the next
  contributor; a round with zero contributions advances with no payout;
  late contribution after the deadline still counts; double contribution,
  no allowance, non-member, contribute before start, advance too early,
  join after start / twice, start with 1 member, start/cancel by a
  non-creator, contribute after Finished, invalid constructor params,
  cancel before start, factory indexing, member-status view, advance by a
  non-member, deadline advance with partial contributions.
- `scripts/local-demo.sh` on anvil: real on-chain transactions via cast
  (see `out/local-demo.log`). Full rotation plus the missed-turn skip;
  final balances Alice 1,000 / Bob 980 / Carol 1,020 tUSD8 from 1,000 each;
  total paid out 80 tUSD8; contract balance 0.
- Web UI: JS syntax checked (`node --check`), all four files serve HTTP
  200 from a static server, ethers v6 CDN reachable. The UI itself has
  **not** been clicked through in a browser (no browser in this build
  environment) — that is the first thing to verify after deploy.

## What still needs the live testnet

- Deploy the factory with `script/Deploy.s.sol` (needs faucet funds:
  web faucet gives 5 tQDAY gas; Discord `/faucet` gives 1 tQDAY + 5 tUSD8).
- Run the same 3-round rotation on testnet against real tUSD8 and record
  the transaction hashes + explorer links for the README.
- Click through the web UI against the deployed factory (MetaMask on
  chain 44005) and record the demo video from the live run.
- Confirm `advanceRound` gas cost on the live chain (local gas figures
  are in the test output; live gas price is ~1 gwei).
- Re-check the two Aevum quirks that only show up live: the 1,000-block
  `eth_getLogs` limit (the UI avoids log queries entirely — it reads
  view functions, so this should not bite) and legacy (type 0)
  transactions (the UI uses ethers v6 defaults; if MetaMask sends a
  type-2 transaction the chain may reject it — verify on the first live
  transaction and pin the type in `app.js` if needed).
