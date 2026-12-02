# Ex05 - Kịch bản Shell Script vận hành & Smoke Test (compose-control.sh)

Thư mục này là `/quickbite-project/` của đề bài: [docker-compose.yml](docker-compose.yml) (PostgreSQL + backend Spring Boot build từ [backend/](backend/)), [.env.example](.env.example) và script [compose-control.sh](compose-control.sh).

## Cách dùng

```bash
cp .env.example .env            # điền mật khẩu
./compose-control.sh start      # up -d --build + kiểm tra sức khỏe
./compose-control.sh stop       # docker compose stop
./compose-control.sh clean      # docker compose down -v
```

## Luồng `start`

```mermaid
flowchart TB
  A["docker compose up -d --build"] --> B{"pg_isready mỗi 2s<br/>(timeout 10s)"}
  B -- "quá timeout" --> F
  B -- "accepting connections" --> C{"curl /actuator/health"}
  C -- "HTTP 200 và status UP" --> OK["In chữ xanh lá<br/>HỆ THỐNG QUICKBITE HOẠT ĐỘNG ỔN ĐỊNH!<br/>exit 0"]
  C -- "HTTP khác 200 / không phản hồi" --> F["In lỗi màu đỏ<br/>20 dòng log cuối của backend<br/>docker compose down, exit 1"]
  classDef g fill:#f1f5f9,stroke:#475569,color:#0f172a
  class A,B,C,OK,F g
```

Chi tiết:

- `pg_isready` chạy trong container `postgres` với `-h 127.0.0.1`. Khi khởi tạo lần đầu, Postgres chạy một server tạm chỉ nghe unix socket; kiểm tra qua TCP tránh báo sẵn sàng quá sớm.
- Sau khi DB sẵn sàng, script chờ JVM trả lời HTTP (tối đa `HEALTH_TIMEOUT`, mặc định 60s). Có phản hồi thì kết luận ngay theo mã HTTP: `200` + `"status":"UP"` là đạt, còn lại (ví dụ `503 DOWN`) là lỗi.
- Mọi đường lỗi đi qua hàm `fail`: in đỏ, `docker compose logs --tail 20 backend`, `docker compose down`, `exit 1`.

## Kết quả

Luồng thành công (exit code 0, dòng chữ xanh lá):

![control_success](control_success.png)

Test bẫy lỗi: sửa `DB_PASS` trong `.env` thành `wrong_password` rồi chạy lại `start`. Volume `pgdata` đã được khởi tạo với mật khẩu cũ nên Postgres vẫn `accepting connections`, nhưng backend không đăng nhập được: health trả `HTTP 503 DOWN`, script in lỗi đỏ, 20 dòng log backend có `FATAL: password authentication failed for user "quickbite"`, tự `docker compose down` và thoát mã 1.

![control_failure](control_failure.png)

Môi trường chạy: Ubuntu 24.04 (container `rikkei-lab`, Docker Engine 29.1, thư mục `/quickbite-project`). Toàn bộ text của cả 3 lần chạy (start thành công, start với mật khẩu sai, clean) trong [run-output.txt](run-output.txt).
