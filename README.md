# NFT Allowlist Sale

An ERC-721 NFT sale contract written in Solidity with a Merkle allowlist phase and a public phase.

The contract stores one Merkle root instead of storing every allowlisted wallet on-chain. During the allowlist phase, a buyer supplies a Merkle proof for their wallet. Wallets outside the allowlist are rejected until the owner opens the public phase.

## Sale phases

1. Closed: minting is disabled.
2. Allowlist: only wallets with a valid Merkle proof can mint at the allowlist price.
3. Public: any wallet can mint at the public price.

The owner controls phase changes.

## Features

- ERC-721 NFTs with sequential token IDs starting at 1
- Merkle allowlist verification with OpenZeppelin MerkleProof
- Separate allowlist and public prices
- Maximum total supply
- Maximum mints per wallet across both sale phases
- Exact-payment enforcement, so buyers cannot accidentally overpay
- Owner-controlled sale phase, Merkle root, and metadata base URI
- Owner withdrawal of sale proceeds
- Safe minting and reentrancy protection
- Custom errors and events

## Merkle tree format

Each allowlisted address uses this leaf:

    leaf = keccak256(bytes.concat(keccak256(abi.encode(account))))

The off-chain tree builder must use the same leaf format and sorted-pair hashing compatible with OpenZeppelin MerkleProof. The contract exposes leafFor(account) and isAllowlisted(account, proof) to make integration and testing easier.

Changing the Merkle root immediately invalidates proofs from the previous tree.

## Example

- Allowlist price: 0.05 ETH
- Public price: 0.08 ETH
- Maximum per wallet: 3 NFTs

Alice is allowlisted and mints 2 NFTs during the allowlist phase for 0.10 ETH. During the public phase she can mint only 1 more NFT, because the wallet limit applies across both phases. Eve is not allowlisted, so she cannot mint during the allowlist phase, but she can mint during the public phase.

## Security considerations

- Only the owner can change the sale phase, Merkle root, or base URI.
- Only the owner can withdraw proceeds.
- Allowlist proofs are checked against the buyer address, so another wallet cannot reuse Alice's proof.
- Supply and wallet limits are checked before minting.
- Mint accounting is updated before safe minting.
- Minting and proceeds withdrawal use reentrancy protection.
- A reentrant buyer attempting to mint again during ERC-721 receipt is covered by the test suite.

## Assumptions and limitations

- This is a portfolio project and has not received an independent security audit.
- The owner is trusted to configure the correct Merkle root, open phases fairly, maintain metadata, and withdraw proceeds responsibly.
- The owner can change the Merkle root and base URI after deployment.
- Prices, maximum supply, and the per-wallet limit are fixed at deployment.
- Payment must be exact; overpayment is rejected instead of refunded.
- There is no reveal process, royalty configuration, refund mechanism, or per-address allocation amount. Every allowlisted wallet shares the same wallet limit.
- Metadata availability depends on the configured base URI and its hosting.

## Development

Install dependencies and run the test suite with Foundry:

    forge install
    forge fmt --check
    forge test -vv
    forge coverage --report summary

Current test status:

- 15 tests passing
- 94.23% line coverage for src/NFTAllowlistSale.sol
- 92.31% statement coverage for src/NFTAllowlistSale.sol
- 100% function coverage for src/NFTAllowlistSale.sol
- Fuzz coverage for public mint quantity and payment
- Reentrancy test for a contract buyer

## Deployment

Copy .env.example to .env and replace every example value. Prices are configured in wei, where 1 ETH equals 1000000000000000000 wei.

Set MERKLE_ROOT to the generated allowlist root, or leave it as the zero hash and set it later with setMerkleRoot. If a nonzero root is supplied to the deployment script, the broadcasting account must be the initial owner so it can set the root.

Then run the deployment script with your chosen RPC endpoint and signer. Never commit a private key or a real .env file.

    forge script script/DeployNFTAllowlistSale.s.sol:DeployNFTAllowlistSale --rpc-url <RPC_URL> --broadcast

Use a local Anvil chain or a testnet before considering any mainnet deployment.

## License

MIT
