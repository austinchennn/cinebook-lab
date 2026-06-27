package com.cinebook.common.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;
import java.math.BigDecimal;

/**
 * 支付扣款请求 DTO，由 OrderService 通过 Feign 传给 PaymentService。
 */
@Data
@AllArgsConstructor
@NoArgsConstructor
public class PaymentDTO {

    /** 用户 ID */
    private Long userId;

    /** 订单 ID */
    private Long orderId;

    /** 扣款金额 */
    private BigDecimal amount;
}