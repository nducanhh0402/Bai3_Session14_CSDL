-- 1. Xác định dữ liệu đầu vào và đầu ra
-- Để giải quyết yêu cầu trả về thông báo trạng thái lên màn hình, chúng ta sẽ sử dụng các loại tham số sau:
-- Tham số vào (IN): * p_patient_id (INT): Mã bệnh nhân nhận thuốc.
-- p_medicine_id (INT): Mã thuốc cần cấp.
-- p_quantity (INT): Số lượng thuốc cấp phát.
-- Tham số ra (OUT): * p_status_message (VARCHAR): Dùng để chứa thông báo trả về (Thành công hoặc Lỗi). Đây là loại tham số phù hợp nhất để trả dữ liệu ngược lại cho ứng dụng.
-- 2. Giải pháp và Các bước thực hiện
-- Giải pháp: Sử dụng Stored Procedure kết hợp START TRANSACTION. Chúng ta sẽ kiểm tra tồn kho trước khi thực hiện các lệnh UPDATE.
-- Các bước thực hiện:
-- Khai báo biến nội bộ để lưu trữ số lượng tồn kho hiện tại và đơn giá thuốc.
-- Bắt đầu một Transaction.
-- Lấy thông tin thuốc (tồn kho và đơn giá) từ bảng Medicines.
-- Kiểm tra điều kiện:
-- Nếu tồn kho < số lượng yêu cầu: Thực hiện ROLLBACK và gán thông báo lỗi vào tham số OUT.
-- Nếu đủ điều kiện: Thực hiện trừ kho, cộng dồn công nợ vào bảng Patient_Invoices, sau đó COMMIT và gán thông báo thành công.
-- 3. Triển khai mã nguồn
DELIMITER //

CREATE PROCEDURE DispenseMedicine(
    IN p_patient_id INT,
    IN p_medicine_id INT,
    IN p_quantity INT,
    OUT p_status_message VARCHAR(255)
)
BEGIN
    DECLARE v_current_stock INT;
    DECLARE v_medicine_price DECIMAL(18,2);
    DECLARE v_total_cost DECIMAL(18,2);

    -- Khai báo xử lý lỗi hệ thống bất ngờ
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_status_message = 'Lỗi: Hệ thống gặp sự cố không xác định!';
    END;

    -- Bắt đầu giao dịch
    START TRANSACTION;

        -- 1. Lấy thông tin tồn kho và giá thuốc (Sử dụng FOR UPDATE để khóa dòng, tránh tranh chấp dữ liệu)
        SELECT stock, price INTO v_current_stock, v_medicine_price 
        FROM Medicines 
        WHERE medicine_id = p_medicine_id FOR UPDATE;

        -- 2. Kiểm tra logic âm kho
        IF v_current_stock < p_quantity THEN
            SET p_status_message = 'Lỗi: Số lượng tồn kho không đủ';
            ROLLBACK;
        ELSE
            -- 3. Cập nhật Kho: Trừ số lượng
            UPDATE Medicines 
            SET stock = stock - p_quantity 
            WHERE medicine_id = p_medicine_id;

            -- 4. Cập nhật Công nợ: Tính tiền và cộng dồn
            SET v_total_cost = v_medicine_price * p_quantity;
            
            UPDATE Patient_Invoices 
            SET total_due = total_due + v_total_cost,
                last_updated = NOW()
            WHERE patient_id = p_patient_id;

            -- 5. Xác nhận giao dịch
            COMMIT;
            SET p_status_message = 'Đã cấp phát thành công';
        END IF;

END //

DELIMITER ;

-- 4. Kiểm thử (Test Cases)
-- Để kiểm thử, chúng ta sẽ dùng thuốc mã số 2 (Panadol Extra) vì trong dữ liệu mẫu hiện tại chỉ còn 5 đơn vị.
-- Trường hợp 1: Cấp phát hợp lệ (Số lượng <= Tồn kho)
-- Cấp phát 2 viên Panadol cho bệnh nhân 1
SET @message = '';
CALL DispenseMedicine(1, 2, 2, @message);
SELECT @message AS Status;

-- Kiểm tra dữ liệu: Kho phải giảm 2, nợ phải tăng (5000 * 2 = 10,000)
SELECT stock FROM Medicines WHERE medicine_id = 2;
SELECT 
    total_due
FROM
    Patient_Invoices
WHERE
    patient_id = 1;
-- Trường hợp 2: Chặn lỗi khi vượt quá tồn kho
