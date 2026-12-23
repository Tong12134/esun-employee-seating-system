package dev.example.seating.common;

import dev.example.seating.dto.ApiError;
import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.sql.SQLException;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@RestControllerAdvice
public class GlobalExceptionHandler {
    private static final Map<String, ApiError> DATABASE_ERRORS = Map.of(
            "EMPLOYEE_NOT_FOUND", new ApiError("EMPLOYEE_NOT_FOUND", "找不到這位員工"),
            "SEAT_NOT_FOUND", new ApiError("SEAT_NOT_FOUND", "找不到這個座位"),
            "SEAT_OCCUPIED", new ApiError("SEAT_OCCUPIED", "座位已被其他員工佔用，請重新整理"),
            "ALREADY_EMPTY", new ApiError("ALREADY_EMPTY", "這位員工目前沒有座位"),
            "INVALID_EMPLOYEE_ID", new ApiError("INVALID_EMPLOYEE_ID", "員編必須是五位數字"),
            "INVALID_SEAT", new ApiError("INVALID_SEAT", "無效的座位")
    );

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<ApiError> badInput(IllegalArgumentException ex) {
        return ResponseEntity.badRequest().body(new ApiError("INVALID_REQUEST", ex.getMessage()));
    }

    @ExceptionHandler({MethodArgumentNotValidException.class, HttpMessageNotReadableException.class})
    public ResponseEntity<ApiError> invalidJson(Exception ex) {
        return ResponseEntity.badRequest().body(new ApiError("INVALID_REQUEST", "請檢查資料格式或五碼員工編號"));
    }

    @ExceptionHandler(DataAccessException.class)
    public ResponseEntity<ApiError> databaseFailure(DataAccessException ex) {
        log.error("Database operation failed", ex);
        Throwable cause = ex.getMostSpecificCause();
        if (cause instanceof SQLException sql) {
            for (var entry : DATABASE_ERRORS.entrySet()) {
                if ("45000".equals(sql.getSQLState()) && entry.getKey().equals(sql.getMessage())) {
                    HttpStatus status = entry.getKey().endsWith("NOT_FOUND")
                            ? HttpStatus.NOT_FOUND
                            : (entry.getKey().startsWith("INVALID") ? HttpStatus.BAD_REQUEST : HttpStatus.CONFLICT);
                    return ResponseEntity.status(status).body(entry.getValue());
                }
            }
            if ("23000".equals(sql.getSQLState())) {
                return ResponseEntity.status(HttpStatus.CONFLICT)
                        .body(new ApiError("SEAT_OCCUPIED", "座位可能已被佔用，請重新整理"));
            }
        }
        // 不把資料庫錯誤訊息或 SQL 洩漏到 API 使用者。
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(new ApiError("DATABASE_ERROR", "資料庫操作失敗，請稍後重試"));
    }

    private static final Logger log =
        LoggerFactory.getLogger(GlobalExceptionHandler.class);
}
