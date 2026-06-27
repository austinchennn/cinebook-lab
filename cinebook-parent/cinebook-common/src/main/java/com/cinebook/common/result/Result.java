package com.cinebook.common.result;

import lombok.Data;


/**
 * 统一 API 响应体，所有 Controller 返回此对象。
 *
 * @param <T> 业务数据类型
 */

@Data
public class Result<T> {

    /** HTTP 业务状态码，200 = 成功，非 200 = 失败 */
    private int code;

    /** 响应描述 */
    private String message;

    /** 响应业务数据 */
    private T data;

    private Result(int code, String message, T data) {
        this.code = code;
        this.message = message;
        this.data = data;
    }

    /** 成功（无数据） */
    public static <T> Result<T> ok() {
        return new Result<>(200, "success", null);
    }

    /** 成功（含数据） */
    public static <T> Result<T> ok(T data) {
        return new Result<>(200, "success", data);
    }

    /** 失败 */
    public static <T> Result<T> fail(int code, String message) {
        return new Result<>(code, message, null);
    }

    /** 失败（默认 500） */
    public static <T> Result<T> fail(String message) {
        return new Result<>(500, message, null);
    }
}
