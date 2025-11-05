// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract dulieuiot {
    struct DuLieuCamBien {
        uint256 nhietDo;
        uint256 doAm;
        uint256 doPH;
        uint256 thoiGianGhiNhan;
        address thietBi;
    }
    mapping(uint256 => DuLieuCamBien[]) public dsDuLieuTheoSanPham;
    event DuLieuMoi(uint256 maSanPham, address thietBi, uint256 thoiGian);

    // Ghi dữ liệu cảm biến mới vào blockchain
    function ghiDuLieu(
        uint256 maSanPham,
        uint256 nhietDo,
        uint256 doAm,
        uint256 doPH
    ) public {
        DuLieuCamBien memory moi = DuLieuCamBien({
            nhietDo: nhietDo,
            doAm: doAm,
            doPH: doPH,
            thoiGianGhiNhan: block.timestamp,
            thietBi: msg.sender
        });

        dsDuLieuTheoSanPham[maSanPham].push(moi);
        emit DuLieuMoi(maSanPham, msg.sender, block.timestamp);
    }

    // Lấy tổng số bản ghi dữ liệu cho 1 sản phẩm
    function soBanGhi(uint256 maSanPham) public view returns (uint256) {
        return dsDuLieuTheoSanPham[maSanPham].length;
    }

    // Xem 1 bản ghi cụ thể của sản phẩm
    function xemDuLieu(uint256 maSanPham, uint256 index) public view returns (
        uint256 nhietDo,
        uint256 doAm,
        uint256 doPH,
        uint256 thoiGian,
        address thietBi
    ) {
        DuLieuCamBien memory d = dsDuLieuTheoSanPham[maSanPham][index];
        return (d.nhietDo, d.doAm, d.doPH, d.thoiGianGhiNhan, d.thietBi);
    }
}
