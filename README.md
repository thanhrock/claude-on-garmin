# Claude on Garmin (prototype)

Hiển thị usage limit của tài khoản Claude (cửa sổ 5 giờ và 7 ngày) trên đồng hồ Garmin.

Dự án cá nhân, không chính thức; không liên kết với Anthropic hay Garmin. "Claude" và "Garmin" là nhãn hiệu của chủ sở hữu tương ứng.

```
Claude Code CLI ──statusLine──> pc/statusline.ps1 ──PUT──> relay ──GET──> điện thoại (Garmin Connect) ──> đồng hồ
```

| Thư mục | Nội dung |
|---|---|
| `pc/` | Script statusLine (PowerShell) đọc `rate_limits` và đẩy lên relay |
| `relay/` | `local-relay.ps1` để thử trên máy; `worker.js` để triển khai lên Cloudflare Workers |
| `watch/` | App Connect IQ (Monkey C): glance + màn hình chính + cập nhật nền 5 phút |
| `setup.ps1` | Tạo token ngẫu nhiên, ghi cấu hình cho PC và đồng hồ |

## Trạng thái

- Đã chạy thử: `statusline.ps1` → `local-relay.ps1` → `GET` (kể cả từ chối sai token, giới hạn tần suất đẩy).
- Đã biên dịch: app đồng hồ build thành công bằng SDK 9.3.0 cho cả 27 mẫu trong `manifest.xml` (Forerunner 965, fenix 6X Pro, 7, 8, 9, E và vívoactive 4, 5, 6). Bản phát hành của từng mẫu nằm trong `watch/bin/devices/<mẫu>/ClaudeOnGarmin.prg`.
- Chưa chạy: app đồng hồ trên simulator và trên đồng hồ thật. Trên máy này Smart App Control của Windows chặn `shell.exe` của SDK (file không có chữ ký số), nên `monkeydo` và lệnh Run của VS Code báo "Unable to connect to simulator".
- `worker.js`: logic đã qua 15/15 phép thử trong trình duyệt với KV giả lập. Đã triển khai lên Cloudflare Workers với KV namespace `claude-usage` (binding `USAGE`) và hai secret. Đã thử qua HTTPS: `statusline.ps1` ghi được, token đọc lấy lại đúng số liệu, sai token bị từ chối.

## Yêu cầu

- Gói Claude Pro, Max hoặc Ultra, và **Claude Code chạy trong terminal**. App Claude Desktop không chạy statusLine nên không cấp số liệu.
- Đồng hồ Garmin hỗ trợ Connect IQ 3.2 trở lên, ghép với điện thoại có Garmin Connect.

## 1. Phần PC

Chạy một lần (đã chạy sẵn trong thư mục này):

```powershell
.\setup.ps1
```

Lệnh in ra đoạn `statusLine` để dán vào `%USERPROFILE%\.claude\settings.json`. Sau đó mỗi lần Claude Code trả lời, dòng trạng thái hiện dạng `5h 24% (2h12m) | 7d 41% (3d3h)` và số liệu được đẩy lên relay.

