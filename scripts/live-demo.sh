#!/usr/bin/env bash
# Arisan — scripted end-to-end LIVE demo on the QDay Aevum testnet.
# Real on-chain transactions (cast) against the deployed factory.
# Members are test-only wallets; the deployer funds them with faucet tQDAY/tUSD8.
# Private keys are read from ~/.aevum-deployer/*.json at runtime and never printed.
#
# Usage: bash scripts/live-demo.sh
# Output: transcript saved to out/live-demo.log by the caller.
set -euo pipefail

export PATH="$HOME/.foundry/bin:$PATH"
RPC="https://rpc-test.qday.info"
cd "$(dirname "$0")/.."

FACTORY="${FACTORY_ADDRESS:-0xE9bb2bBa5e69454ff17113aF282B2Fd86172b2eb}"
TOKEN=0x456569838f1d43009A91ebA4263147Afd7233483
CONTRIBUTION=1000        # 0.001 tUSD8 per round (6 decimals)
ROUND_DURATION=180       # 3 minutes per round (min allowed: 60s)
MAX_UINT=115792089237316195423570985008687907853269984665640564039457584007913129639935

pk() { python3 -c "import json;print(json.load(open('$1'))['data'][0]['private_key'])"; }
addr() { python3 -c "import json;print(json.load(open('$1'))['data'][0]['address'])"; }

DEPLOYER=$(addr "$HOME/.aevum-deployer/wallet.json")
DEPLOYER_PK=$(pk "$HOME/.aevum-deployer/wallet.json")
BOB=$(addr "$HOME/.aevum-deployer/demo-bob.json")
BOB_PK=$(pk "$HOME/.aevum-deployer/demo-bob.json")
CAROL=$(addr "$HOME/.aevum-deployer/demo-carol.json")
CAROL_PK=$(pk "$HOME/.aevum-deployer/demo-carol.json")

ALICE=$DEPLOYER   # circle creator, member #0

echo "=== Arisan LIVE demo on Aevum testnet (chain 44005) ==="
echo "Factory: $FACTORY"
echo "Token (tUSD8): $TOKEN"
echo "Members:  alice(creator)=$ALICE"
echo "          bob=$BOB"
echo "          carol=$CAROL"
echo "Contribution per round: 0.001 tUSD8 ($CONTRIBUTION base units), round duration ${ROUND_DURATION}s"
echo

echo "--- 1. Balances before ---"
for M in $ALICE $BOB $CAROL; do
  echo "  tUSD8($M) = $(cast call "$TOKEN" "balanceOf(address)(uint256)" "$M" --rpc-url $RPC)"
done

echo "--- 2. Alice creates circle 'Arisan Demo' (0.001 tUSD8, 3 members, ${ROUND_DURATION}s rounds) ---"
cast send "$FACTORY" "createCircle(string,uint256,uint256,uint256)" "Arisan Demo" $CONTRIBUTION 3 $ROUND_DURATION \
  --rpc-url $RPC --legacy --private-key $DEPLOYER_PK >/dev/null
CIRCLE=$(cast call "$FACTORY" "circles(uint256)(address)" 0 --rpc-url $RPC)
echo "Circle: $CIRCLE"
echo "  explorer: https://explorer-test.qday.info/address/$CIRCLE"
echo "  status (0=Open 1=Active 2=Finished 3=Cancelled): $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC)"

echo "--- 3. Bob and Carol join (circle auto-starts when full) ---"
cast send "$CIRCLE" "join()" --rpc-url $RPC --legacy --private-key $BOB_PK >/dev/null
cast send "$CIRCLE" "join()" --rpc-url $RPC --legacy --private-key $CAROL_PK >/dev/null
echo "  members: $(cast call "$CIRCLE" "getMembers()(address[])" --rpc-url $RPC)"
echo "  status: $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC) (1 = Active)"
echo "  current round: $(cast call "$CIRCLE" "currentRound()(uint256)" --rpc-url $RPC)"

