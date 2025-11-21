// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/*
MarketplaceWithLandingIntegration.sol

Features:
- List / Buy (fixed price)
- Auction (bid / finalize / cancel)
- Uses LandingPageNFT.getNFTInfo(...) as fallback for price & creator
- Supports ERC-2981 royalties; fallback to creator cut bps
- Pull payment pattern
- Requires approval at listing/auction creation time
- Pausable + ReentrancyGuard
- Anti-sniping: extend auction when bid within window
*/

import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Address.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/interfaces/IERC2981.sol";

interface ILandingPageNFT {
    function ownerOf(uint256 tokenId) external view returns (address);

    function getNFTInfo(uint256 tokenId)
        external
        view
        returns (
            string memory nameToken,
            string memory tokenURI_,
            string memory description,
            uint256 price,
            address creator,
            address ownerAddr
        );

    function isApprovedForAll(address owner, address operator) external view returns (bool);
}

contract MarketplaceNFT is ReentrancyGuard, Pausable, Ownable {
    using Address for address payable;

    /* ---------------------------
       Structs & Storage
    ---------------------------- */
    struct Listing {
        address seller;
        address nftAddress;
        uint256 tokenId;
        uint256 price; // if 0 => use landingPage price at buy time
        bool active;
    }

    struct Auction {
        address seller;
        address nftAddress;
        uint256 tokenId;
        uint256 minPrice;
        uint256 highestBid;
        address highestBidder;
        uint256 startTime;
        uint256 endTime;
        bool settled;
    }

    // Fees (bps)
    uint96 public platformFeeBps; // e.g. 250 = 2.5%
    address public feeRecipient;

    // Fallback creator cut when ERC-2981 not present (bps)
    uint96 public fallbackCreatorCutBps; // e.g. 500 = 5%

    // Auction behavior
    uint96 public minIncrementBps = 500; // default 5%
    uint256 public timeExtensionWindow = 120; // seconds before end to trigger extension
    uint256 public timeExtensionSeconds = 120; // extend by this many seconds

    uint256 private _listingIdTracker;
    uint256 private _auctionIdTracker;

    mapping(uint256 => Listing) public listings;   // listingId => Listing
    mapping(uint256 => Auction) public auctions;   // auctionId => Auction

    mapping(address => uint256) public pendingWithdrawals;

    /* ---------------------------
       Events
    ---------------------------- */
    event ItemListed(uint256 indexed listingId, address indexed seller, address indexed nftAddress, uint256 tokenId, uint256 priceUsed);
    event ListingCancelled(uint256 indexed listingId);
    event ListingUpdated(uint256 indexed listingId, uint256 newPrice);
    event ItemSold(uint256 indexed listingId, address indexed buyer, uint256 price);

    event AuctionCreated(uint256 indexed auctionId, address indexed seller, address indexed nftAddress, uint256 tokenId, uint256 minPrice, uint256 startTime, uint256 endTime);
    event BidPlaced(uint256 indexed auctionId, address indexed bidder, uint256 amount);
    event AuctionFinalized(uint256 indexed auctionId, address indexed winner, uint256 amount);
    event AuctionCancelled(uint256 indexed auctionId);

    event Withdrawn(address indexed user, uint256 amount);

    /* ---------------------------
       Constructor
    ---------------------------- */
    constructor(address _feeRecipient, uint96 _platformFeeBps, uint96 _fallbackCreatorCutBps)
    {
        require(_feeRecipient != address(0), "Invalid feeRecipient");
        require(_platformFeeBps <= 10000, "Invalid platform fee");
        require(_fallbackCreatorCutBps <= 10000, "Invalid creator cut");
        feeRecipient = _feeRecipient;
        platformFeeBps = _platformFeeBps;
        fallbackCreatorCutBps = _fallbackCreatorCutBps;
    }

    /* ---------------------------
       Admin
    ---------------------------- */
    function setPlatformFee(uint96 _bps) external onlyOwner {
        require(_bps <= 10000, "Invalid bps");
        platformFeeBps = _bps;
    }

    function setFeeRecipient(address _recipient) external onlyOwner {
        require(_recipient != address(0), "Zero address");
        feeRecipient = _recipient;
    }

    function setFallbackCreatorCut(uint96 _bps) external onlyOwner {
        require(_bps <= 10000, "Invalid bps");
        fallbackCreatorCutBps = _bps;
    }

    function setMinIncrementBps(uint96 _bps) external onlyOwner {
        require(_bps <= 10000, "Invalid bps");
        minIncrementBps = _bps;
    }

    function setAuctionExtension(uint256 _window, uint256 _extendSeconds) external onlyOwner {
        timeExtensionWindow = _window;
        timeExtensionSeconds = _extendSeconds;
    }

    function pauseMarketplace() external onlyOwner {
        _pause();
    }

    function unpauseMarketplace() external onlyOwner {
        _unpause();
    }

    /* ---------------------------
       Listings (fixed-price)
    ---------------------------- */
    /// @notice List an NFT. Must be owner and marketplace must be approved (getApproved OR isApprovedForAll)
    function listItem(address nftAddress, uint256 tokenId, uint256 price) external whenNotPaused nonReentrant returns (uint256) {
        IERC721 nft = IERC721(nftAddress);
        address owner = nft.ownerOf(tokenId);
        require(owner == msg.sender, "Not owner");

        // require approved now to avoid failed transfer at buy time
        bool approvedForToken = (nft.getApproved(tokenId) == address(this));
        bool approvedForAll = nft.isApprovedForAll(msg.sender, address(this));
        require(approvedForToken || approvedForAll, "Marketplace not approved");

        _listingIdTracker++;
        uint256 listingId = _listingIdTracker;

        listings[listingId] = Listing({
            seller: msg.sender,
            nftAddress: nftAddress,
            tokenId: tokenId,
            price: price,
            active: true
        });

        // event priceUsed: if price==0 try landing getNFTInfo for display
        uint256 priceUsed = price;
        try ILandingPageNFT(nftAddress).getNFTInfo(tokenId) returns (string memory, string memory, string memory, uint256 p, address, address) {
            if (priceUsed == 0) priceUsed = p;
        } catch { }

        emit ItemListed(listingId, msg.sender, nftAddress, tokenId, priceUsed);
        return listingId;
    }

    function cancelListing(uint256 listingId) external whenNotPaused nonReentrant {
        Listing storage l = listings[listingId];
        require(l.active, "Not active");
        require(l.seller == msg.sender, "Not seller");
        l.active = false;
        emit ListingCancelled(listingId);
    }

    function updateListingPrice(uint256 listingId, uint256 newPrice) external whenNotPaused nonReentrant {
        Listing storage l = listings[listingId];
        require(l.active, "Not active");
        require(l.seller == msg.sender, "Not seller");
        l.price = newPrice;
        emit ListingUpdated(listingId, newPrice);
    }

    /// @notice Buy item by listingId. If listing.price == 0 then try landing price.
    function buyItem(uint256 listingId) external payable whenNotPaused nonReentrant {
        Listing storage l = listings[listingId];
        require(l.active, "Not active");

        IERC721 nft = IERC721(l.nftAddress);
        address currentOwner = nft.ownerOf(l.tokenId);
        require(currentOwner == l.seller, "Seller not owner");

        uint256 salePrice = l.price;
        if (salePrice == 0) {
            // try to read from landing contract getNFTInfo
            try ILandingPageNFT(l.nftAddress).getNFTInfo(l.tokenId) returns (string memory, string memory, string memory, uint256 p, address, address) {
                salePrice = p;
            } catch {
                revert("No price set");
            }
        }

        require(msg.value == salePrice, "Incorrect ETH sent");

        // mark inactive before transfers
        l.active = false;

        // calculate fees & royalties (ERC-2981 then fallback)
        (uint256 platformFee, uint256 royaltyAmount, address royaltyReceiver) = _calcFeesAndRoyaltiesWithLandingFallback(l.nftAddress, l.tokenId, salePrice);

        uint256 sellerProceeds = salePrice - platformFee - royaltyAmount;

        if (platformFee > 0) pendingWithdrawals[feeRecipient] += platformFee;
        if (royaltyAmount > 0 && royaltyReceiver != address(0)) pendingWithdrawals[royaltyReceiver] += royaltyAmount;
        pendingWithdrawals[l.seller] += sellerProceeds;

        // Transfer NFT (will revert if approval revoked)
        nft.safeTransferFrom(l.seller, msg.sender, l.tokenId);

        emit ItemSold(listingId, msg.sender, salePrice);
    }

    /* ---------------------------
       Auction flow
    ---------------------------- */
    function createAuction(address nftAddress, uint256 tokenId, uint256 minPrice, uint256 durationSeconds) external whenNotPaused nonReentrant returns (uint256) {
        require(durationSeconds >= 60, "Duration too short");
        IERC721 nft = IERC721(nftAddress);
        address owner = nft.ownerOf(tokenId);
        require(owner == msg.sender, "Not owner");

        // require approval to avoid failed transfer at finalize
        bool approvedForToken = (nft.getApproved(tokenId) == address(this));
        bool approvedForAll = nft.isApprovedForAll(msg.sender, address(this));
        require(approvedForToken || approvedForAll, "Marketplace not approved");

        _auctionIdTracker++;
        uint256 id = _auctionIdTracker;

        uint256 start = block.timestamp;
        uint256 endt = block.timestamp + durationSeconds;

        auctions[id] = Auction({
            seller: msg.sender,
            nftAddress: nftAddress,
            tokenId: tokenId,
            minPrice: minPrice,
            highestBid: 0,
            highestBidder: address(0),
            startTime: start,
            endTime: endt,
            settled: false
        });

        emit AuctionCreated(id, msg.sender, nftAddress, tokenId, minPrice, start, endt);
        return id;
    }

    function placeBid(uint256 auctionId) external payable whenNotPaused nonReentrant {
        Auction storage a = auctions[auctionId];
        require(a.startTime > 0, "Auction not exist");
        require(block.timestamp >= a.startTime && block.timestamp < a.endTime, "Not in auction period");
        require(msg.sender != a.seller, "Seller cannot bid");
        uint256 bidAmount = msg.value;
        require(bidAmount > 0, "Bid must be >0");

        uint256 minRequired;
        if (a.highestBid == 0) {
            minRequired = a.minPrice;
        } else {
            uint256 inc = (a.highestBid * minIncrementBps) / 10000;
            minRequired = a.highestBid + inc;
        }

        require(bidAmount >= minRequired, "Bid too low");

        // refund previous highest via pendingWithdrawals
        if (a.highestBidder != address(0)) {
            pendingWithdrawals[a.highestBidder] += a.highestBid;
        }

        a.highestBid = bidAmount;
        a.highestBidder = msg.sender;

        // Anti-sniping: extend if bid within extension window
        if (a.endTime > block.timestamp && a.endTime - block.timestamp <= timeExtensionWindow) {
            a.endTime = block.timestamp + timeExtensionSeconds;
        }

        emit BidPlaced(auctionId, msg.sender, bidAmount);
    }

    function finalizeAuction(uint256 auctionId) external whenNotPaused nonReentrant {
        Auction storage a = auctions[auctionId];
        require(a.startTime > 0, "Auction not exist");
        require(block.timestamp >= a.endTime, "Auction not ended");
        require(!a.settled, "Already settled");

        a.settled = true;

        IERC721 nft = IERC721(a.nftAddress);
        address ownerNow = nft.ownerOf(a.tokenId);
        require(ownerNow == a.seller, "Seller no longer owner");

        if (a.highestBidder == address(0)) {
            // no bids
            emit AuctionFinalized(auctionId, address(0), 0);
            return;
        }

        uint256 finalPrice = a.highestBid;

        // calc fees/royalties
        (uint256 platformFee, uint256 royaltyAmount, address royaltyReceiver) = _calcFeesAndRoyaltiesWithLandingFallback(a.nftAddress, a.tokenId, finalPrice);
        uint256 sellerProceeds = finalPrice - platformFee - royaltyAmount;

        if (platformFee > 0) pendingWithdrawals[feeRecipient] += platformFee;
        if (royaltyAmount > 0 && royaltyReceiver != address(0)) pendingWithdrawals[royaltyReceiver] += royaltyAmount;
        pendingWithdrawals[a.seller] += sellerProceeds;

        // transfer NFT to winner
        nft.safeTransferFrom(a.seller, a.highestBidder, a.tokenId);

        emit AuctionFinalized(auctionId, a.highestBidder, finalPrice);
    }

    function cancelAuction(uint256 auctionId) external whenNotPaused nonReentrant {
        Auction storage a = auctions[auctionId];
        require(a.startTime > 0, "Auction not exist");
        require(a.seller == msg.sender || msg.sender == owner(), "Only seller or owner");
        require(!a.settled, "Already settled");

        // refund highest bidder
        if (a.highestBidder != address(0)) {
            pendingWithdrawals[a.highestBidder] += a.highestBid;
        }

        a.settled = true;
        emit AuctionCancelled(auctionId);
    }

    /* ---------------------------
       Withdraw (pull pattern)
    ---------------------------- */
    function withdraw() external nonReentrant {
        uint256 amount = pendingWithdrawals[msg.sender];
        require(amount > 0, "No funds");
        pendingWithdrawals[msg.sender] = 0;
        payable(msg.sender).sendValue(amount);
        emit Withdrawn(msg.sender, amount);
    }

    /* ---------------------------
       Internal: fees & royalty calc with LandingPage fallback
    ---------------------------- */
    function _calcFeesAndRoyaltiesWithLandingFallback(address nftAddress, uint256 tokenId, uint256 amount) internal view returns (uint256 platformFee, uint256 royaltyAmount, address royaltyReceiver) {
        platformFee = (amount * platformFeeBps) / 10000;

        // try ERC-2981 first
        try IERC2981(nftAddress).royaltyInfo(tokenId, amount) returns (address receiver, uint256 royalty) {
            royaltyReceiver = receiver;
            royaltyAmount = royalty;
            return (platformFee, royaltyAmount, royaltyReceiver);
        } catch {
            // not supported or failed
        }

        // fallback: try landing contract getNFTInfo to obtain creator
        royaltyAmount = 0;
        royaltyReceiver = address(0);

        try ILandingPageNFT(nftAddress).getNFTInfo(tokenId) returns (string memory, string memory, string memory, uint256, address creatorAddr, address) {
            if (creatorAddr != address(0) && fallbackCreatorCutBps > 0) {
                royaltyReceiver = creatorAddr;
                royaltyAmount = (amount * fallbackCreatorCutBps) / 10000;
            }
        } catch {
            // ignore
        }

        return (platformFee, royaltyAmount, royaltyReceiver);
    }

    /* ---------------------------
       Views
    ---------------------------- */
    function getListing(uint256 listingId) external view returns (Listing memory) {
        return listings[listingId];
    }

    function getAuction(uint256 auctionId) external view returns (Auction memory) {
        return auctions[auctionId];
    }
}
