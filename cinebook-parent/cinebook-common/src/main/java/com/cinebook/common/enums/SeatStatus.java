package com.cinebook.common.enums;

/**
 * 座位状态枚举。
 * 状态流转: AVAILABLE → LOCKED → SOLD
 *                            ↘ AVAILABLE（Seata 回滚或手动释放）
 */
public enum SeatStatus {
    /** 可购买 */
    AVAILABLE,
    /** 已被锁定（分布式事务 Try 阶段） */
    LOCKED,
    /** 已售出 */
    SOLD
}