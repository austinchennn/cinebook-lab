-- 订单服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_order DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_order;

DROP TABLE IF EXISTS t_order;
CREATE TABLE t_order (
    id           BIGINT        NOT NULL,
    order_no     VARCHAR(32)   NOT NULL COMMENT '订单号（对外展示）',
    user_id      BIGINT        NOT NULL COMMENT '用户ID',
    showtime_id  BIGINT        NOT NULL COMMENT '场次ID',
    seat_id      BIGINT        NOT NULL COMMENT '座位ID',
    movie_title  VARCHAR(128)  NOT NULL COMMENT '电影名（冗余）',
    show_time    DATETIME               COMMENT '场次时间（冗余）',
    seat_info    VARCHAR(64)            COMMENT '座位描述，如A排3号·VIP',
    amount       DECIMAL(8,2)  NOT NULL COMMENT '订单金额',
    status       VARCHAR(16)   NOT NULL DEFAULT 'PENDING' COMMENT 'PENDING/PAID/CANCELLED/REFUNDED',
    create_time  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    update_time  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_order_no (order_no),
    KEY idx_user_id (user_id),
    KEY idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='订单表';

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
