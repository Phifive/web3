// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

contract CreatorArtwork is Ownable {
    struct Artwork {
        uint256 id;
        address creator;
        string name;
        string description;
        string image;
        uint256 price;
        uint256 likes;
        uint256 timestamp;
    }

    uint256 private nextArtworkId;
    mapping(uint256 => Artwork) private artworks;
    mapping(address => uint256[]) private creatorArtworks;

    event ArtworkCreated(uint256 id, address indexed creator, string name, uint256 price);
    event ArtworkUpdated(uint256 id, string name, uint256 price);
    event ArtworkLiked(uint256 id, uint256 likes);

    constructor() {}

    function createArtwork(
        string memory _name,
        string memory _description,
        string memory _image,
        uint256 _price
    ) public {
        require(bytes(_name).length > 0, "Artwork name required");
        require(_price > 0, "Price must be > 0");

        uint256 artworkId = ++nextArtworkId;
        artworks[artworkId] = Artwork({
            id: artworkId,
            creator: msg.sender,
            name: _name,
            description: _description,
            image: _image,
            price: _price,
            likes: 0,
            timestamp: block.timestamp
        });
        creatorArtworks[msg.sender].push(artworkId);

        emit ArtworkCreated(artworkId, msg.sender, _name, _price);
    }

    function updateArtwork(uint256 _id, string memory _name, uint256 _price) public {
        Artwork storage art = artworks[_id];
        require(art.creator == msg.sender, "Not your artwork");
        art.name = _name;
        art.price = _price;
        emit ArtworkUpdated(_id, _name, _price);
    }

    function likeArtwork(uint256 _id) public {
        require(_id > 0 && _id <= nextArtworkId, "Invalid artwork ID");
        artworks[_id].likes += 1;
        emit ArtworkLiked(_id, artworks[_id].likes);
    }

    function getArtwork(uint256 _id) public view returns (Artwork memory) {
        return artworks[_id];
    }

    function getArtworksByCreator(address _creator) public view returns (Artwork[] memory) {
        uint256[] memory ids = creatorArtworks[_creator];
        Artwork[] memory results = new Artwork[](ids.length);
        for (uint256 i = 0; i < ids.length; i++) {
            results[i] = artworks[ids[i]];
        }
        return results;
    }

    function getAllArtworks() public view returns (Artwork[] memory) {
        Artwork[] memory list = new Artwork[](nextArtworkId);
        for (uint256 i = 1; i <= nextArtworkId; i++) {
            list[i - 1] = artworks[i];
        }
        return list;
    }
}
