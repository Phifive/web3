// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
contract sangiaodichnongsan {
    address public chuSoHuu;
    constructor(){
        chuSoHuu = msg.sender;
    }
    //Trạng thái đơn hàng
    enum TrangThaiDonHang {DangChoThanhToan, DangGiaoHang, Dahoantat}
    //Thông tin sản phẩm được rau bán
    struct SanPham{
        uint256 maSanPham;
        address nguoiBan;
        uint256 giaBan;
        bool daBan;
    }
    //Thông tin đơn hàng đã được mua
    struct DonHang{
        uint256 maSanPham;
        address nguoiMua;
        address nguoiBan;
        uint256 gia;
        TrangThaiDonHang trangThai;
    }
    //Danh sách sản phẩm đang rao bán
    mapping (uint256 => SanPham) public danhSachSanPham;
    //Danh sách đơn hàng đã mua
    mapping (uint256 => DonHang) public donHangDaMua;
    //Đăng bán sản phẩm mới
    event sanPhamDuocDangBan(uint256 maSanPham, uint256 gia, address nguoiBan);
    //Sản phẩm được mua
    event sanPhamDuocMua(uint256 maSanPham, address nguoiMua);
    //Trạng thái đơn hàng
    event TrangThaiDonHangCapNhat(uint256 maSanPham, TrangThaiDonHang trangThaiMoi);
    //Hàm đăng bán sản phẩm
    function dangBanSanPham( uint256 maSanPham, uint256 giaBan) public {
        require(giaBan > 0, "Gia ban phai lon hon 0");
        require(danhSachSanPham[maSanPham].giaBan == 0, "San pham da dang ban");
        danhSachSanPham[maSanPham] = SanPham ({
            maSanPham: maSanPham,
            nguoiBan: msg.sender,
            giaBan: giaBan,
            daBan: false
        });
        emit sanPhamDuocDangBan(maSanPham, giaBan, msg.sender);
    }
    //Hàm mua sản phẩm
    function muaSanPham(uint256 maSanPham) public  payable {
        SanPham storage sp = danhSachSanPham[maSanPham];
        require(!sp.daBan, "San pham da duoc ban");
        require(msg.value == sp.giaBan, "So tien gui khong dung voi gia ban");
        //Đánh dấu sản phẩm đã bán
        sp.daBan = true;
        //Thông tin đơn hàng
        donHangDaMua[maSanPham] = DonHang({
            maSanPham: maSanPham,
            nguoiMua: msg.sender,
            nguoiBan: sp.nguoiBan,
            gia: msg.value,
            trangThai: TrangThaiDonHang.DangChoThanhToan
        });
        emit sanPhamDuocMua(maSanPham, msg.sender);
    }
    //Cập nhật trạng thái đơn hàng
    function capNhatTrangThaiDonHang(uint256 maSanPham, TrangThaiDonHang trangThaiMoi) public {
        DonHang storage don = donHangDaMua[maSanPham];
        require(msg.sender == don.nguoiBan || msg.sender == chuSoHuu, "Chi nguoi ban hoac admin moi duoc cap nhat");
        require(uint(trangThaiMoi) > uint(don.trangThai), "Chi duoc cap nhat tien trinh");
        don.trangThai = trangThaiMoi;
        
        if(trangThaiMoi == TrangThaiDonHang.Dahoantat){
            payable (don.nguoiBan).transfer(don.gia);
        }
        emit TrangThaiDonHangCapNhat(maSanPham, trangThaiMoi);
    }
    //Tra cứu đơn hàng đã mua
    function xemDonHang(uint256 maSanPham) public view returns (
        address nguoiMua,
        address nguoiBan,
        uint256 gia,
        TrangThaiDonHang trangThai
    ){
        DonHang memory d = donHangDaMua[maSanPham];
        return (d.nguoiMua, d.nguoiBan, d.gia, d.trangThai);
    }
}