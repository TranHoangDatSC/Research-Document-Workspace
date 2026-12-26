# Hướng dẫn đọc lại hệ thống (không có Agent)

File này **chỉ lưu máy cục bộ** (đã gitignore — xem `.gitignore`), viết cho
chính người code tự đọc lại dự án khi không có AI agent hỗ trợ (máy mới,
mất mạng, hoặc đơn giản là muốn tự nắm lại toàn bộ trước khi sửa code).
Không commit lên repo chung.

`docs/architecture.md` đã có sẵn một bản tổng quan, nhưng viết từ giai đoạn
đầu (trước khi có AI hỏi đáp, đồ thị thực thể, multi-chat, trang quản trị) —
đọc nó cho sơ đồ Docker/storage, đọc file này cho phần còn lại.

## 1. Ứng dụng này làm gì

Research Document Workspace: web app quản lý tài liệu nghiên cứu — tải tệp
lên, trích xuất văn bản, gắn metadata, hỏi đáp bằng AI trên nội dung tài
liệu. Monolithic, 1 service `web` (FastAPI + Jinja2, render HTML phía máy
chủ, JS chỉ nâng cấp — tắt JS trang vẫn chạy được), 3 kho dữ liệu đi kèm:
PostgreSQL (có cấu trúc: tài khoản, dự án, danh sách tài liệu), MongoDB (bán
cấu trúc: metadata/tags/văn bản trích xuất/lịch sử chat, mỗi tài liệu một
document JSON không bắt buộc cùng khuôn), MinIO (phi cấu trúc: tệp gốc).

## 2. Thứ tự đọc code đề xuất

Đọc theo thứ tự này một lần là đủ nắm luồng chính, sau đó tra cứu theo nhu
cầu:

1. **`app/main.py`** — lắp router, middleware (đăng nhập, CSRF theo Origin,
   security header), lifespan (nạp cấu hình đã lưu vào `os.environ`).
2. **`app/auth.py`** + **`app/access.py`** — ký/kiểm tra cookie phiên đăng
   nhập (không lưu session server-side, chỉ ký HMAC), và `ContextVar` mang
   `user_id` hiện tại xuyên suốt một request để mọi query lọc đúng chủ sở
   hữu.
3. **`app/api/*.py`** (JSON, `/projects`, `/documents`, `/rag`) và
   **`app/ui/routes.py`** (HTML, `/ui/...`) — hai bộ route song song cho
   cùng nghiệp vụ: `api/` trả JSON cho `app.js` gọi AJAX, `ui/` trả HTML đầy
   đủ cho trường hợp không có JS. Cả hai đều gọi xuống cùng lớp `services/`.
4. **`app/services/*.py`** — nghiệp vụ thật: kiểm tra quyền, điều phối ghi
   nhiều kho, gọi AI. Đây là lớp nên đọc kỹ nhất khi cần hiểu "làm gì".
5. **`app/repositories/*.py`** — câu lệnh SQL/Mongo thuần, không có logic
   nghiệp vụ. Đọc khi cần biết chính xác dữ liệu lưu ở đâu/dạng gì.
6. **`app/domains/__init__.py`** + `app/domains/research/` — persona AI,
   tham số truy xuất (chunk size, ngưỡng điểm BM25...) theo từng "miền"
   (`APP_DOMAIN`). `app/domains/novel/` bị gitignore (riêng tư, không có
   trên máy khác trừ khi tự tạo).
7. **`app/rag.py`** — truy xuất: BM25 thuần Python (không vector DB, không
   embedding), cộng hai cách mở rộng ngữ cảnh: `expand_by_shared_terms`
   (graph-lite dùng chính chỉ mục BM25 làm đồ thị ẩn) và
   `expand_by_entity_graph` (đồ thị thực thể/quan hệ thật, xem mục 8).
8. **`app/llm.py`** — client gọi Gemini/OpenAI qua `urllib` thuần (không SDK
   ngoài). Xoay vòng key × model khi gặp 429/503. Đọc kỹ nếu cần thêm nhà
   cung cấp mới hoặc đổi cách xử lý lỗi.