echo "--- 4. Everyone approves the circle to pull tUSD8 ---"
cast send "$TOKEN" "approve(address,uint256)" "$CIRCLE" $MAX_UINT --rpc-url $RPC --legacy --private-key $DEPLOYER_PK >/dev/null
cast send "$TOKEN" "approve(address,uint256)" "$CIRCLE" $MAX_UINT --rpc-url $RPC --legacy --private-key $BOB_PK >/dev/null
cast send "$TOKEN" "approve(address,uint256)" "$CIRCLE" $MAX_UINT --rpc-url $RPC --legacy --private-key $CAROL_PK >/dev/null
echo "  approvals done."

echo "--- 5. ROUND 1: all three contribute 0.001 tUSD8 ---"
for PK in $DEPLOYER_PK $BOB_PK $CAROL_PK; do
  cast send "$CIRCLE" "contribute()" --rpc-url $RPC --legacy --private-key $PK >/dev/null
done
echo "  pot: $(cast call "$CIRCLE" "currentPot()(uint256)" --rpc-url $RPC) (expect 3000)"
echo "  scheduled recipient: $(cast call "$CIRCLE" "scheduledRecipient()(address)" --rpc-url $RPC) (expect alice)"
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --legacy --private-key $DEPLOYER_PK >/dev/null
echo "  after advance: round=$(cast call "$CIRCLE" "currentRound()(uint256)" --rpc-url $RPC)"
echo "  round 1 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 1 --rpc-url $RPC)"
echo "  round 1 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 1 --rpc-url $RPC) (expect 3000)"
echo "  alice balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $ALICE --rpc-url $RPC)"

echo "--- 6. ROUND 2: bob MISSES his turn (scheduled recipient) ---"
cast send "$CIRCLE" "contribute()" --rpc-url $RPC --legacy --private-key $DEPLOYER_PK >/dev/null
cast send "$CIRCLE" "contribute()" --rpc-url $RPC --legacy --private-key $CAROL_PK >/dev/null
echo "  pot: $(cast call "$CIRCLE" "currentPot()(uint256)" --rpc-url $RPC) (expect 2000)"
echo "  waiting for the round deadline to pass (polling canAdvance)..."
for i in $(seq 1 24); do
  if [ "$(cast call "$CIRCLE" "canAdvance()(bool)" --rpc-url $RPC)" = "true" ]; then break; fi
  sleep 15
done
echo "  canAdvance: $(cast call "$CIRCLE" "canAdvance()(bool)" --rpc-url $RPC)"
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --legacy --private-key $BOB_PK >/dev/null
echo "  round 2 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 2 --rpc-url $RPC) (expect carol — skipped bob)"
echo "  round 2 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 2 --rpc-url $RPC) (expect 2000)"
echo "  carol balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $CAROL --rpc-url $RPC)"
echo "  bob missed rounds: $(cast call "$CIRCLE" "missedRounds(address)(uint256)" $BOB --rpc-url $RPC) (expect 1)"

echo "--- 7. ROUND 3: everyone contributes again ---"
for PK in $DEPLOYER_PK $BOB_PK $CAROL_PK; do
  cast send "$CIRCLE" "contribute()" --rpc-url $RPC --legacy --private-key $PK >/dev/null
done
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --legacy --private-key $CAROL_PK >/dev/null
echo "  round 3 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 3 --rpc-url $RPC) (expect carol)"
echo "  round 3 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 3 --rpc-url $RPC) (expect 3000)"
echo "  status: $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC) (2 = Finished)"
echo "  total paid out: $(cast call "$CIRCLE" "totalPaidOut()(uint256)" --rpc-url $RPC) (expect 8000: 3000 + 2000 + 3000)"
echo "  contract balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" "$CIRCLE" --rpc-url $RPC) (expect 0)"

echo "--- 8. Final balances ---"
echo "  alice: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $ALICE --rpc-url $RPC) (paid 3000, received 3000)"
echo "  bob:   $(cast call "$TOKEN" "balanceOf(address)(uint256)" $BOB --rpc-url $RPC) (paid 2000, received 0 — missed his turn in round 2)"
echo "  carol: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $CAROL --rpc-url $RPC) (paid 3000, received 5000)"
echo
echo "Circle: $CIRCLE"
echo "=== Live demo complete: full 3-round rotation on testnet, missed-turn skip, zero dust left ==="
