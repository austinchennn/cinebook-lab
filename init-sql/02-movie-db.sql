-- 电影场次服务数据库
CREATE DATABASE IF NOT EXISTS cinebook_movie DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE cinebook_movie;

DROP TABLE IF EXISTS t_movie;
CREATE TABLE t_movie (
    id          BIGINT       NOT NULL,
    title       VARCHAR(128) NOT NULL COMMENT '电影标题',
    director    VARCHAR(64)           COMMENT '导演',
    duration    INT                   COMMENT '时长（分钟）',
    genre       VARCHAR(64)           COMMENT '类型',
    poster      VARCHAR(256)          COMMENT '海报URL',
    description TEXT                  COMMENT '简介',
    create_time DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    deleted     TINYINT      NOT NULL DEFAULT 0,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='电影表';

DROP TABLE IF EXISTS t_showtime;
CREATE TABLE t_showtime (
    id           BIGINT        NOT NULL,
    movie_id     BIGINT        NOT NULL COMMENT '关联电影ID',
    hall_id      VARCHAR(32)   NOT NULL COMMENT '影厅编号',
    start_time   DATETIME      NOT NULL COMMENT '开始时间',
    end_time     DATETIME      NOT NULL COMMENT '结束时间',
    base_price   DECIMAL(8,2)  NOT NULL COMMENT '基础票价',
    remain_seats INT           NOT NULL DEFAULT 0 COMMENT '剩余座位数',
    create_time  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_movie_id (movie_id),
    KEY idx_start_time (start_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='场次表';

-- 测试数据
INSERT INTO t_movie (id, title, director, duration, genre, poster, description) VALUES
(2000000001, '星际穿越', '克里斯托弗·诺兰', 169, '科幻', 'https://example.com/interstellar.jpg', '探索宇宙的极限之旅'),
(2000000002, '盗梦空间', '克里斯托弗·诺兰', 148, '悬疑', 'https://example.com/inception.jpg', '潜入梦境深处'),
(2000000003, '流浪地球2', '郭帆', 173, '科幻', 'https://example.com/wandering2.jpg', '带着地球去流浪');

INSERT INTO t_showtime (id, movie_id, hall_id, start_time, end_time, base_price, remain_seats) VALUES
(3000000001, 2000000001, 'HALL-A', DATE_ADD(NOW(), INTERVAL 2 HOUR), DATE_ADD(NOW(), INTERVAL 5 HOUR), 88.00, 100),
(3000000002, 2000000001, 'HALL-B', DATE_ADD(NOW(), INTERVAL 6 HOUR), DATE_ADD(NOW(), INTERVAL 9 HOUR), 68.00, 80),
(3000000003, 2000000002, 'HALL-A', DATE_ADD(NOW(), INTERVAL 3 HOUR), DATE_ADD(NOW(), INTERVAL 6 HOUR), 88.00, 60),
(3000000004, 2000000003, 'HALL-C', DATE_ADD(NOW(), INTERVAL 1 HOUR), DATE_ADD(NOW(), INTERVAL 4 HOUR), 98.00, 120);
