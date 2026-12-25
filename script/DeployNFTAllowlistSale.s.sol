// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {NFTAllowlistSale} from "../src/NFTAllowlistSale.sol";

contract DeployNFTAllowlistSale is Script {
    function run() external returns (NFTAllowlistSale sale) {
        string memory name = vm.envString("NFT_NAME");
        string memory symbol = vm.envString("NFT_SYMBOL");
        uint256 maxSupply = vm.envUint("MAX_SUPPLY");
        uint256 allowlistPriceWei = vm.envUint("ALLOWLIST_PRICE_WEI");
        uint256 publicPriceWei = vm.envUint("PUBLIC_PRICE_WEI");
        uint256 maxPerWallet = vm.envUint("MAX_PER_WALLET");
        string memory baseURI = vm.envString("BASE_URI");
        address initialOwner = vm.envAddress("INITIAL_OWNER");
        bytes32 merkleRoot = vm.envBytes32("MERKLE_ROOT");

        vm.startBroadcast();
        sale = new NFTAllowlistSale(
            name, symbol, maxSupply, allowlistPriceWei, publicPriceWei, maxPerWallet, baseURI, initialOwner
        );
        if (merkleRoot != bytes32(0)) {
            sale.setMerkleRoot(merkleRoot);
        }
        vm.stopBroadcast();
    }
}
