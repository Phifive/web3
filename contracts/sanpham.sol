// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Counters.sol";
import "@openzeppelin/contracts/utils/Strings.sol";

contract sanpham is AccessControl {
    using Counters for Counters.Counter;

    bytes32 public constant ORDER_MANAGER_ROLE = keccak256("ORDER_MANAGER_ROLE");

    Counters.Counter private _orderIds;

    enum OrderStatus { InProcess, Delivering, Delivered, Received, Complete, Canceled }

    struct Order {
        uint256 id;
        string fromCompanyId;
        string toCompanyId;
        string batchCode;
        uint256 quantity;
        string txHash;
        string shipCode;
        OrderStatus status;
        bool exists;
    }

    mapping(uint256 => Order) private orders;
    uint256[] private orderList;

    constructor(address admin) {
    address _admin = (admin == address(0)) ? msg.sender : admin;
    _grantRole(DEFAULT_ADMIN_ROLE, _admin);
    _grantRole(ORDER_MANAGER_ROLE, _admin);
}


    modifier orderExists(uint256 orderId) {
        require(orders[orderId].exists, "Order not found");
        _;
    }

    /// Tạo đơn hàng
    function createOrder(
        string calldata fromCompanyId,
        string calldata toCompanyId,
        string calldata batchCode,
        uint256 quantity,
        string calldata txHash
    ) external onlyRole(ORDER_MANAGER_ROLE) returns (string memory shipCode) {
        _orderIds.increment();
        uint256 newId = _orderIds.current();

        shipCode = string(
            abi.encodePacked("SHIP-", Strings.toString(newId))
        );

        orders[newId] = Order({
            id: newId,
            fromCompanyId: fromCompanyId,
            toCompanyId: toCompanyId,
            batchCode: batchCode,
            quantity: quantity,
            txHash: txHash,
            shipCode: shipCode,
            status: OrderStatus.InProcess,
            exists: true
        });

        orderList.push(newId);
    }

    /// Cập nhật trạng thái đơn hàng
    function updateOrderStatus(uint256 orderId, OrderStatus newStatus)
        external
        onlyRole(ORDER_MANAGER_ROLE)
        orderExists(orderId)
    {
        orders[orderId].status = newStatus;
    }

    /// Lấy thông tin một đơn
    function getOrder(uint256 orderId)
        external
        view
        orderExists(orderId)
        returns (Order memory)
    {
        return orders[orderId];
    }

    /// Lấy toàn bộ id đơn
    function getAllOrderIds() external view returns (uint256[] memory) {
        return orderList;
    }
}
