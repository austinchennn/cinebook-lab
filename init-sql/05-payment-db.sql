-- 支付服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_payment DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_payment;

DROP TABLE IF EXISTS t_wallet;
CREATE TABLE t_wallet (
    id          BIGINT        NOT NULL,
    user_id     BIGINT        NOT NULL COMMENT '用户ID（跨库，无外键）',
    balance     DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '可用余额',
    create_time DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    update_time DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_id (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户钱包';

DROP TABLE IF EXISTS t_payment_record;
CREATE TABLE t_payment_record (
    id          BIGINT        NOT NULL,
    order_id    BIGINT        NOT NULL COMMENT '关联订单ID',
    user_id     BIGINT        NOT NULL COMMENT '用户ID',
    amount      DECIMAL(8,2)  NOT NULL COMMENT '金额（扣款为正数）',
    type        VARCHAR(16)   NOT NULL COMMENT 'DEDUCT/REFUND',
    status      VARCHAR(16)   NOT NULL DEFAULT 'SUCCESS',
    create_time DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_order_id (order_id),
    KEY idx_user_id (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='支付流水';

-- Seata AT 必需
DROP TABLE IF EXISTS undo_log;
CREATE TABLE undo_log (
    branch_id     BIGINT       NOT NULL,
    xid           VARCHAR(128) NOT NULL,
    context       VARCHAR(128) NOT NULL,
    rollback_info LONGBLOB     NOT NULL,
    log_status    INT          NOT NULL,
    log_created   DATETIME(6)  NOT NULL,
    log_modified  DATETIME(6)  NOT NULL,
    UNIQUE KEY ux_undo_log (xid, branch_id)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4;
ALTER TABLE undo_log ADD id BIGINT NOT NULL AUTO_INCREMENT FIRST, ADD PRIMARY KEY (id);

-- 测试数据：为三个测试用户创建钱包
INSERT INTO t_wallet (id, user_id, balance) VALUES
(5000000001, 1000000001, 500.00),
(5000000002, 1000000002, 100.00),
(5000000003, 1000000003, 50.00);
