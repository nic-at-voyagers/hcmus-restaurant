# Định dạng code:
## Indent (căn lề)
- Dùng ký tự tab. Độ dài 8 ký tự.  
  Tại sao? https://www.kernel.org/doc/html/v4.10/process/coding-style.html

- Đặt dấu ngoặc nhọn theo kiểu K&R:
  + Với các câu điều kiện/vòng lặp:
    ```
    for (int i = 0; i < n; i++) {
      scanf("%d", a[i]);
    }
    ```
    Để ý rằng dấu ngoặc cuối cùng phải để ở dòng riêng. Nhưng với câu if, else if và else thi:
    
    ```
    if (role.DGT != "Phó nhóm") {

      ...
    
    } else if (...) {
    
      ...

    } else {
    
      ...

    }
    ```
    Riêng đối với function:
    
    ```
    int htoi(char [])
    {
    
      ...

    }
    ```
    Thì dấu ngoặc đầu cần để dòng riêng. Điều này giúp phân biệt giữa các câu điều kiện và function.
