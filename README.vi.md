# CLIProxyAPI + Oh My CPA cho Unraid

[English](README.md) · **Tiếng Việt**

Bộ template Docker cho Unraid kèm script cài đặt một lệnh, dành cho:

| Ứng dụng | Image | Chức năng |
| --- | --- | --- |
| **CLIProxyAPI** (CPA) | `eceasy/cli-proxy-api` | Cổng AI (AI gateway): cung cấp API tương thích OpenAI / Claude / Gemini / Responses, dựa trên các tài khoản OAuth của bạn (Codex, Claude Code, Gemini CLI, Antigravity, Copilot, Kimi...) và các API key |
| **Oh My CPA** (OMC) | `wiziscool/oh-my-cpa` | Giao diện web quản trị cho CPA v8+: nhà cung cấp, đăng nhập OAuth, định tuyến, lịch sử request, thống kê chi phí, trình sửa config |

Cả hai dùng nguyên image gốc, không chỉnh sửa. Repo này chỉ bổ sung những gì Unraid cần:
template cho tab Docker, file config khởi tạo cho CPA ở lần chạy đầu, và các thiết lập mặc định an toàn.

```
AI client ──Bearer CPA_API_KEY──▶ CLIProxyAPI :8317 ──▶ OpenAI / Anthropic / Google ...
Trình duyệt ─────────────────────▶ Oh-My-CPA  :8318 ──management key──▶ CLIProxyAPI
```

## Cài đặt

### Cách A: một lệnh (khuyến nghị)

Trên máy Unraid (Terminal hoặc SSH, quyền root):

```bash
curl -fsSL https://raw.githubusercontent.com/nguyentrunghieu98/unraid-cliproxyapi/main/scripts/install.sh | bash -s -- --network cpa-net
```

Script cài đặt sẽ:

1. sinh management key cho CPA, một client API key và master key cho OMC, rồi lưu vào
   `/boot/config/plugins/unraid-cliproxyapi/keys.env` (nằm trên USB flash, nên được Flash Backup sao lưu kèm);
2. tạo Docker network (ở ví dụ trên là `cpa-net`) nếu chưa có, để OMC gọi CPA qua `http://CLIProxyAPI:8317`;
3. ghi hai template vào `templates-user` và tạo container bằng chính cơ chế dựng lệnh của Unraid:
   hai app hiện trong tab Docker như mọi app khác, có bật tự khởi động.

Tùy chọn:

- `--network NAME`: dùng một custom network có sẵn, ví dụ `appnet`. Nếu chọn `bridge` thì OMC gọi CPA qua IP của server.
- `--tz Asia/Ho_Chi_Minh`: múi giờ, mặc định lấy theo server.
- `--cpa-port 8317`, `--omc-port 8318`: đổi port trên host.
- `--force`: tạo lại container, giữ nguyên key và dữ liệu.

### Cách B: qua tab Docker

1. Docker → **Template repositories** → thêm `https://github.com/nguyentrunghieu98/unraid-cliproxyapi`, bấm Save.
2. Add Container → chọn template **CLIProxyAPI**: điền *Management key* (tạo bằng `openssl rand -hex 24`),
   có thể điền thêm *Client API key*, rồi bấm Apply.
3. Add Container → chọn template **Oh-My-CPA**: điền cùng management key ở trên, một *Master key*
   (`openssl rand -hex 32`), và địa chỉ CPA: `http://CLIProxyAPI:8317` nếu hai container chung một custom network,
   hoặc `http://IP_UNRAID:8317` nếu dùng bridge.

## Sử dụng

- Giao diện quản trị: `http://IP_UNRAID:8318/`, đăng nhập bằng **management key**.
- AI client: base URL `http://IP_UNRAID:8317/v1`, API key là **client API key**
  (xem trong `keys.env`, hoặc dòng `[unraid] Created ... Generated client API key` trong log của CPA).
- Tài khoản OAuth: thêm trong OMC (trang OAuth). Khi nhà cung cấp chuyển trình duyệt về một địa chỉ
  `localhost:<port>/...callback` và trang không mở được, hãy copy nguyên URL trên thanh địa chỉ
  rồi dán lại vào giao diện quản trị.

```bash
curl http://IP_UNRAID:8317/v1/chat/completions \
  -H "Authorization: Bearer $CPA_API_KEY" -H "Content-Type: application/json" \
  -d '{"model":"gpt-5","messages":[{"role":"user","content":"xin chào"}]}'
```

## Cách template CPA hoạt động

CPA không chịu khởi động nếu thiếu file config, và nếu config thiếu `server.port` thì nó lắng nghe
trên một port ngẫu nhiên. Vì vậy ở lần chạy đầu, phần *Post Arguments* của template ghi ra
`/data/config.yaml` với nội dung:

```yaml
config-version: 8
server: {port: 8317}
management: {allow-remote: true, disable-control-panel: true}
access: {api-keys: ["<client key>"]}
oauth: {auth-dir: /data/auths}
observability: {usage: {usage-statistics-enabled: true, redis-usage-queue-retention-seconds: 60}}
```

YAML được viết dạng một dòng (flow style) là có chủ ý: Unraid gộp các khoảng trắng liên tiếp trong
lệnh `docker run` mà nó sinh ra, nên YAML thụt lề sẽ bị hỏng. Bước khởi tạo này không chạy lại khi file
đã tồn tại. Sau đó bạn sửa config trong OMC (mục Config) hoặc sửa trực tiếp
`/mnt/user/appdata/cli-proxy-api/config.yaml` (CPA tự nạp lại khi file thay đổi).

Health check dùng `perl` gọi tới `/healthz`, vì Unraid xóa ký tự `<` và `>` khỏi các trường template
trông giống HTML, nên không dùng được kiểu chuyển hướng `/dev/tcp` của bash.

## Giao diện tiếng Việt (image tùy chọn)

Giao diện Oh My CPA gốc có tiếng Trung, tiếng Anh và tiếng Mã Lai. Repo này build image
`ghcr.io/nguyentrunghieu98/oh-my-cpa-vi`: **giữ nguyên bản phát hành gốc**, chỉ thêm bản dịch tiếng Việt
([`oh-my-cpa-vi/`](oh-my-cpa-vi)), chọn **Tiếng Việt** trong menu ngôn ngữ.

- Một [workflow](.github/workflows/oh-my-cpa-vi.yml) kiểm tra upstream mỗi 6 giờ và tự build lại khi có
  bản phát hành mới hoặc bản dịch thay đổi, nên tab Docker vẫn báo cập nhật như bình thường.
- Câu nào upstream thêm hoặc sửa sau khi dịch sẽ tạm hiện tiếng Anh, build không bị lỗi vì chúng.
  Nếu build thất bại, image cũ vẫn được giữ nguyên.
- Cách dùng: sửa container Oh-My-CPA, đổi *Repository* thành `ghcr.io/nguyentrunghieu98/oh-my-cpa-vi:latest`
  (có thể đặt *Default language* là `vi`). Khi upstream có sẵn tiếng Việt thì đổi lại về
  `wiziscool/oh-my-cpa:latest`.

## Lưu ý bảo mật

- **Không bao giờ để trống `access.api-keys`**: khi đó CPA cho bất kỳ ai gọi `/v1` mà không cần key.
- OMC chạy ở container khác nên cần `management.allow-remote: true`. Các lệnh quản trị vẫn bắt buộc
  có management key. Đừng mở port 8317 ra internet nếu không có reverse proxy và TLS.
- OMC chạy với quyền `99:100` (nobody:users), hệ thống file gốc chỉ đọc, bỏ toàn bộ capability.
  Trình tự cập nhật bên trong app (cần Docker socket) bị tắt: hãy cập nhật từ tab Docker.
- Nếu đặt sau SWAG / NPM / Traefik, hãy điền *Public URL* (`https://...`) và *Trusted proxy CIDRs* trong template OMC.

## Sao lưu

| Đường dẫn | Nội dung |
| --- | --- |
| `/boot/config/plugins/unraid-cliproxyapi/keys.env` | ba key (mất `OMCPA_MASTER_KEY` thì OMC không đọc lại được các secret đã lưu) |
| `/mnt/user/appdata/cli-proxy-api/` | `config.yaml`, `auths/` (token OAuth) |
| `/mnt/user/appdata/oh-my-cpa/` | `oh-my-cpa.db` (SQLite WAL: dừng container trước, hoặc dùng plugin sao lưu appdata) |

## Gỡ cài đặt

```bash
docker rm -f Oh-My-CPA CLIProxyAPI
rm /boot/config/plugins/dockerMan/templates-user/my-{CLIProxyAPI,Oh-My-CPA}.xml
sed -i '/^\(CLIProxyAPI\|Oh-My-CPA\)\( \|$\)/d' /var/lib/docker/unraid-autostart
# dữ liệu, chỉ xóa khi không cần nữa:
# rm -rf /mnt/user/appdata/{cli-proxy-api,oh-my-cpa} /boot/config/plugins/unraid-cliproxyapi
```

## Ghi nhận

[CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) của router-for-me ·
[Oh My CPA](https://github.com/WizisCool/oh-my-cpa) của WizisCool (MIT, icon lấy từ repo của dự án).
Repo này là bản đóng gói không chính thức cho Unraid, giấy phép MIT.
