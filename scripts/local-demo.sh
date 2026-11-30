#!/usr/bin/env bash
# Arisan — scripted end-to-end local demo on anvil.
# Real on-chain transactions (cast) against a fresh anvil instance.
# No real funds, no testnet: everything here uses anvil's well-known
# default accounts (test-only keys, never used anywhere else).
#
# Usage: bash scripts/local-demo.sh
# Output: this transcript is also saved to out/local-demo.log by the caller.
set -euo pipefail

export PATH="$HOME/.foundry/bin:$PATH"
RPC="http://127.0.0.1:8545"
cd "$(dirname "$0")/.."

# Anvil default accounts (hardhat/anvil standard, test-only).
DEPLOYER=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
DEPLOYER_PK=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
ALICE=0x70997970C51812dc3A010C7d01b50e0d17dc79C8   # circle creator, member #0
BOB=0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC     # member #1
CAROL=0x90F79bf6EB2c4f870365E785982E1f101E93b906   # member #2

CONTRIBUTION=10000000   # 10 tUSD8 (6 decimals)
MINT=1000000000         # 1,000 tUSD8 per member
MAX_UINT=115792089237316195423570985008687907853269984665640564039457584007913129639935

echo "=== Arisan local demo on anvil ==="
echo "Deployer: $DEPLOYER"
echo "Members:  alice=$ALICE"
echo "          bob=$BOB"
echo "          carol=$CAROL"
echo "Contribution per round: 10 tUSD8 ($CONTRIBUTION base units)"
echo

echo "--- 1. Deploy MockUSD8 (test-only stand-in for tUSD8) ---"
TOKEN=$(forge create src/MockUSD8.sol:MockUSD8 --rpc-url $RPC --private-key $DEPLOYER_PK --broadcast | grep "Deployed to" | awk '{print $3}')
echo "MockUSD8: $TOKEN"

echo "--- 2. Deploy ArisanFactory ---"
FACTORY=$(forge create src/ArisanFactory.sol:ArisanFactory --rpc-url $RPC --private-key $DEPLOYER_PK --broadcast --constructor-args "$TOKEN" | grep "Deployed to" | awk '{print $3}')
echo "ArisanFactory: $FACTORY"

echo "--- 3. Mint 1,000 mUSD8 to each member ---"
for M in $ALICE $BOB $CAROL; do
  cast send "$TOKEN" "mint(address,uint256)" "$M" $MINT --rpc-url $RPC --private-key $DEPLOYER_PK >/dev/null
done
for M in $ALICE $BOB $CAROL; do
  echo "  balance($M) = $(cast call "$TOKEN" "balanceOf(address)(uint256)" "$M" --rpc-url $RPC)"
done

echo "--- 4. Alice creates circle 'Arisan Keluarga' (10 tUSD8, 3 members, 1-day rounds) ---"
cast send "$FACTORY" "createCircle(string,uint256,uint256,uint256)" "Arisan Keluarga" $CONTRIBUTION 3 86400 \
  --rpc-url $RPC --unlocked --from $ALICE >/dev/null
CIRCLE=$(cast call "$FACTORY" "circles(uint256)(address)" 0 --rpc-url $RPC)
echo "Circle: $CIRCLE"
echo "  status (0=Open 1=Active 2=Finished 3=Cancelled): $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC)"

echo "--- 5. Bob and Carol join (circle auto-starts when full) ---"
cast send "$CIRCLE" "join()" --rpc-url $RPC --unlocked --from $BOB >/dev/null
cast send "$CIRCLE" "join()" --rpc-url $RPC --unlocked --from $CAROL >/dev/null
echo "  members: $(cast call "$CIRCLE" "getMembers()(address[])" --rpc-url $RPC)"
echo "  status: $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC) (1 = Active)"
echo "  current round: $(cast call "$CIRCLE" "currentRound()(uint256)" --rpc-url $RPC)"

echo "--- 6. Everyone approves the circle to pull tUSD8 ---"
for M in $ALICE $BOB $CAROL; do
  cast send "$TOKEN" "approve(address,uint256)" "$CIRCLE" $MAX_UINT --rpc-url $RPC --unlocked --from "$M" >/dev/null
