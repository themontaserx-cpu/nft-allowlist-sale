// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {MerkleProof} from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";

/// @title NFTAllowlistSale
/// @notice ERC-721 sale with closed, Merkle allowlist, and public phases.
contract NFTAllowlistSale is ERC721, Ownable, ReentrancyGuard {
    enum SalePhase {
        Closed,
        Allowlist,
        Public
    }

    uint256 public immutable maxSupply;
    uint256 public immutable allowlistPrice;
    uint256 public immutable publicPrice;
    uint256 public immutable maxPerWallet;

    SalePhase public salePhase;
    bytes32 public merkleRoot;
    uint256 public totalMinted;
    mapping(address => uint256) public mintedByWallet;

    string private _baseTokenURI;

    error InvalidSupply();
    error InvalidPrice();
    error InvalidWalletLimit();
    error SaleNotOpen();
    error NotAllowlisted();
    error ZeroQuantity();
    error WalletLimitExceeded();
    error SupplyExceeded();
    error IncorrectPayment();
    error NoProceeds();
    error TransferFailed();

    event SalePhaseUpdated(SalePhase phase);
    event MerkleRootUpdated(bytes32 root);
    event BaseURIUpdated(string baseURI);
    event AllowlistMinted(address indexed buyer, uint256 quantity, uint256 firstTokenId);
    event PublicMinted(address indexed buyer, uint256 quantity, uint256 firstTokenId);
    event ProceedsWithdrawn(address indexed owner, uint256 amount);

    constructor(
        string memory name_,
        string memory symbol_,
        uint256 maxSupply_,
        uint256 allowlistPrice_,
        uint256 publicPrice_,
        uint256 maxPerWallet_,
        string memory baseURI_,
        address initialOwner
    ) ERC721(name_, symbol_) Ownable(initialOwner) {
        if (maxSupply_ == 0) revert InvalidSupply();
        if (allowlistPrice_ == 0 || publicPrice_ == 0) revert InvalidPrice();
        if (maxPerWallet_ == 0 || maxPerWallet_ > maxSupply_) {
            revert InvalidWalletLimit();
        }

        maxSupply = maxSupply_;
        allowlistPrice = allowlistPrice_;
        publicPrice = publicPrice_;
        maxPerWallet = maxPerWallet_;
        _baseTokenURI = baseURI_;
        salePhase = SalePhase.Closed;
    }

    function setSalePhase(SalePhase phase) external onlyOwner {
        salePhase = phase;
        emit SalePhaseUpdated(phase);
    }

    function setMerkleRoot(bytes32 root) external onlyOwner {
        merkleRoot = root;
        emit MerkleRootUpdated(root);
    }

    function setBaseURI(string calldata baseURI_) external onlyOwner {
        _baseTokenURI = baseURI_;
        emit BaseURIUpdated(baseURI_);
    }

    function leafFor(address account) public pure returns (bytes32) {
        return keccak256(bytes.concat(keccak256(abi.encode(account))));
    }

    function isAllowlisted(address account, bytes32[] calldata proof) public view returns (bool) {
        return merkleRoot != bytes32(0) && MerkleProof.verify(proof, merkleRoot, leafFor(account));
    }

    function allowlistMint(uint256 quantity, bytes32[] calldata proof)
        external
        payable
        nonReentrant
        returns (uint256 firstTokenId)
    {
        if (salePhase != SalePhase.Allowlist) revert SaleNotOpen();
        if (!isAllowlisted(msg.sender, proof)) revert NotAllowlisted();

        firstTokenId = _mint(quantity, allowlistPrice);
        emit AllowlistMinted(msg.sender, quantity, firstTokenId);
    }

    function publicMint(uint256 quantity) external payable nonReentrant returns (uint256 firstTokenId) {
        if (salePhase != SalePhase.Public) revert SaleNotOpen();

        firstTokenId = _mint(quantity, publicPrice);
        emit PublicMinted(msg.sender, quantity, firstTokenId);
    }

    function withdrawProceeds() external onlyOwner nonReentrant returns (uint256 amount) {
        amount = address(this).balance;
        if (amount == 0) revert NoProceeds();

        (bool success,) = owner().call{value: amount}("");
        if (!success) revert TransferFailed();

        emit ProceedsWithdrawn(owner(), amount);
    }

    function _mint(uint256 quantity, uint256 price) internal returns (uint256 firstTokenId) {
        if (quantity == 0) revert ZeroQuantity();
        if (mintedByWallet[msg.sender] + quantity > maxPerWallet) {
            revert WalletLimitExceeded();
        }
        if (totalMinted + quantity > maxSupply) revert SupplyExceeded();
        if (msg.value != quantity * price) revert IncorrectPayment();

        firstTokenId = totalMinted + 1;
        totalMinted += quantity;
        mintedByWallet[msg.sender] += quantity;

        for (uint256 i = 0; i < quantity; i++) {
            _safeMint(msg.sender, firstTokenId + i);
        }
    }

    function _baseURI() internal view override returns (string memory) {
        return _baseTokenURI;
    }
}
