// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

contract LandingPageNFT is ERC721URIStorage, Ownable {
    using Counters for Counters.Counter;
    Counters.Counter private _tokenIds;

    // Marketplace được auto approve
    address public marketplaceAddress;

    // Lưu creator của NFT
    mapping(uint256 => address) private _creators;

    // Lưu thông tin NFT (full info)
    struct NFTInfo {
        string nameToken;
        string tokenURI;   // IPFS CID hoặc hash
        string description;
        uint256 price;     // price in wei
    }
    mapping(uint256 => NFTInfo) private _nftInfos;

    // Events
    event TokenMinted(uint256 indexed tokenId, string tokenURI, address marketplace);
    event TokenSent(uint256 indexed tokenId, address indexed from, address indexed to);
    event TokenBurned(uint256 indexed tokenId, address indexed owner);
    event TokenUpdated(uint256 indexed tokenId, string tokenURI, uint256 price);

    constructor(address _marketplace) ERC721("LandingPageNFT", "LPNFT") {
        marketplaceAddress = _marketplace;
    }

    /*** MINT NFT đơn giản (giống mintToken) ***/
    function mintToken(string memory newTokenURI) public returns (uint256) {
        _tokenIds.increment();
        uint256 newTokenId = _tokenIds.current();

        _mint(msg.sender, newTokenId);
        _creators[newTokenId] = msg.sender;

        // Lưu metadata tối giản
        _nftInfos[newTokenId] = NFTInfo({
            nameToken: "",
            tokenURI: newTokenURI,
            description: "",
            price: 0
        });

        _setTokenURI(newTokenId, newTokenURI);

        if (!isApprovedForAll(msg.sender, marketplaceAddress)) {
            setApprovalForAll(marketplaceAddress, true);
        }

        emit TokenMinted(newTokenId, newTokenURI, marketplaceAddress);
        return newTokenId;
    }

    /*** MINT NFT với full info ***/
    function mintFullNFT(
        string memory nameToken,
        string memory tokenURI_,
        string memory description,
        uint256 price
    ) public returns (uint256) {
        _tokenIds.increment();
        uint256 newTokenId = _tokenIds.current();

        _mint(msg.sender, newTokenId);
        _creators[newTokenId] = msg.sender;

        _nftInfos[newTokenId] = NFTInfo({
            nameToken: nameToken,
            tokenURI: tokenURI_,
            description: description,
            price: price
        });

        _setTokenURI(newTokenId, tokenURI_);

        if (!isApprovedForAll(msg.sender, marketplaceAddress)) {
            setApprovalForAll(marketplaceAddress, true);
        }

        emit TokenMinted(newTokenId, tokenURI_, marketplaceAddress);
        return newTokenId;
    }

    /*** UPDATE NFT (chỉ owner hoặc approved) ***/
    function updateNFT(
        uint256 tokenId,
        string memory tokenURI_,
        uint256 price
    ) public {
        require(_isApprovedOrOwner(msg.sender, tokenId), "Not owner nor approved");
        NFTInfo storage info = _nftInfos[tokenId];
        info.tokenURI = tokenURI_;
        info.price = price;

        _setTokenURI(tokenId, tokenURI_);
        emit TokenUpdated(tokenId, tokenURI_, price);
    }

    /*** SEND NFT ***/
    function sendNFT(address to, uint256 tokenId) public {
        require(_isApprovedOrOwner(msg.sender, tokenId), "Not owner nor approved");
        address from = ownerOf(tokenId);
        _transfer(from, to, tokenId);
        emit TokenSent(tokenId, from, to);
    }

    /*** BURN NFT ***/
    function burnNFT(uint256 tokenId) public {
        require(_isApprovedOrOwner(msg.sender, tokenId), "Not owner nor approved");
        address ownerAddr = ownerOf(tokenId);
        _burn(tokenId);
        delete _creators[tokenId];
        delete _nftInfos[tokenId];
        emit TokenBurned(tokenId, ownerAddr);
    }

    /*** VIEW NFT info ***/
    function getNFTInfo(uint256 tokenId) public view returns (
        string memory nameToken,
        string memory tokenURI_,
        string memory description,
        uint256 price,
        address creator,
        address ownerAddr
    ) {
        require(_exists(tokenId), "Token does not exist");
        NFTInfo memory info = _nftInfos[tokenId];
        return (info.nameToken, info.tokenURI, info.description, info.price, _creators[tokenId], ownerOf(tokenId));
    }

    /*** VIEW tổng số NFT mint ***/
    function totalMinted() public view returns (uint256) {
        return _tokenIds.current();
    }
}