Trên máy này, ba file `statusline.ps1`, `push-usage.ps1` và `config.json` đã được chép sang `%USERPROFILE%\.claude\usage-meter\`, và `%USERPROFILE%\.claude\settings.json` trỏ `statusLine` tới bản đó. Khi sửa script trong `pc/`, chép lại sang thư mục ấy.

Script chỉ đẩy khi phần trăm (làm tròn) thay đổi, tối đa một lần mỗi 60 giây, và nhắc lại mỗi 15 phút. Trạng thái và log nằm ở `%LOCALAPPDATA%\ClaudeOnGarmin\`.

### macOS

Thư mục `mac/` có bản bash tương đương (`statusline.sh`, `push-usage.sh`) và `install.sh`. Cần `jq` và `curl` trên Mac. Chép ba file đó cùng `pc/config.json` sang Mac vào một thư mục, rồi chạy:

```bash
bash install.sh
```

Script cài vào `~/.claude/usage-meter/` và trỏ `statusLine` trong `~/.claude/settings.json` sang Usage Meter. Nếu trước đó đã có `statusLine` khác (ví dụ của Orca), lệnh cũ được lưu thành `previous-statusline.sh` và vẫn chạy với cùng dữ liệu vào; kết quả của nó hiện bên dưới dòng usage. Cài đặt gốc nằm ở `settings.json.bak`. Nếu công cụ kia ghi lại `statusLine` của nó, chạy lại `bash install.sh`.

Script được gọi qua `/bin/bash` vì macOS gắn cờ cách ly lên file giải nén từ zip tải về và không cho chạy trực tiếp. Bản Mac chưa được chạy thử trọn vẹn (máy phát triển là Windows, không có bash hay jq).

### Nhiều máy, nhiều tài khoản

Mỗi máy đẩy số liệu kèm một nhãn nguồn, đặt bằng trường `source` trong `config.json` (chữ, số, `-` hoặc `_`, tối đa 12 ký tự; mặc định `PC` trên Windows và `MAC` trên macOS). Trên Windows có thể đặt bằng `.\setup.ps1 -Source TEN`.

Relay giữ riêng bản số liệu của từng nguồn và trả về tất cả trong mảng `sources`. Trên đồng hồ mỗi nguồn là một trang (nút Up/Down hoặc vuốt để chuyển), nhãn hiện ở dòng đầu; glance hiện nguồn đang gần giới hạn nhất. Hai máy dùng chung một tài khoản nên đặt cùng nhãn; máy đẩy sau sẽ ghi đè trong nhãn đó.

Một nguồn ngừng đẩy sẽ tự biến mất sau 8 ngày. Nguồn mới xuất hiện trong phản hồi của relay sau tối đa khoảng một phút, do độ trễ đồng bộ của Cloudflare KV. `relay/local-relay.ps1` chưa hỗ trợ nhiều nguồn.

## 2. Relay

**Thử trên máy** (chỉ simulator truy cập được):

```powershell
.\relay\local-relay.ps1
```

**Dùng thật** (đồng hồ bắt buộc HTTPS): triển khai `relay/worker.js` lên Cloudflare Workers.

1. Tạo một KV namespace và gắn vào Worker với tên binding `USAGE`.
2. Thêm hai secret `WRITE_TOKEN` và `READ_TOKEN`, lấy giá trị từ `pc/config.json`.
3. Trỏ PC và đồng hồ sang URL của Worker:

```powershell
.\setup.ps1 -RelayUrl https://ten-worker.ten-ban.workers.dev
```

Có thể dán code vào dashboard Cloudflare, hoặc dùng `wrangler deploy` với `relay/wrangler.toml`.

## 3. App đồng hồ

1. Cài Java, VS Code, extension **Monkey C**, rồi dùng SDK Manager tải Connect IQ SDK và thiết bị của bạn.
2. Developer key đã được tạo ở `%USERPROFILE%\.garmin-ciq\developer_key.der` và VS Code đã trỏ tới nó (`monkeyC.developerKeyPath`). Giữ file này: mọi bản cập nhật của app phải ký bằng cùng một key.
3. Mở thư mục `watch/` trong VS Code. Nếu đồng hồ của bạn chưa có trong `manifest.xml`, thêm bằng `Monkey C: Edit Products`.
4. Chạy simulator (F5). Để simulator gọi được relay local, bỏ chọn **Settings > Use Device HTTPS Requirements**.
5. Cài lên đồng hồ: `Monkey C: Build for Device`, chép file `.prg` vào `GARMIN/APPS` qua USB.

Bản sideload không sửa được cài đặt trong Garmin Connect, nên URL và token được ghi sẵn vào `watch/resources/settings/properties.xml` bởi `setup.ps1`. Chạy lại `setup.ps1 -RelayUrl ...` rồi build lại khi đổi relay.

Mở app một lần trên đồng hồ để đăng ký cập nhật nền. Nhấn Select/Start để tải lại ngay.

## 4. Cài qua Connect IQ Store (bản beta, không cần cáp)

Dùng khi máy tính không nhận đồng hồ qua USB.

```powershell
.\setup.ps1 -ForStore
```

Lệnh này để trống URL relay và token trong app, vì gói tải lên Store không nên chứa bí mật. Sau đó xuất gói bằng `Monkey C: Export Project` (hoặc `monkeyc -e`), kết quả mẫu nằm ở `watch/bin/store/UsageMeter.iq`.

1. Đăng nhập `apps-developer.garmin.com`, tải file `.iq` lên và đánh dấu là bản beta.
2. Cài app từ trang beta bằng tài khoản Garmin đã tải lên; app về đồng hồ ở lần đồng bộ kế tiếp.
3. Trong Connect IQ trên điện thoại, mở cài đặt của app và nhập **Relay URL** cùng **Read token** (giá trị `relayUrl` và `readToken` trong `pc/config.json`).

Bản beta 0.1.0 đã được tải lên với tên "Usage Meter (beta)" (trạng thái lúc tải lên: App pending). Ảnh bìa và ảnh minh họa màn hình nằm trong `watch/store-assets/`; ảnh màn hình là hình vẽ lại bố cục, không phải ảnh chụp từ đồng hồ.

Để quay lại bản sideload có sẵn URL và token, chạy lại `.\setup.ps1` không kèm `-ForStore`.

## 5. Mặt đồng hồ (Usage Meter Face)

Thư mục `face/` là một app loại watch face, hiển thị giờ, ngày, pin, nhịp tim, số bước và phần trăm usage ngay trên mặt đồng hồ. Có bốn kiểu, chọn trong cài đặt (trên điện thoại hoặc trong menu cài đặt của mặt đồng hồ):

| Kiểu | Mô tả |
|---|---|
| Paper | Nền kem, chữ có chân, thanh usage nằm ngang |
| Orbit | Nền tối, usage là vòng cung quanh viền |
| Terminal | Nền tối, chữ pixel, thanh usage chia 10 nấc |
| Dial | Nền kem, kim analog, đồng hồ đo nửa vòng |

![Bốn kiểu mặt đồng hồ](face/preview/faces.png)

- **Thiết bị:** chỉ các mẫu có màn tròn 454 x 454 (Forerunner 965/970/570 47mm, Venu 3, Venu 4 45mm, epix Pro 51mm, fenix 8/9 47mm), vì phông và bố cục được dựng cho đúng độ phân giải đó.
- **Số liệu:** dịch vụ nền gọi relay 5 phút một lần (mặt đồng hồ không tự gọi mạng được). Cài đặt `Usage window shown` chọn cửa sổ 5 giờ hay 7 ngày; `Source label` chọn nguồn, để trống thì hiện nguồn đang gần giới hạn nhất.
- **Chế độ luôn bật (AMOLED):** chỉ vẽ giờ và phần trăm bằng nét mờ trên nền đen, vị trí dịch nhẹ mỗi phút; kiểu Dial chỉ vẽ hai kim mảnh.
- **Phông:** Newsreader và Silkscreen (giấy phép SIL OFL, file gốc và giấy phép ở `face/fonts-src/`), chuyển thành phông bitmap bằng `face/tools/make-fonts.ps1`.
- **Xem trước trên PC:** `face/tools/preview.ps1` vẽ lại bốn kiểu bằng đúng phông và tọa độ của mã đồng hồ, ghi ra `face/preview/`. Đây là bản mô phỏng; nét vẽ thật trên đồng hồ có thể khác đôi chút. Khi sửa `face/source/FaceDraw.mc` phải sửa cả phần tương ứng trong script này.

Hình sao trang trí là hình vẽ bằng mã, không phải logo của Claude.

Mã dùng chung giữa widget và mặt đồng hồ (gọi relay, lưu trữ, dịch vụ nền) nằm ở `shared/`.

## Giấy phép

Mã nguồn phát hành theo giấy phép MIT, xem [LICENSE](LICENSE). Giấy phép này không cấp quyền gì đối với các nhãn hiệu "Claude" và "Garmin".

## Giới hạn đã biết

- Số liệu chỉ mới khi Claude Code CLI đang được dùng; dòng cuối màn hình cho biết số liệu cũ bao lâu.
- Cập nhật nền của Garmin tối thiểu 5 phút một lần và cần điện thoại ở gần.
- Khi `resets_at` đã qua, đồng hồ tự hiển thị 0% cho cửa sổ đó cho tới khi có số liệu mới.
- `pc/config.json` và `watch/resources/settings/properties.xml` chứa token; không chia sẻ hai file này.
- Tên "Claude on Garmin" chỉ nên dùng cá nhân. "Claude" và "Garmin" là nhãn hiệu; đổi tên trước khi phát hành công khai.
