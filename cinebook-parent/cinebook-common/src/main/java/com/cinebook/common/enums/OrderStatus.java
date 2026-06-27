package com.cinebook.common.enums;

/**
 * 订单状态枚举。
 * 状态流转: PENDING → PAID → (REFUNDED)
 *                        ↘ CANCELLED
 */
public enum OrderStatus {
    /** 待支付（事务进行中或已下单未支付） */
    PENDING,
    /** 已支付 */
    PAID,
    /** 已取消 */
    CANCELLED,
    /** 已退款 */
    REFUNDED
}