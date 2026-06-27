package com.cinebook.common.dto;

import lombok.Data;
import java.math.BigDecimal;

/**
 * 购票请求 DTO，由前端传入 OrderController。
 */
@Data
public class BookingRequest {

    /** 当前登录用户 ID */
    private Long userId;

    /** 场次 ID */
    private Long showtimeId;

    /** 要购买的座位 ID */
    private Long seatId;

    /**
     * 实付金额（前端从座位详情中获取价格后传入）。
     * 后端会二次校验此金额与 seat.price 是否一致，防止篡改。
     */
    private BigDecimal amount;
}