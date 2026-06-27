-- 用户服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_user DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_user;

DROP TABLE IF EXISTS t_user;
CREATE TABLE t_user (
    id          BIGINT       NOT NULL COMMENT '用户ID（雪花）',
    username    VARCHAR(64)  NOT NULL COMMENT '用户名',
    password    VARCHAR(128) NOT NULL COMMENT '密码',
    email       VARCHAR(128)          COMMENT '邮箱',
    phone       VARCHAR(20)           COMMENT '手机号',
    balance     DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '账户余额',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    deleted     TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除',
    PRIMARY KEY (id),
    UNIQUE KEY uk_username (username)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户表';

-- Seata AT 模式必需的 undo_log 表（每个参与分布式事务的库都需要）
DROP TABLE IF EXISTS undo_log;
CREATE TABLE undo_log (
    branch_id     BIGINT       NOT NULL COMMENT 'branch transaction id',
    xid           VARCHAR(128) NOT NULL COMMENT 'global transaction id',
    context       VARCHAR(128) NOT NULL COMMENT 'undo_log context,such as serialization',
    rollback_info LONGBLOB     NOT NULL COMMENT 'rollback info',
    log_status    INT          NOT NULL COMMENT '0:normal status,1:defense status',
    log_created   DATETIME(6)  NOT NULL COMMENT 'create datetime',
    log_modified  DATETIME(6)  NOT NULL COMMENT 'modify datetime',
    UNIQUE KEY ux_undo_log (xid, branch_id)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COMMENT='AT transaction mode undo table';
ALTER TABLE undo_log ADD id BIGINT NOT NULL AUTO_INCREMENT FIRST, ADD PRIMARY KEY (id);

-- 测试数据
INSERT INTO t_user (id, username, password, email, phone, balance) VALUES
(1000000001, 'alice', '123456', 'alice@cinebook.com', '13800001111', 500.00),
(1000000002, 'bob',   '123456', 'bob@cinebook.com',   '13800002222', 100.00),
(1000000003, 'charlie', '123456', 'charlie@cinebook.com', '13800003333', 50.00);