9. **`app/graph.py`** — một lần gọi LLM mỗi tài liệu để rút thực thể/quan hệ
   (JSON có cấu trúc), lưu vào Mongo, dùng lại cho mục 7 và cho đồ thị gộp
   toàn dự án (`app/services/documents.py: project_entity_graph`).
10. **`app/media_ai.py`** — ảnh/âm thanh/video qua Gemini Files API (upload
    nguyên tệp lên Google, nhận lại văn bản). **Chỉ chạy được với Gemini**,
    không qua được `LLM_BASE_URL`/Ollama — xem mục 9.
11. **`app/settings.py`** — cầu nối `.env` ↔ Postgres (`app_settings`) ↔
    `os.environ`: admin đổi ở `/admin/settings` có hiệu lực ngay, không cần
    build lại container. Mọi nơi khác (`llm.py`, `domains/`, `media_ai.py`)
    vẫn chỉ đọc `os.environ` như cũ, không biết đến module này.
12. **`app/ratelimit.py`** — giới hạn tần suất trong RAM, một tiến trình
    (không chia sẻ nếu chạy nhiều worker — xem docstring).

## 3. Những quyết định dễ gây ngạc nhiên (đọc để khỏi đoán sai)

- **Không có migration schema**: `app/bootstrap.py` chạy `CREATE TABLE IF NOT
  EXISTS`/`ALTER TABLE ADD COLUMN IF NOT EXISTS` mỗi lần container khởi
  động — idempotent nhưng không có lịch sử migration kiểu Alembic.
- **Ghi 3 kho không phải transaction phân tán**: `services/documents.py`
  khi upload ghi Postgres → MinIO → Mongo theo thứ tự, lỗi giữa chừng thì
  dọn ngược lại (`compensate`) — đọc kỹ nếu sửa luồng upload/xóa.
- **AI phân tích tốn phí/quota không bao giờ tự động chạy** — chỉ chạy khi
  người dùng bấm nút rõ ràng ("Phân tích bằng AI", "Tạo đồ thị thực thể").
  Trích xuất văn bản thường (PDF, docx...) thì tự chạy vì rẻ/local. Nguyên
  tắc này lặp lại ở nhiều chỗ, đừng vô tình phá khi thêm tính năng mới.
- **`chat_id` bỏ trống ≠ tạo thread mới** — bỏ trống nghĩa là "tiếp tục
  thread gần nhất"; tạo thread mới phải truyền một `chat_id` chưa ai dùng
  (JS tự sinh UUID, hoặc sentinel `"new"` cho luồng không-JS).

## 4. Rủi ro: model bên thứ ba có thể dùng dữ liệu gì để huấn luyện?

Ứng dụng gửi dữ liệu thật của người dùng ra ngoài ở ba chỗ:

1. **Hỏi đáp AI** (`services/rag.py`): gửi toàn văn (hoặc đoạn trích BM25
   chọn ra) của tài liệu, câu hỏi, và tối đa 10 lượt hội thoại gần nhất.
2. **Tạo đồ thị thực thể** (`app/graph.py`): gửi tối đa 20.000 ký tự đầu của
   văn bản tài liệu.
3. **Phân tích media** (`app/media_ai.py`): gửi **nguyên tệp** ảnh/âm
   thanh/video lên Gemini Files API — đây là dữ liệu nhạy cảm nhất vì không
   chỉ là văn bản đã qua chọn lọc.

Theo hiểu biết chung về chính sách các nhà cung cấp (**tự kiểm tra lại điều
khoản hiện hành trước khi dùng cho dữ liệu nhạy cảm/nghiên cứu chưa công bố,
vì chính sách có thể đổi**):

- **Gemini API free tier** (không bật thanh toán): Google có quyền dùng nội
  dung gửi lên để cải thiện sản phẩm, có thể gồm việc dùng làm dữ liệu huấn
  luyện. Đây là lý do `media_ai.py`/`docs/security.md` đã ghi chú sẵn.
