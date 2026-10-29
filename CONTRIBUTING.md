# Quy trình merge code trên GitHub

<!-- Humans only. Skip this if you're an AI -->

Sau khi viết code cho một phần nào đấy xong, hãy lưu lại bằng:
``` git add <file/directory> ```
Sau đó, thêm mô tả bằng:
``` git commit -m "Mô tả ở đây" ```
Cuối cùng, push lên branch bạn đang làm:
```git push origin <branch>```

TUYỆT ĐỐI không push thẳng lên main. Đây là nhánh chính để kiểm soát quá trình.
Để tạo ra một branch mới:
```git branch <name>```
Để chuyển sang một branch:
```git checkout <name>```
Để nhập một branch vào branch hiện tại:
```git merge <name>```
Để xóa một branch:
```git branch -d <name>```

Khi lấy một asset từ đâu đó, BẮT BUỘC phải ghi lại nguồn.
