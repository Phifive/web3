// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Counters.sol";

/**
 * @title CreatorLeaderboard
 * @notice Quản lý bảng xếp hạng người sáng tạo dựa trên nhiều chỉ số.
 */
contract CreatorLeaderboard is AccessControl {
    using Counters for Counters.Counter;

    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

    Counters.Counter private _creatorIdCounter;

    uint256 public wRevenue;
    uint256 public wFollowers;
    uint256 public wWorks;
    uint256 public wFloor;
    uint256 public maxTopK;

    struct Creator {
        uint256 id;
        address creatorAddress;
        uint256 totalRevenue;
        uint256 followers;
        uint256 numWorks;
        uint256 floorPrice;
        uint256 score;
    }

    mapping(uint256 => Creator) public creators;
    mapping(address => uint256) public addressToId;
    uint256[] public topCreators;

    event CreatorAdded(uint256 indexed id, address indexed creator);
    event MetricsUpdated(uint256 indexed id, uint256 score);
    event LeaderboardUpdated();

    constructor(
        uint256 _wRevenue,
        uint256 _wFollowers,
        uint256 _wWorks,
        uint256 _wFloor,
        uint256 _maxTopK
    ) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ADMIN_ROLE, msg.sender);

        wRevenue = _wRevenue;
        wFollowers = _wFollowers;
        wWorks = _wWorks;
        wFloor = _wFloor;
        maxTopK = _maxTopK;

        _creatorIdCounter.increment();
    }

    /**
     * @notice Thêm hoặc cập nhật thông tin người sáng tạo
     */
    function addOrUpdateCreator(
        address creatorAddr,
        uint256 totalRevenue,
        uint256 followers,
        uint256 numWorks,
        uint256 floorPrice
    ) public onlyRole(ADMIN_ROLE) {
        uint256 id = addressToId[creatorAddr];

        // Nếu người sáng tạo chưa tồn tại → thêm mới
        if (id == 0) {
            id = _creatorIdCounter.current();
            creators[id] = Creator({
                id: id,
                creatorAddress: creatorAddr,
                totalRevenue: totalRevenue,
                followers: followers,
                numWorks: numWorks,
                floorPrice: floorPrice,
                score: 0
            });

            addressToId[creatorAddr] = id;
            _creatorIdCounter.increment();

            emit CreatorAdded(id, creatorAddr);
        } else {
            // Nếu đã tồn tại → cập nhật chỉ số
            updateMetrics(id, totalRevenue, followers, numWorks, floorPrice);
        }

        // Cập nhật điểm số mới
        uint256 score = calculateScore(id);
        creators[id].score = score;
        emit MetricsUpdated(id, score);

        updateLeaderboard(id);
    }

    /**
     * @notice Hàm nội bộ cập nhật các chỉ số của người sáng tạo
     */
    function updateMetrics(
        uint256 id,
        uint256 totalRevenue,
        uint256 followers,
        uint256 numWorks,
        uint256 floorPrice
    ) internal {
        Creator storage c = creators[id];
        c.totalRevenue = totalRevenue;
        c.followers = followers;
        c.numWorks = numWorks;
        c.floorPrice = floorPrice;
    }

    /**
     * @notice Tính điểm tổng hợp dựa trên trọng số
     */
    function calculateScore(uint256 id) internal view returns (uint256) {
        Creator memory c = creators[id];
        return
            (c.totalRevenue * wRevenue) +
            (c.followers * wFollowers) +
            (c.numWorks * wWorks) +
            (c.floorPrice * wFloor);
    }

    /**
     * @notice Cập nhật bảng xếp hạng top K người sáng tạo
     */
    function updateLeaderboard(uint256 id) internal {
        bool exists = false;
        for (uint256 i = 0; i < topCreators.length; i++) {
            if (topCreators[i] == id) {
                exists = true;
                break;
            }
        }

        if (!exists) {
            topCreators.push(id);
        }

        // Sắp xếp giảm dần theo score (bubble sort đơn giản)
        for (uint256 i = 0; i < topCreators.length; i++) {
            for (uint256 j = i + 1; j < topCreators.length; j++) {
                if (
                    creators[topCreators[j]].score >
                    creators[topCreators[i]].score
                ) {
                    uint256 temp = topCreators[i];
                    topCreators[i] = topCreators[j];
                    topCreators[j] = temp;
                }
            }
        }

        // Giới hạn top K
        if (topCreators.length > maxTopK) {
            topCreators.pop();
        }

        emit LeaderboardUpdated();
    }

    /**
     * @notice Lấy danh sách top người sáng tạo
     */
    function getTopCreators() external view returns (Creator[] memory) {
        uint256 count = topCreators.length;
        Creator[] memory list = new Creator[](count);
        for (uint256 i = 0; i < count; i++) {
            list[i] = creators[topCreators[i]];
        }
        return list;
    }
}