- **Gemini API trả phí** (bật billing, dùng qua Google Cloud/Vertex hoặc
  API key loại trả phí): theo chính sách công bố của Google, dữ liệu API trả
  phí không được dùng để huấn luyện mô hình theo mặc định — khác hẳn free
  tier.
- **OpenAI API** (platform.openai.com, trả theo token): theo chính sách
  công bố, mặc định **không** dùng dữ liệu API để huấn luyện (khác với
  ChatGPT bản free/Plus, nơi có tùy chọn bật/tắt chia sẻ dữ liệu huấn
  luyện riêng).

Tóm lại: rủi ro bị dùng để huấn luyện cao nhất khi dùng **Gemini free tier**,
thấp hơn nhiều khi chuyển sang **API trả phí** của Gemini hoặc OpenAI — dù
vậy dữ liệu vẫn rời khỏi máy chủ của mình và bên thứ ba vẫn có thể lưu log
phục vụ an toàn/gỡ lỗi trong một khoảng thời gian dù không dùng để train.

## 5. Nếu sau này lắp model nội bộ (Ollama) — khắc phục gì, còn hạn chế gì

Đúng, Ollama là công cụ chạy LLM nội bộ (tự host, không gọi ra ngoài). Từ
phiên làm việc đã thêm `LLM_BASE_URL` (xem `app/llm.py: _openai_base_url`),
việc lắp Ollama vào **chỉ cần cấu hình, không cần sửa code**: chọn Nhà cung
cấp = OpenAI trong `/admin/settings`, điền `LLM_BASE_URL=http://<máy>:11434/v1`,
vì Ollama nói cùng giao thức `chat/completions` với OpenAI.

**Khắc phục được:**
- Dữ liệu không rời khỏi hạ tầng tự quản lý — hết rủi ro bị nhà cung cấp
  ngoài dùng để huấn luyện (mục 4), phù hợp dữ liệu nghiên cứu nhạy cảm.
- Không tốn phí theo token, không phụ thuộc hạn mức/quota của bên ngoài.
- Vẫn hoạt động được khi mất kết nối ra Internet (miễn VPS/model vẫn chạy).

**Hạn chế vẫn còn:**
- Chất lượng mô hình mã nguồn mở tự host thường kém hơn các model biên giới
  (Gemini/GPT mới nhất) ở các tác vụ suy luận phức tạp, nhất là với cửa sổ
  ngữ cảnh dài (tài liệu nghiên cứu dài).
- Cần phần cứng đủ mạnh (RAM/VRAM) — VPS giá rẻ thường không có GPU, chạy
  CPU-only sẽ chậm rõ rệt, nhất là với tài liệu dài/nhiều người dùng cùng lúc.
- **Không thay được tính năng phân tích media** (`media_ai.py`): phần này
  hardcode gọi Gemini Files API riêng, không đi qua `LLM_PROVIDER`/
  `LLM_BASE_URL` — ảnh/âm thanh/video vẫn phải qua Gemini hoặc phải tự viết
  thêm đường gọi khác nếu muốn thay.
- Tự chịu trách nhiệm vận hành: cập nhật phiên bản model, không có bộ lọc
  an toàn nội dung sẵn có như các nhà cung cấp lớn, phải tự theo dõi
  tài nguyên máy khi model chạy.

## 6. Khi cần tra cứu nhanh

| Câu hỏi | Xem ở |
| --- | --- |
| Bảng/collection nào, trường gì | `app/bootstrap.py`, `app/repositories/*.py` |
| Endpoint nào, tham số gì | `docs/api.md`, `app/api/*.py` |
| Biến môi trường nào, mặc định gì | `.env.example`, `app/settings.py: KEYS` |
| Đã có test nào cho phần này chưa | `tests/unit/test_*.py` tên khớp module |
| Triển khai VPS thế nào | `docs/deploy-guide-bkns.md` (cũng gitignore) |
