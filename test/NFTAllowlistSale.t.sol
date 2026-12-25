// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {NFTAllowlistSale} from "../src/NFTAllowlistSale.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

contract ReentrantBuyer is IERC721Receiver {
    NFTAllowlistSale internal immutable sale;
    bool internal attempted;

    constructor(NFTAllowlistSale sale_) {
        sale = sale_;
    }

    function buy() external payable {
        sale.publicMint{value: msg.value}(1);
    }

    function onERC721Received(address, address, uint256, bytes calldata) external override returns (bytes4) {
        if (!attempted) {
            attempted = true;
            try sale.publicMint{value: sale.publicPrice()}(1) returns (uint256) {} catch {}
        }
        return IERC721Receiver.onERC721Received.selector;
    }

    receive() external payable {}
}

contract NFTAllowlistSaleTest is Test {
    uint256 internal constant MAX_SUPPLY = 10;
    uint256 internal constant ALLOWLIST_PRICE = 0.05 ether;
    uint256 internal constant PUBLIC_PRICE = 0.08 ether;
    uint256 internal constant MAX_PER_WALLET = 3;

    NFTAllowlistSale internal sale;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal dave = makeAddr("dave");
    address internal eve = makeAddr("eve");

    bytes32 internal aliceLeaf;
    bytes32 internal bobLeaf;
    bytes32 internal carolLeaf;
    bytes32 internal daveLeaf;
    bytes32 internal leftNode;
    bytes32 internal rightNode;

    function setUp() public {
        vm.deal(owner, 100 ether);
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(carol, 100 ether);
        vm.deal(dave, 100 ether);
        vm.deal(eve, 100 ether);

        sale = new NFTAllowlistSale(
            "Portfolio Collection",
            "PORT",
            MAX_SUPPLY,
            ALLOWLIST_PRICE,
            PUBLIC_PRICE,
            MAX_PER_WALLET,
            "ipfs://collection/",
            owner
        );

        aliceLeaf = sale.leafFor(alice);
        bobLeaf = sale.leafFor(bob);
        carolLeaf = sale.leafFor(carol);
        daveLeaf = sale.leafFor(dave);
        leftNode = _hashPair(aliceLeaf, bobLeaf);
        rightNode = _hashPair(carolLeaf, daveLeaf);

        vm.prank(owner);
        sale.setMerkleRoot(_hashPair(leftNode, rightNode));
    }

    function _hashPair(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a < b ? keccak256(abi.encodePacked(a, b)) : keccak256(abi.encodePacked(b, a));
    }

    function _aliceProof() internal view returns (bytes32[] memory proof) {
        proof = new bytes32[](2);
        proof[0] = bobLeaf;
        proof[1] = rightNode;
    }

    function _bobProof() internal view returns (bytes32[] memory proof) {
        proof = new bytes32[](2);
        proof[0] = aliceLeaf;
        proof[1] = rightNode;
    }

    function _setPhase(NFTAllowlistSale.SalePhase phase) internal {
        vm.prank(owner);
        sale.setSalePhase(phase);
    }

    function test_SaleStartsClosed() public {
        assertEq(uint256(sale.salePhase()), uint256(NFTAllowlistSale.SalePhase.Closed));

        vm.prank(alice);
        vm.expectRevert(NFTAllowlistSale.SaleNotOpen.selector);
        sale.allowlistMint{value: ALLOWLIST_PRICE}(1, _aliceProof());

        vm.prank(eve);
        vm.expectRevert(NFTAllowlistSale.SaleNotOpen.selector);
        sale.publicMint{value: PUBLIC_PRICE}(1);
    }

    function test_AllowlistedWalletCanMint() public {
        _setPhase(NFTAllowlistSale.SalePhase.Allowlist);
        assertTrue(sale.isAllowlisted(alice, _aliceProof()));
        assertTrue(sale.isAllowlisted(bob, _bobProof()));

        vm.prank(alice);
        uint256 firstTokenId = sale.allowlistMint{value: 2 * ALLOWLIST_PRICE}(2, _aliceProof());

        assertEq(firstTokenId, 1);
        assertEq(sale.balanceOf(alice), 2);
        assertEq(sale.ownerOf(1), alice);
        assertEq(sale.ownerOf(2), alice);
        assertEq(sale.totalMinted(), 2);
        assertEq(sale.mintedByWallet(alice), 2);
        assertEq(address(sale).balance, 2 * ALLOWLIST_PRICE);
        assertEq(sale.tokenURI(1), "ipfs://collection/1");
    }

    function test_NonAllowlistedWalletIsRejected() public {
        _setPhase(NFTAllowlistSale.SalePhase.Allowlist);
        assertFalse(sale.isAllowlisted(eve, _aliceProof()));

        vm.prank(eve);
        vm.expectRevert(NFTAllowlistSale.NotAllowlisted.selector);
        sale.allowlistMint{value: ALLOWLIST_PRICE}(1, _aliceProof());
    }

    function test_PublicMintOpensToEveryone() public {
        _setPhase(NFTAllowlistSale.SalePhase.Public);

        vm.prank(eve);
        uint256 firstTokenId = sale.publicMint{value: PUBLIC_PRICE}(1);

        assertEq(firstTokenId, 1);
        assertEq(sale.ownerOf(1), eve);
        assertEq(address(sale).balance, PUBLIC_PRICE);
    }

    function test_WalletLimitAppliesAcrossPhases() public {
        _setPhase(NFTAllowlistSale.SalePhase.Allowlist);
        vm.prank(alice);
        sale.allowlistMint{value: 2 * ALLOWLIST_PRICE}(2, _aliceProof());

        _setPhase(NFTAllowlistSale.SalePhase.Public);
        vm.prank(alice);
        vm.expectRevert(NFTAllowlistSale.WalletLimitExceeded.selector);
        sale.publicMint{value: 2 * PUBLIC_PRICE}(2);

        vm.prank(alice);
        sale.publicMint{value: PUBLIC_PRICE}(1);
        assertEq(sale.balanceOf(alice), 3);
    }

    function test_IncorrectPaymentIsRejected() public {
        _setPhase(NFTAllowlistSale.SalePhase.Public);

        vm.prank(eve);
        vm.expectRevert(NFTAllowlistSale.IncorrectPayment.selector);
        sale.publicMint{value: PUBLIC_PRICE - 1}(1);

        vm.prank(eve);
        vm.expectRevert(NFTAllowlistSale.IncorrectPayment.selector);
        sale.publicMint{value: PUBLIC_PRICE + 1}(1);
    }

    function test_OwnerWithdrawsProceeds() public {
        _setPhase(NFTAllowlistSale.SalePhase.Allowlist);
        vm.prank(alice);
        sale.allowlistMint{value: 2 * ALLOWLIST_PRICE}(2, _aliceProof());

        _setPhase(NFTAllowlistSale.SalePhase.Public);
        vm.prank(eve);
        sale.publicMint{value: PUBLIC_PRICE}(1);

        uint256 expected = 2 * ALLOWLIST_PRICE + PUBLIC_PRICE;
        uint256 ownerBalanceBefore = owner.balance;

        vm.prank(owner);
        uint256 amount = sale.withdrawProceeds();

        assertEq(amount, expected);
        assertEq(owner.balance, ownerBalanceBefore + expected);
        assertEq(address(sale).balance, 0);
    }

    function test_ConstructorRejectsInvalidSettings() public {
        vm.expectRevert(NFTAllowlistSale.InvalidSupply.selector);
        new NFTAllowlistSale("X", "X", 0, ALLOWLIST_PRICE, PUBLIC_PRICE, 1, "", owner);

        vm.expectRevert(NFTAllowlistSale.InvalidPrice.selector);
        new NFTAllowlistSale("X", "X", 10, 0, PUBLIC_PRICE, 1, "", owner);

        vm.expectRevert(NFTAllowlistSale.InvalidWalletLimit.selector);
        new NFTAllowlistSale("X", "X", 10, ALLOWLIST_PRICE, PUBLIC_PRICE, 0, "", owner);

        vm.expectRevert(NFTAllowlistSale.InvalidWalletLimit.selector);
        new NFTAllowlistSale("X", "X", 10, ALLOWLIST_PRICE, PUBLIC_PRICE, 11, "", owner);
    }

    function test_OnlyOwnerCanConfigureAndWithdraw() public {
        bytes memory unauthorized = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, eve);

        vm.prank(eve);
        vm.expectRevert(unauthorized);
        sale.setSalePhase(NFTAllowlistSale.SalePhase.Public);

        vm.prank(eve);
        vm.expectRevert(unauthorized);
        sale.setMerkleRoot(bytes32(uint256(1)));

        vm.prank(eve);
        vm.expectRevert(unauthorized);
        sale.setBaseURI("ipfs://other/");

        vm.prank(eve);
        vm.expectRevert(unauthorized);
        sale.withdrawProceeds();
    }

    function test_ZeroQuantityIsRejected() public {
        _setPhase(NFTAllowlistSale.SalePhase.Public);
        vm.prank(eve);
        vm.expectRevert(NFTAllowlistSale.ZeroQuantity.selector);
        sale.publicMint{value: 0}(0);
    }

    function test_SupplyCapIsEnforced() public {
        NFTAllowlistSale smallSale =
            new NFTAllowlistSale("Small", "SMALL", 3, ALLOWLIST_PRICE, PUBLIC_PRICE, 3, "", owner);
        vm.prank(owner);
        smallSale.setSalePhase(NFTAllowlistSale.SalePhase.Public);

        vm.prank(alice);
        smallSale.publicMint{value: 3 * PUBLIC_PRICE}(3);

        vm.prank(bob);
        vm.expectRevert(NFTAllowlistSale.SupplyExceeded.selector);
        smallSale.publicMint{value: PUBLIC_PRICE}(1);
    }

    function test_RootRotationInvalidatesOldProof() public {
        assertTrue(sale.isAllowlisted(alice, _aliceProof()));

        vm.prank(owner);
        sale.setMerkleRoot(bytes32(uint256(123)));
        assertFalse(sale.isAllowlisted(alice, _aliceProof()));

        vm.prank(owner);
        sale.setMerkleRoot(bytes32(0));
        assertFalse(sale.isAllowlisted(alice, _aliceProof()));
    }

    function test_WithdrawRejectsEmptyBalance() public {
        vm.prank(owner);
        vm.expectRevert(NFTAllowlistSale.NoProceeds.selector);
        sale.withdrawProceeds();
    }

    function test_ReentrantBuyerOnlyMintsOnce() public {
        _setPhase(NFTAllowlistSale.SalePhase.Public);
        ReentrantBuyer buyer = new ReentrantBuyer(sale);
        vm.deal(address(buyer), 1 ether);

        buyer.buy{value: PUBLIC_PRICE}();

        assertEq(sale.balanceOf(address(buyer)), 1);
        assertEq(sale.totalMinted(), 1);
        assertEq(sale.mintedByWallet(address(buyer)), 1);
    }

    function testFuzz_PublicMintQuantityAndPayment(uint256 quantity) public {
        quantity = bound(quantity, 1, MAX_PER_WALLET);
        _setPhase(NFTAllowlistSale.SalePhase.Public);

        vm.prank(eve);
        uint256 firstTokenId = sale.publicMint{value: quantity * PUBLIC_PRICE}(quantity);

        assertEq(firstTokenId, 1);
        assertEq(sale.balanceOf(eve), quantity);
        assertEq(sale.totalMinted(), quantity);
        assertEq(address(sale).balance, quantity * PUBLIC_PRICE);
    }
}
