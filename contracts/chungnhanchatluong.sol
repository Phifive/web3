// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract chungnhanchatluong {
    address public chuSoHuu;
    constructor(){
        chuSoHuu = msg.sender;
    }
    struct ChungNhan{
        string tenDonViCap;
        string loaiChungNhan;
        uint256 thoiGianCap;
        string thongTinBoSung;
        bool hopLe;
    }
    mapping (uint256 => ChungNhan) public dsChungNhan;
    mapping (uint256 => bool) public daChungNhan;
    event chungNhanMoi(uint256 maSanPham, string tenDonViCap);
    function capChungNhan(
        uint256 maSanPham,
        string memory tenDonViCap,
        string memory loaiChungNhan,
        string memory thongTinBoSung
    ) public  {
        require(!daChungNhan[maSanPham], "San pham da duoc chung nhan");
        dsChungNhan[maSanPham] = ChungNhan({
            tenDonViCap: tenDonViCap,
            loaiChungNhan: loaiChungNhan,
            thoiGianCap: block.timestamp,
            thongTinBoSung: thongTinBoSung,
            hopLe: true 
        });
        daChungNhan[maSanPham] = true; 
        emit chungNhanMoi(maSanPham, tenDonViCap);
    }
    //Hàm xác minh chứng nhận còn hiệu lực
    function kiemTraHopLe(uint256 maSanPham) public view returns (bool){
        return dsChungNhan[maSanPham].hopLe;
    }
    //Hàm tra cứu chi tiết chứng nhận của một sản phẩm
    function xemChungNhan(uint256 maSanPham) public view returns (string memory, string memory, uint256, string memory, bool) {
        ChungNhan memory cn = dsChungNhan[maSanPham];
        return (
            cn.tenDonViCap,
            cn.loaiChungNhan,
            cn.thoiGianCap,
            cn.thongTinBoSung,
            cn.hopLe 
            
        );
    }
    //Hàm thu hồi chứng nhận đã cắp - chỉ chủ sở hửu mới có thể thực hiện
    function thuHoiChungNhan(uint256 maSanPham) public {
        require(msg.sender == chuSoHuu, "Chi chu so huu moi duoc thu hoi");
        require(daChungNhan[maSanPham], "San pham chua co chung nhan");
        dsChungNhan[maSanPham].hopLe = false;
    }
}