done
echo "  approvals done."

echo "--- 7. ROUND 1: all three contribute 10 tUSD8 ---"
for M in $ALICE $BOB $CAROL; do
  cast send "$CIRCLE" "contribute()" --rpc-url $RPC --unlocked --from "$M" >/dev/null
done
echo "  pot: $(cast call "$CIRCLE" "currentPot()(uint256)" --rpc-url $RPC) (expect 30000000)"
echo "  scheduled recipient: $(cast call "$CIRCLE" "scheduledRecipient()(address)" --rpc-url $RPC) (expect alice)"
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --unlocked --from $ALICE >/dev/null
echo "  after advance: round=$(cast call "$CIRCLE" "currentRound()(uint256)" --rpc-url $RPC)"
echo "  round 1 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 1 --rpc-url $RPC)"
echo "  round 1 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 1 --rpc-url $RPC) (expect 30000000)"
echo "  alice balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $ALICE --rpc-url $RPC) (expect 1020000000: 1000 - 10 + 30)"

echo "--- 8. ROUND 2: bob MISSES his turn (scheduled recipient) ---"
cast send "$CIRCLE" "contribute()" --rpc-url $RPC --unlocked --from $ALICE >/dev/null
cast send "$CIRCLE" "contribute()" --rpc-url $RPC --unlocked --from $CAROL >/dev/null
echo "  pot: $(cast call "$CIRCLE" "currentPot()(uint256)" --rpc-url $RPC) (expect 20000000)"
echo "  fast-forwarding 25h so the round deadline passes..."
cast rpc evm_increaseTime 90000 --rpc-url $RPC >/dev/null
cast rpc evm_mine --rpc-url $RPC >/dev/null
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --unlocked --from $BOB >/dev/null
echo "  round 2 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 2 --rpc-url $RPC) (expect carol — skipped bob)"
echo "  round 2 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 2 --rpc-url $RPC) (expect 20000000)"
echo "  carol balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $CAROL --rpc-url $RPC) (expect 1000000000: 1000 - 20 paid + 20 received)"
echo "  bob missed rounds: $(cast call "$CIRCLE" "missedRounds(address)(uint256)" $BOB --rpc-url $RPC) (expect 1)"

echo "--- 9. ROUND 3: everyone contributes again ---"
for M in $ALICE $BOB $CAROL; do
  cast send "$CIRCLE" "contribute()" --rpc-url $RPC --unlocked --from "$M" >/dev/null
done
cast send "$CIRCLE" "advanceRound()" --rpc-url $RPC --unlocked --from $CAROL >/dev/null
echo "  round 3 recipient: $(cast call "$CIRCLE" "roundRecipient(uint256)(address)" 3 --rpc-url $RPC) (expect carol)"
echo "  round 3 payout:    $(cast call "$CIRCLE" "roundPayout(uint256)(uint256)" 3 --rpc-url $RPC) (expect 30000000)"
echo "  status: $(cast call "$CIRCLE" "status()(uint8)" --rpc-url $RPC) (2 = Finished)"
echo "  total paid out: $(cast call "$CIRCLE" "totalPaidOut()(uint256)" --rpc-url $RPC) (expect 80000000: 30 + 20 + 30)"
echo "  contract balance: $(cast call "$TOKEN" "balanceOf(address)(uint256)" "$CIRCLE" --rpc-url $RPC) (expect 0)"

echo "--- 10. Final balances (start: 1,000 tUSD8 each) ---"
echo "  alice: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $ALICE --rpc-url $RPC) (paid 30, received 30)"
echo "  bob:   $(cast call "$TOKEN" "balanceOf(address)(uint256)" $BOB --rpc-url $RPC) (paid 20, received 0 — missed his turn in round 2)"
echo "  carol: $(cast call "$TOKEN" "balanceOf(address)(uint256)" $CAROL --rpc-url $RPC) (paid 30, received 50)"
echo
echo "=== Demo complete: full 3-round rotation, missed-turn skip, zero dust left ==="
