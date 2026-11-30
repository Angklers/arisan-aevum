.PHONY: build test demo ui abi deploy-local clean

build:
	forge build

test:
	forge test

# Full end-to-end demo on a fresh anvil (transcript: out/local-demo.log).
demo:
	bash scripts/local-demo.sh

# Serve the web UI locally: http://127.0.0.1:8000
ui:
	cd web && python3 -m http.server 8000

# Regenerate web/abi.js from the compiled contracts.
abi:
	forge build && node scripts/gen-abi.mjs

# Deploy the factory to a local anvil (needs anvil running on :8545).
# For the Aevum testnet, see README.md (needs PRIVATE_KEY + faucet funds).
deploy-local:
	USE_MOCK=true forge script script/Deploy.s.sol:Deploy \
		--rpc-url http://127.0.0.1:8545 --broadcast

clean:
	forge clean
