# LiteRoom Studio for iPad (RAW & Canon CR2 Photo Editor)

Ứng dụng chỉnh sửa & quản lý ảnh hàng loạt trên **iPad** lấy cảm hứng từ **Adobe Lightroom** (tinh gọn, tốc độ cao, không rườm rà, tập trung 100% vào hậu kỳ nhiếp ảnh thực tế).

## Tính năng nổi bật

- **Đọc trực tiếp Canon `.CR2`, `.CR3` & mọi định dạng RAW 16-bit** (`.DNG`, `.NEF`, `.ARW`, `.RAF`, `.ORF`, `.RW2`, `.PEF`...) bằng `CIRAWFilter` + GPU Metal (`RGBAh` 16-bit float), cứu sáng vùng cháy (Highlight Headroom Recovery) và cân bằng trắng Kelvin trực tiếp trên dữ liệu cảm biến.
- **Nhập & Quản lý hàng loạt nhiều ảnh cùng lúc**:
  - Nhập nhiều file `.CR2` / RAW từ ứng dụng **Tệp (Files) / Đầu đọc thẻ nhớ SD USB-C**.
  - Nhập nguyên **Thư mục** ảnh từ thẻ nhớ.
  - Nhập nhiều ảnh từ **Thư viện Ảnh iPad** (giữ nguyên file RAW `.CR2`/`.DNG` gốc không bị nén về JPEG).
  - Gắn cờ chọn (**Pick**), xếp hạng **1–5 Sao**, lọc nhanh **RAW / CR2**, **Đã gắn cờ**, **Đã chỉnh sửa**.
- **Đồng bộ chỉnh sửa hàng loạt (Copy / Paste / Batch Sync & Batch Preset)**:
  - Chỉnh 1 ảnh mẫu rồi **Đồng bộ (Sync)** sang 10, 50 hoặc 100+ ảnh cùng lúc (cho phép tùy chọn nhóm thông số cần đồng bộ, giữ nguyên bố cục cắt riêng từng ảnh).
  - Thanh **Filmstrip** ngay dưới màn hình chỉnh sửa giúp chọn nhiều ảnh và bấm **Đồng bộ** tức thì.
- **Đầy đủ bộ công cụ chỉnh sửa cốt lõi của Lightroom**:
  - **Histogram RGB thời gian thực** & thông số **EXIF** (Máy ảnh, Ống kính, Tiêu cự, Khẩu độ, Tốc độ, ISO, MP).
  - **Ánh sáng (Light)**: Auto Tone 1 chạm, Exposure (`±5 EV`), Contrast, Highlights, Shadows, Whites, Blacks.
  - **Tone Curve**: Đường cong 5 điểm kéo trực tiếp trên kênh `RGB`, `Đỏ`, `Xanh lá`, `Xanh dương`.
  - **Màu sắc & Cân bằng trắng**: Preset WB theo máy/RAW, Temp (K), Tint, Vibrance, Saturation, Chế độ Đen Trắng (B&W).
  - **Bảng trộn màu HSL 8 kênh**: Chỉnh riêng Hue / Saturation / Luminance cho 8 dải màu (`Đỏ`, `Cam - da người`, `Vàng`, `Lá`, `Ngọc`, `Lam`, `Tím`, `Hồng`).
  - **Color Grading (Split Toning)**: Phối màu Vùng tối & Vùng sáng + Balance.
  - **Chi tiết & Hiệu ứng**: Texture, Clarity, Dehaze, Sharpening + Radius, Khử nhiễu RAW (Luminance NR & Color NR), Post-Crop Vignette, Film Grain, Matte Fade.
  - **Cắt & Xoay (Crop & Geometry)**: Tỉ lệ `Gốc`, `Tự do`, `3:2`, `4:3`, `16:9`, `4:5`, `1:1`, Xoay 90°, Lật ngang/dọc, Cân đường chân trời (`±45°` tự động cắt khít không viền đen).
  - **So sánh Trước / Sau**: Chế độ kéo thanh chia đôi màn hình (**Split Before/After**) hoặc nhấn giữ ảnh để xem ảnh gốc.
- **Xuất ảnh hàng loạt chất lượng cao**:
  - Xuất `JPEG 95%`, `JPEG 80%`, `PNG` hoặc `TIFF 16-bit` giữ nguyên EXIF vào **Thư viện Ảnh iPad** hoặc ra bất kỳ **Thư mục Tệp / USB / Thẻ nhớ** nào.

## Tải file `.ipa` và cài lên iPad

1. Vào mục **Releases** (hoặc tab **Actions** -> bản build mới nhất) của repository này để tải file **`LiteRoom-iPad-unsigned.ipa`**.
2. Cài đặt file `.ipa` lên iPad thông qua công cụ sideload bạn đang dùng:
   - **Sideloadly** / **AltStore** / **SideStore** (dùng Apple ID cá nhân miễn phí)
   - **TrollStore** / **Feather** / **ESign** / **Scarlet**
