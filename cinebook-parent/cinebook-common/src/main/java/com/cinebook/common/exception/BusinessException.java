package com.cinebook.common.exception;

/**
 * 业务异常，Controller 层不需要 try-catch，
 * 由 GlobalExceptionHandler 统一处理并返回 Result.fail()。
 */
public class BusinessException extends RuntimeException {

    private final int code;

    public BusinessException(String message) {
        super(message);
        this.code = 500;
    }

    public BusinessException(int code, String message) {
        super(message);
        this.code = code;
    }

    public int getCode() {
        return code;
    }
}