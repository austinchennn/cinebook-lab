package com.cinebook.common.dto;

import lombok.Builder;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 购票成功响应 DTO。
 */
@Data
@Builder
public class BookingResponse {

    /** 生成的订单号（18位雪花ID字符串） */
    private String orderNo;

    /** 电影名称 */
    private String movieTitle;

    /** 场次时间 */
    private LocalDateTime showTime;

    /** 座位信息，例如 "A排3号" */
    private String seatInfo;

    /** 实际扣款金额 */
    private BigDecimal amount;
}