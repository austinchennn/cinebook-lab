-- 通知服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_notify DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_notify;

DROP TABLE IF EXISTS t_notify_log;
CREATE TABLE t_notify_log (
    id          BIGINT       NOT NULL,
    topic       VARCHAR(128) NOT NULL COMMENT '消息Topic',
    content     TEXT                  COMMENT '消息内容',
    status      VARCHAR(16)  NOT NULL DEFAULT 'SUCCESS' COMMENT 'SUCCESS/FAILED',
    error_msg   VARCHAR(512)          COMMENT '失败原因',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_status (status),
    KEY idx_create_time (create_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='通知日志（用于排查消息消费情况）';
