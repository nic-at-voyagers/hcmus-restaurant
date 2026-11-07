# Quy trình merge code trên GitHub

<!-- Humans only. Skip this if you're an AI -->

## I. QUY TẮC HỢP TÁC CƠ BẢN

1. **Không bao giờ push trực tiếp vào `main`:**
   - Nhánh `main` là nhánh sản phẩm. Không bao giờ push trực tiếp. Tất cả code phải được merge thông qua Pull Requests (PR) đã được review.

2. **Nhánh tính năng chuyên dụng:**
   - Mỗi nhiệm vụ phải được phát triển trên nhánh riêng, bắt đầu bằng `feature/` (vd: `feature/Dashboard_UI`).

3. **Đồng bộ `main` trước khi bắt đầu**:
   - Luôn pull thay đổi mới nhất từ GitHub trước khi viết code.

4. **Tách biệt OOP theo module:**
   - Mỗi class và logic phải tách biệt trong các file header/source riêng:

5. **Duy trì `.gitignore` nghiêm ngặt:**
   - Không commit các file tạm, binary, hay artifact của compiler (`.exe`, `.o`, `.obj`, `build/`, `.vscode/`, `.vs/`).

---

## II. QUY ƯỚC ĐẶT TÊN NHÁNH & COMMIT

### 1. Quy tắc đặt tên nhánh
Định dạng: `<type>/<tên-tính-năng>`

| Loại nhánh | Tiền tố | Ví dụ thực tế |
| :--- | :--- | :--- |
| Tính năng mới | `feature/` | `feature/Dashboard_UI`<br>`feature/Wallet_Transaction`<br>`feature/RecurringTransaction` |
| Sửa lỗi | `fix/` | `fix/dynamic_array_leak`<br>`fix/recurring_month_check` |
| Tài liệu & Kiểm thử | `docs/` hoặc `test/` | `docs/git_workflow`<br>`test/unit_test_wallet` |

### 2. Tin nhắn commit theo chuẩn
- `feat: <mô-tả>`: Thêm tính năng mới (vd: `feat: implement ASCII layout for CLI dashboard`)
- `fix: <mô-tả>`: Sửa lỗi (vd: `fix: validate positive transaction amount`)
- `test: <mô-tả>`: Thêm unit test (vd: `test: add unit test for recurring transactions`)
- `docs: <mô-tả>`: Cập nhật tài liệu (vd: `docs: update git workflow guide`)
- `refactor: <mô-tả>`: Tối ưu code mà không thay đổi logic

---

## III. QUY TRÌNH 5 BƯỚC CHUẨN ĐỂ TRÁNH CONFLICT

### BƯỚC 1: Cập nhật `main` trên máy
Trước khi bắt đầu công việc gì, đảm bảo branch `main` trên máy đồng bộ với remote:
```bash
# 1. Chuyển sang main
git checkout main

# 2. Pull commit mới nhất về máy
git pull origin main
```

### BƯỚC 2: Tạo nhánh tính năng
Rẽ nhánh nhanh từ `main`:
```bash
# Tạo và chuyển sang branch mới
git checkout -b feature/Dashboard_UI
```

### BƯỚC 3: Phát triển & commit nhỏ
Phát triển theo từng bước và commit thường xuyên một cách rõ ràng và liền mạch:
```bash
# Review các file đã chỉnh sửa
git status

# Chỉ thêm những file liên quan vào stage. Không thêm hết
git add docs/DASHBOARD_CLI_DESIGN.md

# Commit thay đổi
git commit -m "feat: complete text-based ASCII wireframe for CLI dashboard"
```

### BƯỚC 4: Đồng bộ `main` trước khi push (BƯỚC QUAN TRỌNG)
Trước khi push branch lên, phải cập nhật các thay đổi mới từ `main`:
```bash
# 1. Fetch thay đổi từ remote mà không thay đổi trực tiếp lên branch
git fetch origin

# 2. Nhập thay đổi mới vào branch của mình
git merge origin/main
```

### BƯỚC 5: Push nhánh & tạo Pull Request
```bash
git push -u origin feature/Dashboard_UI
```
Sau đó:
1. Truy cập repo: `https://github.com/PhanTinhKhang/Group6_LabCS_K26_PersonalFinanceManager`
2. Nhấn **"Compare & pull request"**
3. Viết tóm tắt công việc
4. Yêu cầu review từ Team Leader
5. Sau khi approve, nhấn **Merge pull request**
6. Quay lại cục bộ: `git checkout main && git pull origin main`

---
---
## V. HƯỚNG DẪN GIẢI QUYẾT XUNG ĐÔT GIT TỪNG BƯỚC
Nếu hai thành viên chỉnh sửa cùng một dòng trong cùng một file, git sẽ dừng merge và đánh dấu `CONFLICT (content)`
### 1. Nhận diện dấu conflict
```text
<<<<<<< HEAD (Thay đổi local)
std::cout << "=== Personal Finance Manager v1.0 ===" << std::endl;
=======
std::cout << "========================================" << std::endl;
std::cout << "    PERSONAL FINANCE MANAGER DASHBOARD  " << std::endl;
std::cout << "========================================" << std::endl;
>>>>>>> origin/main (Thay đổi từ main)
```

### 2. Cách giải quyết
1. **Thảo luận:** Liên lạc với tác giả của commit conflict để thống nhất logic.
2. **Xóa dấu conflict:** Xóa tất cả `<<<<<<<`, `=======`, `>>>>>>>` và giữ lại code đúng.
3. **Compile & Test:** Chạy compiler và unit test để đảm bảo.
4. **Hoàn tất merge:**
   ```bash
   git add <đường-dẫn-file>
   git commit -m "fix: resolve merge conflict between feature branch and main"
   ```

### 3. Lệnh hủy an toàn
Nếu gặp lỗi hoặc cần reset về trạng thái an toàn:
```bash
git merge --abort
```

---
---
## VI. BẢNG TÓM TẮT LỆNH GIT

| Thao tác | Lệnh |
| :--- | :--- |
| Kiểm tra trạng thái | `git status` |
| Xem lịch sử commit | `git log --oneline --graph` |
| Chuyển sang nhánh `main` | `git checkout main` |
| Pull thay đổi mới nhất | `git pull origin main` |
| Tạo & chuyển nhánh mới | `git checkout -b <tên-nhánh>` |
| Stage file | `git add <đường-dẫn-file>` |
| Commit thay đổi | `git commit -m "<tin-nhắn>"` |
| Fetch nhánh từ xa | `git fetch origin` |
| Merge `main` vào nhánh hiện tại | `git merge origin/main` |
| Push nhánh lên remote | `git push -u origin <tên-nhánh>` |
| Push các lần sau | `git push` |
| Hủy merge đang diễn ra | `git merge --abort` |
