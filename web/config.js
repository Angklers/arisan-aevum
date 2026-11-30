// Arisan web UI configuration.
// Fill in FACTORY_ADDRESS after deploying the factory (see README.md).
// The UI also lets you paste a factory address at runtime, which overrides
// this value. Token address defaults to the live tUSD8 on Aevum testnet.
window.ARISAN_CONFIG = {
  // Aevum testnet (chain ID 44005) — the live deployment target.
  aevum: {
    chainId: 44005,
    chainIdHex: "0xABE5",
    chainName: "Aevum Testnet",
    rpcUrl: "https://rpc-test.qday.info",
    explorerUrl: "https://explorer-test.qday.info",
    nativeCurrency: { name: "tQDAY", symbol: "tQDAY", decimals: 18 },
    // Live tUSD8 (6 decimals) on the Aevum testnet.
    tokenAddress: "0x456569838f1d43009A91ebA4263147Afd7233483",
    // Live ArisanFactory deployed 30 Nov 2026 (tx 0xb5619d23b104c4beeb25aed55d9e85b79b832b88c7fe3180ca51d2a9a5dcefdd).
    factoryAddress: "0xE9bb2bBa5e69454ff17113aF282B2Fd86172b2eb",
  },
  // Local anvil (chain ID 31337) — for testing against the local demo.
  // Token + factory addresses come from `bash scripts/local-demo.sh`
  // (MockUSD8 + ArisanFactory), or from `forge script script/Deploy.s.sol`
  // with USE_MOCK=true.
  local: {
    chainId: 31337,
    chainIdHex: "0x7A69",
    chainName: "Local Anvil",
    rpcUrl: "http://127.0.0.1:8545",
    explorerUrl: "",
    nativeCurrency: { name: "ETH", symbol: "ETH", decimals: 18 },
    tokenAddress: "",
    factoryAddress: "",
  },
};
