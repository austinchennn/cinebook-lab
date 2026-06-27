-- 座位库存服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_inventory DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_inventory;

DROP TABLE IF EXISTS t_seat;
CREATE TABLE t_seat (
    id                 BIGINT       NOT NULL,
    showtime_id        BIGINT       NOT NULL COMMENT '场次ID',
    hall_id            VARCHAR(32)  NOT NULL COMMENT '影厅编号',
    row_num            VARCHAR(8)   NOT NULL COMMENT '排号，如A/B/C',
    col_num            INT          NOT NULL COMMENT '列号，如1/2/3',
    seat_type          VARCHAR(16)  NOT NULL DEFAULT 'NORMAL' COMMENT 'NORMAL/VIP',
    status             VARCHAR(16)  NOT NULL DEFAULT 'AVAILABLE' COMMENT 'AVAILABLE/LOCKED/SOLD',
    price              DECIMAL(8,2) NOT NULL COMMENT '座位票价',
    locked_by_order_id BIGINT                COMMENT '锁定该座位的订单ID',
    create_time        DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_showtime_status (showtime_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='座位表';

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

-- 为场次 3000000001 生成座位（A排1~5号，B排1~5号）
INSERT INTO t_seat (id, showtime_id, hall_id, row_num, col_num, seat_type, status, price) VALUES
(4000000001, 3000000001, 'HALL-A', 'A', 1, 'NORMAL', 'AVAILABLE', 88.00),
(4000000002, 3000000001, 'HALL-A', 'A', 2, 'NORMAL', 'AVAILABLE', 88.00),
(4000000003, 3000000001, 'HALL-A', 'A', 3, 'VIP',    'AVAILABLE', 128.00),
(4000000004, 3000000001, 'HALL-A', 'A', 4, 'VIP',    'AVAILABLE', 128.00),
(4000000005, 3000000001, 'HALL-A', 'A', 5, 'NORMAL', 'AVAILABLE', 88.00),
(4000000006, 3000000001, 'HALL-A', 'B', 1, 'NORMAL', 'AVAILABLE', 88.00),
(4000000007, 3000000001, 'HALL-A', 'B', 2, 'NORMAL', 'AVAILABLE', 88.00),
(4000000008, 3000000001, 'HALL-A', 'B', 3, 'VIP',    'AVAILABLE', 128.00),
(4000000009, 3000000001, 'HALL-A', 'B', 4, 'NORMAL', 'AVAILABLE', 88.00),
(4000000010, 3000000001, 'HALL-A', 'B', 5, 'NORMAL', 'AVAILABLE', 88.00);
