# CineBook 电影票务系统
## 分布式事务（Seata AT）与微服务解耦（RocketMQ）实战 Lab

> **场景**：用户在线选座购票 —— 「锁定座位 + 创建订单 + 扣减余额」三步必须原子执行；
> 购票成功后通过消息队列异步发送通知，彻底解耦核心链路与通知链路。
>
> **你的任务**：前端与基础设施已预置，聚焦后端 TODO 实现。
>
> **预计用时**：8 ~ 12 小时 | **难度**：⭐⭐⭐⭐

---

## 目录

- [技术栈](#一技术栈)
- [架构设计](#二架构设计)
- [项目文件结构](#三项目文件结构)
- [Lab 0 — 环境准备](#lab-0--环境准备)
- [Lab 1 — 父 POM 与公共模块](#lab-1--父-pom-与公共模块)
- [Lab 2 — 基础设施启动](#lab-2--基础设施启动)
- [Lab 3 — 数据库初始化](#lab-3--数据库初始化)
- [Lab 4 — 用户服务](#lab-4--用户服务-cinebook-user)
- [Lab 5 — 电影场次服务](#lab-5--电影场次服务-cinebook-movie)
- [Lab 6 — 座位库存服务](#lab-6--座位库存服务-cinebook-inventory)
- [Lab 7 — 支付服务](#lab-7--支付服务-cinebook-payment)
- [Lab 8 — 订单服务（分布式事务核心）](#lab-8--订单服务-cinebook-order--分布式事务核心-)
- [Lab 9 — 通知服务（MQ 解耦核心）](#lab-9--通知服务-cinebook-notify--mq-解耦核心-)
- [Lab 10 — API 网关](#lab-10--api-网关-cinebook-gateway)
- [Lab 11 — 联调与测试](#lab-11--联调与测试)
- [附录](#附录)

---

## 一、技术栈

| 组件 | 版本 | 用途 |
|------|------|------|
| Spring Boot | 2.7.18 | 微服务基础框架 |
| Spring Cloud | 2021.0.8 | 服务治理 |
| Spring Cloud Alibaba | 2021.0.5.0 | Nacos / Seata / RocketMQ 整合 |
| Nacos | 2.2.3 | 服务注册 & 配置中心 |
| **Seata** | **1.6.1** | **分布式事务（AT 模式）** |
| **RocketMQ** | **5.1.4** | **消息队列（服务解耦）** |
| MyBatis-Plus | 3.5.3.1 | ORM |
| MySQL | 8.0 | 数据库（每服务独立库） |
| OpenFeign | 随 Cloud 版本 | 服务间同步调用 |
| Spring Cloud Gateway | 随 Cloud 版本 | API 网关 |
| Vue 3 + Vite + Element Plus | — | 前端（已预置，无需修改） |

---

## 二、架构设计

```
┌──────────────────────────────────────────────────────────────────┐
│                         浏览器 / 客户端                           │
└───────────────────────────────┬──────────────────────────────────┘
                                │ HTTP
                       ┌────────▼────────┐
                       │ cinebook-gateway │  端口 8080
                       │  (Spring Cloud   │
                       │    Gateway)      │
                       └────────┬────────┘
          ┌─────────────────────┼──────────────────────┐
          │                     │                      │
   ┌──────▼──────┐    ┌─────────▼──────┐    ┌─────────▼──────┐
   │cinebook-user│    │cinebook-movie  │    │cinebook-order  │ ← 分布式事务发起方
   │   (8081)    │    │   (8082)       │    │   (8085)       │
   └──────┬──────┘    └─────────┬──────┘    └────┬─────┬─────┘
          │                     │                │     │
          │ cinebook_user DB    │ cinebook_movie DB    │ Feign调用
          │                     │            ┌───▼─┐ ┌─▼────────────┐
          │                     │            │     │ │cinebook-pay  │
          │                     │            │Seat │ │ment (8084)   │
          │                     │            │Inv  │ └──────────────┘
          │                     │            │8083 │
          │                     │            └─────┘
          │                                    ↑
          │              ┌─────────────────────┘
          │              │  所有参与者均注册到 Seata TC
          │              │  @GlobalTransactional 统一协调
          │
          │ ┌─────────────────────────────────────────┐
          │ │              RocketMQ                    │  ← 解耦通知链路
          │ │  Topic: cinebook-order-success           │
          │ │  Topic: cinebook-order-cancel            │
          │ └────────────────┬────────────────────────┘
          │                  │
          │         ┌────────▼────────┐
          │         │cinebook-notify  │  消费消息，发邮件/短信
          │         │   (8086)        │
          │         └─────────────────┘
          │
          └── 所有服务注册到 Nacos (8848)
```

### 分布式事务流程（Seata AT 模式）

```
用户点击「确认购票」
        │
        ▼
 OrderService.bookTicket()
  @GlobalTransactional  ← Seata TC 开启全局事务 XID
        │
        ├─ 1. InventoryFeignClient.lockSeat()
        │      → cinebook-inventory 数据库记录 undo_log
        │      → seat.status = LOCKED
        │
        ├─ 2. orderMapper.insert(order)
        │      → cinebook-order 数据库记录 undo_log
        │      → order.status = PENDING
        │
        └─ 3. PaymentFeignClient.deductBalance()
               → cinebook-payment 数据库记录 undo_log
               → wallet.frozen_balance += amount

    全部成功 → Seata TC 通知各 RM Commit → 删除 undo_log
    任意失败 → Seata TC 通知各 RM Rollback → 按 undo_log 回滚数据

  提交成功后
        │
        ▼ 发送 RocketMQ 消息（异步，不阻塞主流程）
        │
  cinebook-notify 消费消息 → 发送邮件/短信（最终一致性）
```

> **关键理解**：
> - Seata AT 保证「主流程」强一致性
> - RocketMQ 保证「通知」最终一致性
> - 二者组合 = 核心可靠 + 外围高可用

---

## 三、项目文件结构

```
cinebook-lab/
├── LAB_GUIDE.md                        ← 本文件
├── docker-compose.yml                  ← 已预置：Nacos/Seata/RocketMQ/MySQL
├── init-sql/
│   ├── 01-user-db.sql                  ← 已预置
│   ├── 02-movie-db.sql                 ← 已预置
│   ├── 03-inventory-db.sql             ← 已预置
│   ├── 04-order-db.sql                 ← 已预置
│   ├── 05-payment-db.sql               ← 已预置
│   └── 06-seata-db.sql                 ← 已预置（undo_log 表）
│
├── cinebook-frontend/                  ← 已预置（Vue3，直接 npm run dev）
│
└── cinebook-parent/                    ← 你来创建
    ├── pom.xml                         ← Lab 1
    ├── cinebook-common/                ← Lab 1
    ├── cinebook-gateway/               ← Lab 10
    ├── cinebook-user/                  ← Lab 4
    ├── cinebook-movie/                 ← Lab 5
    ├── cinebook-inventory/             ← Lab 6
    ├── cinebook-payment/               ← Lab 7
    ├── cinebook-order/                 ← Lab 8 ★
    └── cinebook-notify/                ← Lab 9 ★
```

各服务内部结构（以 `cinebook-order` 为例）：
```
cinebook-order/
├── pom.xml
└── src/main/
    ├── java/com/cinebook/order/
    │   ├── OrderApplication.java
    │   ├── controller/
    │   │   └── OrderController.java
    │   ├── entity/
    │   │   └── Order.java
    │   ├── mapper/
    │   │   └── OrderMapper.java
    │   ├── service/
    │   │   ├── OrderService.java
    │   │   └── impl/
    │   │       └── OrderServiceImpl.java
    │   └── feign/
    │       ├── InventoryFeignClient.java
    │       └── PaymentFeignClient.java
    └── resources/
        └── application.yml
```

---

## Lab 0 — 环境准备

- [x] 安装 JDK 17（`java -version` 验证）
- [x] 安装 Maven 3.8+（`mvn -version` 验证）
- [x] 安装 Docker Desktop（`docker info` 验证）
- [x] 安装 Node.js 18+（`node -v` 验证，用于前端）
- [x] 安装 IntelliJ IDEA（推荐）或 VS Code + Extension Pack for Java
- [x] 克隆 / 进入本 `cinebook-lab` 目录

---

## Lab 1 — 父 POM 与公共模块

### 1.1 创建 Maven 父项目

- [x] 在 IDEA 中 New Project → Maven，GroupId: `com.cinebook`，ArtifactId: `cinebook-parent`
- [x] 将 `cinebook-parent` 目录放入 `cinebook-lab/` 下

**`cinebook-parent/pom.xml`** — 直接替换全部内容：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0
         http://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>com.cinebook</groupId>
    <artifactId>cinebook-parent</artifactId>
    <version>1.0.0</version>
    <packaging>pom</packaging>

    <modules>
        <module>cinebook-common</module>
        <module>cinebook-gateway</module>
        <module>cinebook-user</module>
        <module>cinebook-movie</module>
        <module>cinebook-inventory</module>
        <module>cinebook-payment</module>
        <module>cinebook-order</module>
        <module>cinebook-notify</module>
    </modules>

    <properties>
        <java.version>17</java.version>
        <maven.compiler.source>17</maven.compiler.source>
        <maven.compiler.target>17</maven.compiler.target>
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
        <spring-boot.version>2.7.18</spring-boot.version>
        <spring-cloud.version>2021.0.8</spring-cloud.version>
        <spring-cloud-alibaba.version>2021.0.5.0</spring-cloud-alibaba.version>
        <mybatis-plus.version>3.5.3.1</mybatis-plus.version>
        <rocketmq-starter.version>2.2.3</rocketmq-starter.version>
        <seata.version>1.6.1</seata.version>
        <mysql.version>8.0.33</mysql.version>
    </properties>

    <dependencyManagement>
        <dependencies>
            <!-- Spring Boot BOM -->
            <dependency>
                <groupId>org.springframework.boot</groupId>
                <artifactId>spring-boot-dependencies</artifactId>
                <version>${spring-boot.version}</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>
            <!-- Spring Cloud BOM -->
            <dependency>
                <groupId>org.springframework.cloud</groupId>
                <artifactId>spring-cloud-dependencies</artifactId>
                <version>${spring-cloud.version}</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>
            <!-- Spring Cloud Alibaba BOM -->
            <dependency>
                <groupId>com.alibaba.cloud</groupId>
                <artifactId>spring-cloud-alibaba-dependencies</artifactId>
                <version>${spring-cloud-alibaba.version}</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>
            <!-- 子模块互相引用 -->
            <dependency>
                <groupId>com.cinebook</groupId>
                <artifactId>cinebook-common</artifactId>
                <version>${project.version}</version>
            </dependency>
            <!-- MyBatis-Plus -->
            <dependency>
                <groupId>com.baomidou</groupId>
                <artifactId>mybatis-plus-boot-starter</artifactId>
                <version>${mybatis-plus.version}</version>
            </dependency>
            <!-- RocketMQ -->
            <dependency>
                <groupId>org.apache.rocketmq</groupId>
                <artifactId>rocketmq-spring-boot-starter</artifactId>
                <version>${rocketmq-starter.version}</version>
            </dependency>
            <!-- MySQL -->
            <dependency>
                <groupId>mysql</groupId>
                <artifactId>mysql-connector-java</artifactId>
                <version>${mysql.version}</version>
            </dependency>
        </dependencies>
    </dependencyManagement>

    <build>
        <pluginManagement>
            <plugins>
                <plugin>
                    <groupId>org.springframework.boot</groupId>
                    <artifactId>spring-boot-maven-plugin</artifactId>
                    <version>${spring-boot.version}</version>
                </plugin>
            </plugins>
        </pluginManagement>
    </build>
</project>
```

---

### 1.2 创建 `cinebook-common` 模块

- [x] 在 `cinebook-parent` 下 New Module → `cinebook-common`
- [x] 按下方路径创建所有文件（这些已为你写好，直接创建即可）

**`cinebook-common/pom.xml`**

```xml
<parent>
    <groupId>com.cinebook</groupId>
    <artifactId>cinebook-parent</artifactId>
    <version>1.0.0</version>
</parent>
<artifactId>cinebook-common</artifactId>
<packaging>jar</packaging>

<dependencies>
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-web</artifactId>
        <scope>provided</scope>
    </dependency>
    <dependency>
        <groupId>com.baomidou</groupId>
        <artifactId>mybatis-plus-boot-starter</artifactId>
        <scope>provided</scope>
    </dependency>
    <dependency>
        <groupId>org.projectlombok</groupId>
        <artifactId>lombok</artifactId>
        <optional>true</optional>
    </dependency>
</dependencies>
```

**`com/cinebook/common/result/Result.java`** — 统一响应体

```java
package com.cinebook.common.result;

import lombok.Data;

/**
 * 统一 API 响应体，所有 Controller 返回此对象。
 *
 * @param <T> 业务数据类型
 */
@Data
public class Result<T> {

    /** HTTP 业务状态码，200 = 成功，非 200 = 失败 */
    private int code;

    /** 响应描述 */
    private String message;

    /** 响应业务数据 */
    private T data;

    private Result(int code, String message, T data) {
        this.code = code;
        this.message = message;
        this.data = data;
    }

    /** 成功（无数据） */
    public static <T> Result<T> ok() {
        return new Result<>(200, "success", null);
    }

    /** 成功（含数据） */
    public static <T> Result<T> ok(T data) {
        return new Result<>(200, "success", data);
    }

    /** 失败 */
    public static <T> Result<T> fail(int code, String message) {
        return new Result<>(code, message, null);
    }

    /** 失败（默认 500） */
    public static <T> Result<T> fail(String message) {
        return new Result<>(500, message, null);
    }
}
```

**`com/cinebook/common/exception/BusinessException.java`**

```java
package com.cinebook.common.exception;

/**
 * 业务异常，Controller 层不需要 try-catch，
 * 由 GlobalExceptionHandler 统一处理并返回 Result.fail()。
 */
public class BusinessException extends RuntimeException {

    private final int code;

    public BusinessException(String message) {
        super(message);
        this.code = 500;
    }

    public BusinessException(int code, String message) {
        super(message);
        this.code = code;
    }

    public int getCode() {
        return code;
    }
}
```

**`com/cinebook/common/exception/GlobalExceptionHandler.java`**

```java
package com.cinebook.common.exception;

import com.cinebook.common.result.Result;
import lombok.extern.slf4j.Slf4j;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

/**
 * 全局异常处理，捕获 BusinessException 及未知异常，统一返回 Result 格式。
 * 每个微服务只需在 @SpringBootApplication 所在包下扫描到此类即可生效。
 */
@Slf4j
@RestControllerAdvice
public class GlobalExceptionHandler {

    @ExceptionHandler(BusinessException.class)
    public Result<Void> handleBusiness(BusinessException e) {
        log.warn("Business error [{}]: {}", e.getCode(), e.getMessage());
        return Result.fail(e.getCode(), e.getMessage());
    }

    @ExceptionHandler(Exception.class)
    public Result<Void> handleUnknown(Exception e) {
        log.error("Unexpected error", e);
        return Result.fail(500, "服务器内部错误，请联系管理员");
    }
}
```

**`com/cinebook/common/enums/OrderStatus.java`**

```java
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
```

**`com/cinebook/common/enums/SeatStatus.java`**

```java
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
```

**`com/cinebook/common/dto/BookingRequest.java`**

```java
package com.cinebook.common.dto;

import lombok.Data;
import java.math.BigDecimal;

/**
 * 购票请求 DTO，由前端传入 OrderController。
 */
@Data
public class BookingRequest {

    /** 当前登录用户 ID */
    private Long userId;

    /** 场次 ID */
    private Long showtimeId;

    /** 要购买的座位 ID */
    private Long seatId;

    /**
     * 实付金额（前端从座位详情中获取价格后传入）。
     * 后端会二次校验此金额与 seat.price 是否一致，防止篡改。
     */
    private BigDecimal amount;
}
```

**`com/cinebook/common/dto/BookingResponse.java`**

```java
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
```

**`com/cinebook/common/dto/SeatLockDTO.java`**

```java
package com.cinebook.common.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * 锁座请求 DTO，由 OrderService 通过 Feign 传给 InventoryService。
 */
@Data
@AllArgsConstructor
@NoArgsConstructor
public class SeatLockDTO {

    /** 座位 ID */
    private Long seatId;

    /** 场次 ID（确保座位属于该场次） */
    private Long showtimeId;

    /** 关联的订单 ID（用于锁定溯源） */
    private Long orderId;
}
```

**`com/cinebook/common/dto/PaymentDTO.java`**

```java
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
```

- [x] 确认 `cinebook-common` 能 `mvn install` 成功

---

## Lab 2 — 基础设施启动

本 Lab 所需的 `docker-compose.yml` 已在 `cinebook-lab/` 根目录预置。

- [ ] 在 `cinebook-lab/` 根目录执行：
  ```bash
  docker-compose up -d
  ```
- [x] 验证服务启动：
  ```bash
  docker-compose ps
  # 确认以下容器 Status 为 Up:
  # cinebook-mysql      (3306)
  # cinebook-nacos      (8848)
  # cinebook-seata      (8091)
  # cinebook-rocketmq   (9876, 8080)
  ```
- [x] 访问 Nacos 控制台：`http://localhost:8848/nacos`（账号/密码: nacos/nacos）
- [x] 访问 RocketMQ Dashboard：`http://localhost:9001`
- [x] Seata 无 UI，通过日志确认启动成功：
  ```bash
  docker logs cinebook-seata | grep "Server started"
  ```

> **如果 Docker Compose 还未创建**，跳到 [附录 A](#附录-a--docker-composeyml-完整内容) 复制内容。

---

## Lab 3 — 数据库初始化

`init-sql/` 目录下已预置所有 SQL 脚本。执行顺序如下：

- [x] 连接 MySQL（`127.0.0.1:3306`，root/cinebook123）
- [x] 依次执行：
  ```bash
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/01-user-db.sql
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/02-movie-db.sql
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/03-inventory-db.sql
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/04-order-db.sql
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/05-payment-db.sql
  mysql -h 127.0.0.1 -P 3306 -u root -pcinebook123 < init-sql/06-seata-db.sql
  ```
- [x] 在 MySQL 客户端验证：`SHOW DATABASES;` 能看到 6 个 `cinebook_*` 数据库

---

## Lab 4 — 用户服务 `cinebook-user`

**端口**: 8081 | **数据库**: `cinebook_user`

### 4.1 创建模块

- [ ] 在 `cinebook-parent` 下新建 Maven 子模块 `cinebook-user`

**`cinebook-user/pom.xml`**

```xml
<parent>
    <groupId>com.cinebook</groupId>
    <artifactId>cinebook-parent</artifactId>
    <version>1.0.0</version>
</parent>
<artifactId>cinebook-user</artifactId>

<dependencies>
    <dependency>
        <groupId>com.cinebook</groupId>
        <artifactId>cinebook-common</artifactId>
    </dependency>
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-web</artifactId>
    </dependency>
    <dependency>
        <groupId>com.alibaba.cloud</groupId>
        <artifactId>spring-cloud-starter-alibaba-nacos-discovery</artifactId>
    </dependency>
    <dependency>
        <groupId>com.alibaba.cloud</groupId>
        <artifactId>spring-cloud-starter-alibaba-seata</artifactId>
    </dependency>
    <dependency>
        <groupId>com.baomidou</groupId>
        <artifactId>mybatis-plus-boot-starter</artifactId>
    </dependency>
    <dependency>
        <groupId>mysql</groupId>
        <artifactId>mysql-connector-java</artifactId>
    </dependency>
    <dependency>
        <groupId>org.projectlombok</groupId>
        <artifactId>lombok</artifactId>
        <optional>true</optional>
    </dependency>
</dependencies>
```

### 4.2 配置文件

**`resources/application.yml`**

```yaml
server:
  port: 8081

spring:
  application:
    name: cinebook-user
  datasource:
    url: jdbc:mysql://localhost:3306/cinebook_user?useUnicode=true&characterEncoding=utf8&serverTimezone=Asia/Shanghai
    username: root
    password: cinebook123
    driver-class-name: com.mysql.cj.jdbc.Driver
  cloud:
    nacos:
      discovery:
        server-addr: localhost:8848

seata:
  enabled: true
  application-id: ${spring.application.name}
  tx-service-group: cinebook-tx-group
  service:
    vgroup-mapping:
      cinebook-tx-group: default
  registry:
    type: nacos
    nacos:
      server-addr: localhost:8848

mybatis-plus:
  configuration:
    map-underscore-to-camel-case: true
  global-config:
    db-config:
      logic-delete-field: deleted
      logic-delete-value: 1
      logic-not-delete-value: 0
```

### 4.3 实体类

- [x] 创建 `com/cinebook/user/entity/User.java`

```java
package com.cinebook.user.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 用户实体，对应 cinebook_user.t_user 表。
 */
@Data
@TableName("t_user")
public class User {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 用户名（唯一） */
    private String username;

    /** 密码（实际项目应 BCrypt 加密，此处简化） */
    private String password;

    /** 邮箱 */
    private String email;

    /** 手机号 */
    private String phone;

    /** 账户余额（用于购票支付） */
    private BigDecimal balance;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;

    @TableLogic
    private Integer deleted;
}
```

### 4.4 Mapper

- [x] 创建 `com/cinebook/user/mapper/UserMapper.java`

```java
package com.cinebook.user.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.cinebook.user.entity.User;
import org.apache.ibatis.annotations.Mapper;

/**
 * 用户数据访问层，继承 MyBatis-Plus BaseMapper 获得基础 CRUD。
 * 复杂查询在此接口中添加方法并在 XML 中实现。
 */
@Mapper
public interface UserMapper extends BaseMapper<User> {
    // 目前无需自定义方法，BaseMapper 已提供 selectById / update 等
}
```

### 4.5 Service 接口

- [x] 创建 `com/cinebook/user/service/UserService.java`

```java
package com.cinebook.user.service;

import com.cinebook.user.entity.User;
import java.math.BigDecimal;

/**
 * 用户业务逻辑接口。
 */
public interface UserService {

    /**
     * 用户注册。
     *
     * @param username 用户名
     * @param password 原始密码（服务内部加密）
     * @param email    邮箱
     * @param phone    手机号
     * @return 注册成功的用户对象
     * @throws com.cinebook.common.exception.BusinessException 用户名已存在时抛出
     */
    User register(String username, String password, String email, String phone);

    /**
     * 用户登录，验证成功后返回用户信息（含 Token，此处简化为直接返回对象）。
     *
     * @param username 用户名
     * @param password 原始密码
     * @return 用户对象（不含密码字段）
     * @throws com.cinebook.common.exception.BusinessException 用户名或密码错误时抛出
     */
    User login(String username, String password);

    /**
     * 根据 ID 查询用户信息（脱敏，不含密码）。
     *
     * @param userId 用户 ID
     * @return 用户对象
     */
    User getUserById(Long userId);

    /**
     * 用户账户充值。
     *
     * @param userId 用户 ID
     * @param amount 充值金额（必须 > 0）
     */
    void recharge(Long userId, BigDecimal amount);
}
```

### 4.6 Service 实现（你来完成 TODO）

- [x] 创建 `com/cinebook/user/service/impl/UserServiceImpl.java`

```java
package com.cinebook.user.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.cinebook.common.exception.BusinessException;
import com.cinebook.user.entity.User;
import com.cinebook.user.mapper.UserMapper;
import com.cinebook.user.service.UserService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 用户服务实现。
 */
@Service
@RequiredArgsConstructor
public class UserServiceImpl implements UserService {

    private final UserMapper userMapper;

    /**
     * {@inheritDoc}
     *
     * <p>实现步骤：
     * <ol>
     *   <li>通过 username 查询数据库，若已存在则抛出 BusinessException("用户名已存在")</li>
     *   <li>构建 User 对象，设置初始余额为 0，createTime 为当前时间</li>
     *   <li>调用 userMapper.insert() 保存</li>
     *   <li>返回保存后的 user（注意清空 password 字段再返回）</li>
     * </ol>
     */
    @Override
    @Transactional
    public User register(String username, String password, String email, String phone) {
        // TODO Step 1: 检查用户名是否已存在
        // 提示: userMapper.selectOne(new LambdaQueryWrapper<User>().eq(User::getUsername, username))

        // TODO Step 2: 构建 User 实体并设置字段

        // TODO Step 3: 调用 userMapper.insert(user)

        // TODO Step 4: 清空密码后返回
        throw new UnsupportedOperationException("TODO: 请实现 register 方法");
    }

    /**
     * {@inheritDoc}
     *
     * <p>实现步骤：
     * <ol>
     *   <li>根据 username 查询用户，不存在则抛异常</li>
     *   <li>比对密码（实际项目用 BCrypt，此处可用 equals 简化）</li>
     *   <li>密码错误抛出 BusinessException("用户名或密码错误")</li>
     *   <li>清空 password 字段后返回</li>
     * </ol>
     */
    @Override
    public User login(String username, String password) {
        // TODO: 实现登录逻辑
        throw new UnsupportedOperationException("TODO: 请实现 login 方法");
    }

    /**
     * {@inheritDoc}
     *
     * <p>提示: userMapper.selectById(userId)，若为 null 抛出 BusinessException(404, "用户不存在")
     */
    @Override
    public User getUserById(Long userId) {
        // TODO: 实现查询逻辑
        throw new UnsupportedOperationException("TODO: 请实现 getUserById 方法");
    }

    /**
     * {@inheritDoc}
     *
     * <p>实现步骤：
     * <ol>
     *   <li>参数校验：amount <= 0 抛出异常</li>
     *   <li>查询用户是否存在</li>
     *   <li>user.setBalance(user.getBalance().add(amount))</li>
     *   <li>userMapper.updateById(user)</li>
     * </ol>
     */
    @Override
    @Transactional
    public void recharge(Long userId, BigDecimal amount) {
        // TODO: 实现充值逻辑
        throw new UnsupportedOperationException("TODO: 请实现 recharge 方法");
    }
}
```

### 4.7 Controller

- [ ] 创建 `com/cinebook/user/controller/UserController.java`

```java
package com.cinebook.user.controller;

import com.cinebook.common.result.Result;
import com.cinebook.user.entity.User;
import com.cinebook.user.service.UserService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.Map;

/**
 * 用户服务 REST API。
 * 基础路径: /api/user
 */
@RestController
@RequestMapping("/api/user")
@RequiredArgsConstructor
public class UserController {

    private final UserService userService;

    /**
     * 用户注册接口。
     * POST /api/user/register
     * Body: { "username": "...", "password": "...", "email": "...", "phone": "..." }
     *
     * TODO: 调用 userService.register() 并包装为 Result.ok() 返回
     */
    @PostMapping("/register")
    public Result<User> register(@RequestBody Map<String, String> body) {
        // TODO: 从 body 取出各字段，调用 userService.register(...)
        throw new UnsupportedOperationException("TODO: 请实现 register 接口");
    }

    /**
     * 用户登录接口。
     * POST /api/user/login
     * Body: { "username": "...", "password": "..." }
     *
     * TODO: 调用 userService.login() 并返回用户信息
     */
    @PostMapping("/login")
    public Result<User> login(@RequestBody Map<String, String> body) {
        // TODO: 调用 userService.login(username, password)
        throw new UnsupportedOperationException("TODO: 请实现 login 接口");
    }

    /**
     * 查询用户信息接口。
     * GET /api/user/{userId}
     *
     * TODO: 调用 userService.getUserById()
     */
    @GetMapping("/{userId}")
    public Result<User> getUserInfo(@PathVariable Long userId) {
        // TODO: 调用 userService.getUserById(userId)
        throw new UnsupportedOperationException("TODO: 请实现 getUserInfo 接口");
    }

    /**
     * 账户充值接口。
     * POST /api/user/{userId}/recharge
     * Body: { "amount": 100.00 }
     *
     * TODO: 调用 userService.recharge()
     */
    @PostMapping("/{userId}/recharge")
    public Result<Void> recharge(@PathVariable Long userId,
                                  @RequestBody Map<String, BigDecimal> body) {
        // TODO: 调用 userService.recharge(userId, body.get("amount"))
        throw new UnsupportedOperationException("TODO: 请实现 recharge 接口");
    }
}
```

### 4.8 启动类

- [ ] 创建 `com/cinebook/user/UserApplication.java`

```java
package com.cinebook.user;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.cloud.client.discovery.EnableDiscoveryClient;

/**
 * 用户服务启动类。
 * 端口: 8081
 */
@SpringBootApplication(scanBasePackages = {"com.cinebook.user", "com.cinebook.common"})
@EnableDiscoveryClient
@MapperScan("com.cinebook.user.mapper")
public class UserApplication {
    public static void main(String[] args) {
        SpringApplication.run(UserApplication.class, args);
    }
}
```

- [ ] 启动 `UserApplication`，确认 Nacos 控制台出现 `cinebook-user` 服务实例

---

## Lab 5 — 电影场次服务 `cinebook-movie`

**端口**: 8082 | **数据库**: `cinebook_movie`

### 5.1 创建模块，添加与 Lab 4 相同的依赖

- [ ] 新建 `cinebook-movie` 子模块，`pom.xml` 依赖与 `cinebook-user` 一致（端口改 8082，数据库改 cinebook_movie）

### 5.2 实体类

- [ ] 创建 `com/cinebook/movie/entity/Movie.java`

```java
package com.cinebook.movie.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

/**
 * 电影实体，对应 cinebook_movie.t_movie 表。
 */
@Data
@TableName("t_movie")
public class Movie {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 电影标题 */
    private String title;

    /** 导演 */
    private String director;

    /** 时长（分钟） */
    private Integer duration;

    /** 类型，如：动作/爱情/科幻 */
    private String genre;

    /** 海报图片 URL */
    private String poster;

    /** 简介 */
    private String description;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;

    @TableLogic
    private Integer deleted;
}
```

- [ ] 创建 `com/cinebook/movie/entity/Showtime.java`

```java
package com.cinebook.movie.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 场次实体，一个电影可以有多个放映场次，对应 t_showtime 表。
 */
@Data
@TableName("t_showtime")
public class Showtime {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 关联电影 ID */
    private Long movieId;

    /** 影厅编号 */
    private String hallId;

    /** 放映开始时间 */
    private LocalDateTime startTime;

    /** 放映结束时间（由 startTime + movie.duration 计算） */
    private LocalDateTime endTime;

    /** 该场次基础票价 */
    private BigDecimal basePrice;

    /** 剩余可售座位数（冗余字段，加速查询） */
    private Integer remainSeats;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;
}
```

### 5.3 Service 接口

- [ ] 创建 `com/cinebook/movie/service/MovieService.java`

```java
package com.cinebook.movie.service;

import com.cinebook.movie.entity.Movie;
import com.cinebook.movie.entity.Showtime;
import java.util.List;

/**
 * 电影与场次业务接口。
 */
public interface MovieService {

    /**
     * 获取所有上映中的电影列表。
     *
     * @return 电影列表
     */
    List<Movie> listMovies();

    /**
     * 根据 ID 获取电影详情。
     *
     * @param movieId 电影 ID
     * @return 电影实体
     */
    Movie getMovieById(Long movieId);

    /**
     * 获取指定电影的所有场次。
     *
     * @param movieId 电影 ID
     * @return 该电影的场次列表（仅返回未来场次）
     */
    List<Showtime> listShowtimes(Long movieId);

    /**
     * 获取场次详情。
     *
     * @param showtimeId 场次 ID
     * @return 场次实体
     */
    Showtime getShowtimeById(Long showtimeId);
}
```

### 5.4 Service 实现（你来完成 TODO）

- [ ] 创建 `com/cinebook/movie/service/impl/MovieServiceImpl.java`

```java
package com.cinebook.movie.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.cinebook.common.exception.BusinessException;
import com.cinebook.movie.entity.Movie;
import com.cinebook.movie.entity.Showtime;
import com.cinebook.movie.mapper.MovieMapper;
import com.cinebook.movie.mapper.ShowtimeMapper;
import com.cinebook.movie.service.MovieService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 电影服务实现。
 */
@Service
@RequiredArgsConstructor
public class MovieServiceImpl implements MovieService {

    private final MovieMapper movieMapper;
    private final ShowtimeMapper showtimeMapper;

    /**
     * TODO: 实现查询所有电影列表。
     * 提示: movieMapper.selectList(null) 或加上 deleted=0 的条件
     */
    @Override
    public List<Movie> listMovies() {
        // TODO: 返回所有未删除的电影
        throw new UnsupportedOperationException("TODO: 请实现 listMovies");
    }

    /**
     * TODO: 实现根据 ID 查询电影，若不存在抛出 BusinessException(404, "电影不存在")
     */
    @Override
    public Movie getMovieById(Long movieId) {
        // TODO: movieMapper.selectById(movieId)，判空后返回
        throw new UnsupportedOperationException("TODO: 请实现 getMovieById");
    }

    /**
     * TODO: 实现查询指定电影的未来场次列表。
     * 提示: LambdaQueryWrapper 加条件 eq(movieId) + gt(startTime, LocalDateTime.now())
     */
    @Override
    public List<Showtime> listShowtimes(Long movieId) {
        // TODO: 查询 movieId 对应的、开始时间在未来的场次
        throw new UnsupportedOperationException("TODO: 请实现 listShowtimes");
    }

    /**
     * TODO: 实现根据 ID 查询场次，若不存在抛出异常
     */
    @Override
    public Showtime getShowtimeById(Long showtimeId) {
        // TODO: showtimeMapper.selectById(showtimeId)，判空后返回
        throw new UnsupportedOperationException("TODO: 请实现 getShowtimeById");
    }
}
```

### 5.5 Controller

- [ ] 创建 `com/cinebook/movie/controller/MovieController.java`

```java
package com.cinebook.movie.controller;

import com.cinebook.common.result.Result;
import com.cinebook.movie.entity.Movie;
import com.cinebook.movie.entity.Showtime;
import com.cinebook.movie.service.MovieService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 电影与场次 REST API。
 * 基础路径: /api/movie
 */
@RestController
@RequestMapping("/api/movie")
@RequiredArgsConstructor
public class MovieController {

    private final MovieService movieService;

    /**
     * GET /api/movie/list — 获取电影列表
     * TODO: 调用 movieService.listMovies() 返回 Result
     */
    @GetMapping("/list")
    public Result<List<Movie>> listMovies() {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/movie/{movieId} — 电影详情
     * TODO: 调用 movieService.getMovieById()
     */
    @GetMapping("/{movieId}")
    public Result<Movie> getMovie(@PathVariable Long movieId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/movie/{movieId}/showtimes — 场次列表
     * TODO: 调用 movieService.listShowtimes()
     */
    @GetMapping("/{movieId}/showtimes")
    public Result<List<Showtime>> listShowtimes(@PathVariable Long movieId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/movie/showtime/{showtimeId} — 场次详情
     * TODO: 调用 movieService.getShowtimeById()
     */
    @GetMapping("/showtime/{showtimeId}")
    public Result<Showtime> getShowtime(@PathVariable Long showtimeId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }
}
```

- [ ] 创建 `MovieApplication.java`（参照 `UserApplication.java`，包名改 `movie`，端口 8082）
- [ ] 启动验证 Nacos 中出现 `cinebook-movie`

---

## Lab 6 — 座位库存服务 `cinebook-inventory`

**端口**: 8083 | **数据库**: `cinebook_inventory`

> 这是分布式事务的**参与方之一**：OrderService 通过 Feign 调用此服务锁定座位，
> 若主事务失败，Seata 会通过 `undo_log` 自动回滚 `seat.status` 的变更。

### 6.1 创建模块，配置 application.yml（端口 8083）

### 6.2 实体类

- [ ] 创建 `com/cinebook/inventory/entity/Seat.java`

```java
package com.cinebook.inventory.entity;

import com.baomidou.mybatisplus.annotation.*;
import com.cinebook.common.enums.SeatStatus;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 座位实体，对应 cinebook_inventory.t_seat 表。
 * 每行数据表示「某影厅」在「某场次」的一个座位。
 *
 * <p><b>关键字段 status</b>：
 * <ul>
 *   <li>AVAILABLE → 可购买</li>
 *   <li>LOCKED → 被锁定（Seata 事务进行中）</li>
 *   <li>SOLD → 已售出</li>
 * </ul>
 * Seata AT 模式会在 {@code lockSeat()} 修改 status 前，自动将旧值写入 undo_log，
 * 事务回滚时自动恢复。
 */
@Data
@TableName("t_seat")
public class Seat {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 场次 ID */
    private Long showtimeId;

    /** 影厅编号 */
    private String hallId;

    /** 排号，如 A/B/C */
    private String rowNum;

    /** 列号，如 1/2/3 */
    private Integer colNum;

    /** 座位类型：NORMAL / VIP */
    private String seatType;

    /** 当前状态 */
    private SeatStatus status;

    /** 该座位票价 */
    private BigDecimal price;

    /** 锁定该座位的订单 ID（LOCKED 状态时设置，用于溯源） */
    private Long lockedByOrderId;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;
}
```

### 6.3 Service 接口

- [ ] 创建 `com/cinebook/inventory/service/SeatService.java`

```java
package com.cinebook.inventory.service;

import com.cinebook.common.dto.SeatLockDTO;
import com.cinebook.inventory.entity.Seat;
import java.util.List;

/**
 * 座位库存业务接口。
 */
public interface SeatService {

    /**
     * 查询指定场次的所有可用座位。
     *
     * @param showtimeId 场次 ID
     * @return 可用座位列表（status = AVAILABLE）
     */
    List<Seat> listAvailableSeats(Long showtimeId);

    /**
     * 锁定座位（分布式事务参与方，被 Seata 纳入全局事务）。
     *
     * <p>此方法会修改 {@code seat.status} 为 LOCKED，并设置 {@code lockedByOrderId}。
     * 由于被 {@code @Transactional} 标注，Seata AT 会记录 before-image 到 undo_log，
     * 主事务回滚时自动还原。
     *
     * @param dto 包含 seatId、showtimeId、orderId
     * @throws com.cinebook.common.exception.BusinessException 座位不存在或已被占用时抛出
     */
    void lockSeat(SeatLockDTO dto);

    /**
     * 释放座位锁定（通常由 OrderService 取消订单时主动调用，Seata 回滚也会还原）。
     *
     * @param seatId 座位 ID
     */
    void unlockSeat(Long seatId);

    /**
     * 确认座位已售出（订单支付成功后调用，将 LOCKED 改为 SOLD）。
     *
     * @param seatId 座位 ID
     */
    void confirmSold(Long seatId);
}
```

### 6.4 Service 实现（你来完成 TODO）

- [ ] 创建 `com/cinebook/inventory/service/impl/SeatServiceImpl.java`

```java
package com.cinebook.inventory.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.cinebook.common.dto.SeatLockDTO;
import com.cinebook.common.enums.SeatStatus;
import com.cinebook.common.exception.BusinessException;
import com.cinebook.inventory.entity.Seat;
import com.cinebook.inventory.mapper.SeatMapper;
import com.cinebook.inventory.service.SeatService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * 座位服务实现。
 *
 * <p><b>重要</b>：此服务中所有修改 status 的方法都必须加 {@code @Transactional}，
 * 这样 Seata AT 才能正确拦截 SQL 并生成 undo_log。
 */
@Service
@RequiredArgsConstructor
public class SeatServiceImpl implements SeatService {

    private final SeatMapper seatMapper;

    /**
     * TODO: 查询指定场次状态为 AVAILABLE 的座位列表。
     * 提示: LambdaQueryWrapper.eq(Seat::getShowtimeId, showtimeId).eq(Seat::getStatus, SeatStatus.AVAILABLE)
     */
    @Override
    public List<Seat> listAvailableSeats(Long showtimeId) {
        // TODO: 实现可用座位查询
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 实现锁定座位逻辑。
     *
     * <p>步骤：
     * <ol>
     *   <li>根据 seatId 查询座位，不存在则抛出 BusinessException(404, "座位不存在")</li>
     *   <li>检查 seat.getSeatStatus() == AVAILABLE，若不是则抛出 BusinessException("座位已被占用")</li>
     *   <li>校验 seat.getShowtimeId().equals(dto.getShowtimeId())，防止跨场次锁座</li>
     *   <li>更新 seat.status = LOCKED，seat.lockedByOrderId = dto.getOrderId()</li>
     *   <li>调用 seatMapper.updateById(seat)</li>
     * </ol>
     *
     * <p><b>注意</b>：此方法加了 @Transactional，Seata 会在执行 UPDATE 之前
     * 记录 before-image（status=AVAILABLE），回滚时还原。
     */
    @Override
    @Transactional
    public void lockSeat(SeatLockDTO dto) {
        // TODO: 实现锁座逻辑（这是分布式事务的关键参与方法）
        throw new UnsupportedOperationException("TODO: 请实现 lockSeat —— 这是分布式事务的核心方法之一！");
    }

    /**
     * TODO: 实现释放座位：将 seat.status 改回 AVAILABLE，清空 lockedByOrderId
     */
    @Override
    @Transactional
    public void unlockSeat(Long seatId) {
        // TODO: 更新 status = AVAILABLE, lockedByOrderId = null
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 实现确认售出：将 seat.status 改为 SOLD
     */
    @Override
    @Transactional
    public void confirmSold(Long seatId) {
        // TODO: 更新 status = SOLD
        throw new UnsupportedOperationException("TODO");
    }
}
```

### 6.5 Controller

- [ ] 创建 `com/cinebook/inventory/controller/SeatController.java`

```java
package com.cinebook.inventory.controller;

import com.cinebook.common.dto.SeatLockDTO;
import com.cinebook.common.result.Result;
import com.cinebook.inventory.entity.Seat;
import com.cinebook.inventory.service.SeatService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 座位库存 REST API，供 cinebook-order 通过 Feign 调用。
 * 基础路径: /api/seat
 *
 * <p>注意：这些接口被 Feign 调用时处于 Seata 全局事务上下文中（XID 通过 HTTP Header 传递）。
 */
@RestController
@RequestMapping("/api/seat")
@RequiredArgsConstructor
public class SeatController {

    private final SeatService seatService;

    /**
     * GET /api/seat/available/{showtimeId} — 获取可用座位
     * TODO: 调用 seatService.listAvailableSeats()
     */
    @GetMapping("/available/{showtimeId}")
    public Result<List<Seat>> listAvailableSeats(@PathVariable Long showtimeId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/seat/lock — 锁定座位（被 OrderService Feign 调用，处于全局事务中）
     * TODO: 调用 seatService.lockSeat()
     */
    @PostMapping("/lock")
    public Result<Void> lockSeat(@RequestBody SeatLockDTO dto) {
        // TODO: seatService.lockSeat(dto)
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/seat/unlock/{seatId} — 释放座位锁定
     * TODO: 调用 seatService.unlockSeat()
     */
    @PostMapping("/unlock/{seatId}")
    public Result<Void> unlockSeat(@PathVariable Long seatId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/seat/confirm/{seatId} — 确认售出
     * TODO: 调用 seatService.confirmSold()
     */
    @PostMapping("/confirm/{seatId}")
    public Result<Void> confirmSold(@PathVariable Long seatId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }
}
```

- [ ] 创建 `InventoryApplication.java`，端口 8083，启动验证

---

## Lab 7 — 支付服务 `cinebook-payment`

**端口**: 8084 | **数据库**: `cinebook_payment`

> 这是分布式事务的**参与方之二**：执行扣款，Seata 回滚时自动还原余额。

### 7.1 实体类

- [ ] 创建 `com/cinebook/payment/entity/Wallet.java`

```java
package com.cinebook.payment.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 用户钱包实体，对应 cinebook_payment.t_wallet 表。
 * 每个用户有且仅有一条钱包记录。
 *
 * <p>注意：{@code balance} 字段的扣减操作参与 Seata 全局事务，
 * Seata AT 会记录 before-image 以便回滚。
 */
@Data
@TableName("t_wallet")
public class Wallet {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 关联用户 ID（与 cinebook_user.t_user.id 对应，跨库，无外键约束） */
    private Long userId;

    /** 可用余额 */
    private BigDecimal balance;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
```

- [ ] 创建 `com/cinebook/payment/entity/PaymentRecord.java`

```java
package com.cinebook.payment.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 支付流水记录，每次扣款/退款均插入一条记录，对应 t_payment_record 表。
 */
@Data
@TableName("t_payment_record")
public class PaymentRecord {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 关联订单 ID */
    private Long orderId;

    /** 关联用户 ID */
    private Long userId;

    /** 金额（扣款为负，退款为正） */
    private BigDecimal amount;

    /** 操作类型：DEDUCT / REFUND */
    private String type;

    /** 支付状态：SUCCESS / FAILED */
    private String status;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;
}
```

### 7.2 Service 接口

- [ ] 创建 `com/cinebook/payment/service/PaymentService.java`

```java
package com.cinebook.payment.service;

import com.cinebook.common.dto.PaymentDTO;
import com.cinebook.payment.entity.Wallet;

/**
 * 支付业务接口。
 */
public interface PaymentService {

    /**
     * 扣减用户余额（分布式事务参与方，处于 Seata 全局事务中）。
     *
     * <p>执行步骤：
     * <ol>
     *   <li>查询 wallet by userId，不存在抛异常</li>
     *   <li>检查余额是否充足，不足抛出 BusinessException("余额不足")</li>
     *   <li>wallet.balance -= amount</li>
     *   <li>更新 wallet，插入 PaymentRecord（type=DEDUCT, status=SUCCESS）</li>
     * </ol>
     *
     * <p>Seata AT 在步骤 3 的 UPDATE 前记录 before-image，主事务回滚时自动还原余额。
     *
     * @param dto 包含 userId、orderId、amount
     * @throws com.cinebook.common.exception.BusinessException 余额不足时抛出
     */
    void deductBalance(PaymentDTO dto);

    /**
     * 退款：增加用户余额，插入 type=REFUND 的流水记录。
     *
     * @param dto 包含 userId、orderId、amount
     */
    void refundBalance(PaymentDTO dto);

    /**
     * 初始化用户钱包（用户注册时调用，或首次购票时懒初始化）。
     *
     * @param userId 用户 ID
     */
    void initWallet(Long userId);

    /**
     * 查询用户钱包信息。
     *
     * @param userId 用户 ID
     * @return 钱包实体
     */
    Wallet getWallet(Long userId);
}
```

### 7.3 Service 实现（你来完成 TODO）

- [ ] 创建 `com/cinebook/payment/service/impl/PaymentServiceImpl.java`

```java
package com.cinebook.payment.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.cinebook.common.dto.PaymentDTO;
import com.cinebook.common.exception.BusinessException;
import com.cinebook.payment.entity.PaymentRecord;
import com.cinebook.payment.entity.Wallet;
import com.cinebook.payment.mapper.PaymentRecordMapper;
import com.cinebook.payment.mapper.WalletMapper;
import com.cinebook.payment.service.PaymentService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 支付服务实现。
 */
@Service
@RequiredArgsConstructor
public class PaymentServiceImpl implements PaymentService {

    private final WalletMapper walletMapper;
    private final PaymentRecordMapper paymentRecordMapper;

    /**
     * TODO: 实现扣款逻辑（分布式事务核心参与方法）。
     *
     * <p>实现步骤：
     * <ol>
     *   <li>walletMapper.selectOne(userId) 查询钱包，null 则抛异常</li>
     *   <li>比较 wallet.balance >= dto.getAmount()，否则抛 BusinessException("余额不足")</li>
     *   <li>wallet.setBalance(wallet.getBalance().subtract(dto.getAmount()))</li>
     *   <li>walletMapper.updateById(wallet)</li>
     *   <li>构建 PaymentRecord，type="DEDUCT"，status="SUCCESS"，调用 paymentRecordMapper.insert()</li>
     * </ol>
     *
     * <b>❗ 此方法是分布式事务的关键步骤，必须加 @Transactional！</b>
     */
    @Override
    @Transactional
    public void deductBalance(PaymentDTO dto) {
        // TODO: 实现扣款
        throw new UnsupportedOperationException("TODO: 请实现 deductBalance —— 分布式事务的关键参与方法！");
    }

    /**
     * TODO: 实现退款逻辑。
     * 与 deductBalance 相反：wallet.balance += amount，type="REFUND"
     */
    @Override
    @Transactional
    public void refundBalance(PaymentDTO dto) {
        // TODO: 实现退款
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 创建初始余额为 0 的钱包，先检查是否已存在
     */
    @Override
    @Transactional
    public void initWallet(Long userId) {
        // TODO: 检查是否已有钱包，没有则 insert 新 Wallet(userId, balance=0)
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 根据 userId 查询钱包
     */
    @Override
    public Wallet getWallet(Long userId) {
        // TODO: walletMapper.selectOne(eq(userId))，null 则抛异常
        throw new UnsupportedOperationException("TODO");
    }
}
```

### 7.4 Controller

- [ ] 创建 `com/cinebook/payment/controller/PaymentController.java`

```java
package com.cinebook.payment.controller;

import com.cinebook.common.dto.PaymentDTO;
import com.cinebook.common.result.Result;
import com.cinebook.payment.entity.Wallet;
import com.cinebook.payment.service.PaymentService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

/**
 * 支付服务 REST API。
 * 基础路径: /api/payment
 * 主要被 cinebook-order 通过 Feign 调用。
 */
@RestController
@RequestMapping("/api/payment")
@RequiredArgsConstructor
public class PaymentController {

    private final PaymentService paymentService;

    /**
     * POST /api/payment/deduct — 扣款（被 OrderService Feign 调用，处于全局事务）
     * TODO: 调用 paymentService.deductBalance(dto)
     */
    @PostMapping("/deduct")
    public Result<Void> deductBalance(@RequestBody PaymentDTO dto) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/payment/refund — 退款
     * TODO: 调用 paymentService.refundBalance(dto)
     */
    @PostMapping("/refund")
    public Result<Void> refundBalance(@RequestBody PaymentDTO dto) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/payment/wallet/init/{userId} — 初始化钱包
     * TODO: 调用 paymentService.initWallet(userId)
     */
    @PostMapping("/wallet/init/{userId}")
    public Result<Void> initWallet(@PathVariable Long userId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/payment/wallet/{userId} — 查询余额
     * TODO: 调用 paymentService.getWallet(userId)
     */
    @GetMapping("/wallet/{userId}")
    public Result<Wallet> getWallet(@PathVariable Long userId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }
}
```

- [ ] 创建 `PaymentApplication.java`，端口 8084，启动验证

---

## Lab 8 — 订单服务 `cinebook-order` ★ 分布式事务核心 ★

**端口**: 8085 | **数据库**: `cinebook_order`

> 这是整个 Lab 的核心！你将在这里使用 `@GlobalTransactional` 完成跨服务原子操作。

### 8.1 创建模块，pom.xml 需额外添加 Feign 依赖

```xml
<dependencies>
    <!-- ... 与其他服务相同的依赖 ... -->

    <!-- OpenFeign：用于同步调用 inventory 和 payment 服务 -->
    <dependency>
        <groupId>org.springframework.cloud</groupId>
        <artifactId>spring-cloud-starter-openfeign</artifactId>
    </dependency>

    <!-- RocketMQ：购票成功后发消息给 notify 服务 -->
    <dependency>
        <groupId>org.apache.rocketmq</groupId>
        <artifactId>rocketmq-spring-boot-starter</artifactId>
    </dependency>
</dependencies>
```

### 8.2 application.yml

```yaml
server:
  port: 8085

spring:
  application:
    name: cinebook-order
  datasource:
    url: jdbc:mysql://localhost:3306/cinebook_order?useUnicode=true&characterEncoding=utf8&serverTimezone=Asia/Shanghai
    username: root
    password: cinebook123
    driver-class-name: com.mysql.cj.jdbc.Driver
  cloud:
    nacos:
      discovery:
        server-addr: localhost:8848

rocketmq:
  name-server: localhost:9876
  # 购票成功通知 Topic
  producer:
    group: cinebook-order-producer
    send-message-timeout: 3000

seata:
  enabled: true
  application-id: ${spring.application.name}
  tx-service-group: cinebook-tx-group
  service:
    vgroup-mapping:
      cinebook-tx-group: default
  registry:
    type: nacos
    nacos:
      server-addr: localhost:8848

cinebook:
  mq:
    topic:
      order-success: cinebook-order-success  # 购票成功消息 Topic
      order-cancel: cinebook-order-cancel    # 订单取消消息 Topic
```

### 8.3 实体类

- [ ] 创建 `com/cinebook/order/entity/Order.java`

```java
package com.cinebook.order.entity;

import com.baomidou.mybatisplus.annotation.*;
import com.cinebook.common.enums.OrderStatus;
import lombok.Builder;
import lombok.Data;
import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * 订单实体，对应 cinebook_order.t_order 表。
 *
 * <p>订单状态由 OrderStatus 枚举驱动：
 * PENDING（刚创建）→ PAID（支付成功）→ CANCELLED（已取消）→ REFUNDED（已退款）
 */
@Data
@Builder
@TableName("t_order")
public class Order {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 18位订单号（雪花 ID 转字符串），对外展示 */
    private String orderNo;

    /** 用户 ID（冗余自 cinebook_user） */
    private Long userId;

    /** 场次 ID */
    private Long showtimeId;

    /** 座位 ID */
    private Long seatId;

    /** 电影名称（冗余字段，避免跨服务查询） */
    private String movieTitle;

    /** 场次时间（冗余字段） */
    private LocalDateTime showTime;

    /** 座位描述，如「A排3号·VIP」 */
    private String seatInfo;

    /** 订单金额 */
    private BigDecimal amount;

    /** 订单状态 */
    private OrderStatus status;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;

    @TableField(fill = FieldFill.INSERT_UPDATE)
    private LocalDateTime updateTime;
}
```

### 8.4 Feign 客户端

- [ ] 创建 `com/cinebook/order/feign/InventoryFeignClient.java`

```java
package com.cinebook.order.feign;

import com.cinebook.common.dto.SeatLockDTO;
import com.cinebook.common.result.Result;
import com.cinebook.inventory.entity.Seat;
import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 调用 cinebook-inventory 服务的 Feign 客户端。
 *
 * <p>当此客户端在 {@code @GlobalTransactional} 方法中被调用时，
 * Seata 会通过 HTTP Header 将 XID（全局事务 ID）传递给 cinebook-inventory，
 * 使其自动加入当前全局事务。
 */
@FeignClient(name = "cinebook-inventory", path = "/api/seat")
public interface InventoryFeignClient {

    /**
     * 获取场次可用座位列表。
     *
     * @param showtimeId 场次 ID
     * @return 可用座位列表
     */
    @GetMapping("/available/{showtimeId}")
    Result<List<Seat>> listAvailableSeats(@PathVariable Long showtimeId);

    /**
     * 锁定座位。
     * 此调用在 @GlobalTransactional 方法中执行，cinebook-inventory 自动加入全局事务。
     *
     * @param dto 锁座请求
     * @return 操作结果
     */
    @PostMapping("/lock")
    Result<Void> lockSeat(@RequestBody SeatLockDTO dto);

    /**
     * 确认座位已售出。
     *
     * @param seatId 座位 ID
     */
    @PostMapping("/confirm/{seatId}")
    Result<Void> confirmSold(@PathVariable Long seatId);
}
```

- [ ] 创建 `com/cinebook/order/feign/PaymentFeignClient.java`

```java
package com.cinebook.order.feign;

import com.cinebook.common.dto.PaymentDTO;
import com.cinebook.common.result.Result;
import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;

/**
 * 调用 cinebook-payment 服务的 Feign 客户端。
 *
 * <p>与 {@link InventoryFeignClient} 同理，调用处于全局事务上下文中，
 * Seata 通过 Header 传递 XID。
 */
@FeignClient(name = "cinebook-payment", path = "/api/payment")
public interface PaymentFeignClient {

    /**
     * 扣减用户余额。
     * 此调用在 @GlobalTransactional 方法中执行，cinebook-payment 自动加入全局事务。
     *
     * @param dto 包含 userId、orderId、amount
     */
    @PostMapping("/deduct")
    Result<Void> deductBalance(@RequestBody PaymentDTO dto);

    /**
     * 退款（订单取消时调用）。
     *
     * @param dto 包含 userId、orderId、amount
     */
    @PostMapping("/refund")
    Result<Void> refundBalance(@RequestBody PaymentDTO dto);
}
```

### 8.5 Service 接口

- [ ] 创建 `com/cinebook/order/service/OrderService.java`

```java
package com.cinebook.order.service;

import com.cinebook.common.dto.BookingRequest;
import com.cinebook.common.dto.BookingResponse;
import com.cinebook.order.entity.Order;
import java.util.List;

/**
 * 订单业务接口。
 */
public interface OrderService {

    /**
     * 购票核心方法，跨越三个微服务，使用 Seata 全局事务保证原子性。
     *
     * <p>事务流程：
     * <pre>
     * @GlobalTransactional
     * bookTicket():
     *   1. inventoryFeignClient.lockSeat()   → cinebook-inventory 加入全局事务
     *   2. orderMapper.insert(order)          → cinebook-order 本地事务
     *   3. paymentFeignClient.deductBalance() → cinebook-payment 加入全局事务
     *
     *   全部成功 → Seata 全局提交
     *   任意失败 → Seata 全局回滚（三个数据库均恢复）
     *
     *   提交成功后 → 发送 RocketMQ 消息（解耦通知）
     * </pre>
     *
     * @param request 购票请求（userId、showtimeId、seatId、amount）
     * @return 购票成功响应（订单号、电影信息、座位信息）
     * @throws com.cinebook.common.exception.BusinessException 座位已占用/余额不足等业务错误
     */
    BookingResponse bookTicket(BookingRequest request);

    /**
     * 取消订单，退款并释放座位。
     *
     * @param orderId 订单 ID
     * @param userId  操作用户 ID（只能取消自己的订单）
     */
    void cancelOrder(Long orderId, Long userId);

    /**
     * 分页查询用户的订单列表。
     *
     * @param userId 用户 ID
     * @return 该用户的所有订单（按创建时间倒序）
     */
    List<Order> listOrders(Long userId);

    /**
     * 获取订单详情。
     *
     * @param orderId 订单 ID
     * @return 订单实体
     */
    Order getOrderDetail(Long orderId);
}
```

### 8.6 Service 实现（你来完成 TODO）——★ 最重要的 Lab ★

- [ ] 创建 `com/cinebook/order/service/impl/OrderServiceImpl.java`

```java
package com.cinebook.order.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.cinebook.common.dto.*;
import com.cinebook.common.enums.OrderStatus;
import com.cinebook.common.exception.BusinessException;
import com.cinebook.order.entity.Order;
import com.cinebook.order.feign.InventoryFeignClient;
import com.cinebook.order.feign.PaymentFeignClient;
import com.cinebook.order.mapper.OrderMapper;
import com.cinebook.order.service.OrderService;
import io.seata.spring.annotation.GlobalTransactional;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.apache.rocketmq.spring.core.RocketMQTemplate;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 订单服务实现。
 *
 * <p><b>核心方法</b>：{@link #bookTicket(BookingRequest)}，这里你将第一次使用
 * {@code @GlobalTransactional} 注解实现跨服务分布式事务。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class OrderServiceImpl implements OrderService {

    private final OrderMapper orderMapper;
    private final InventoryFeignClient inventoryFeignClient;
    private final PaymentFeignClient paymentFeignClient;
    private final RocketMQTemplate rocketMQTemplate;

    @Value("${cinebook.mq.topic.order-success}")
    private String orderSuccessTopic;

    @Value("${cinebook.mq.topic.order-cancel}")
    private String orderCancelTopic;

    /**
     * ★★★ 最重要的 TODO ★★★
     *
     * <p>实现步骤（严格按此顺序）：
     *
     * <ol>
     *   <li><b>添加 @GlobalTransactional 注解</b>（告诉 Seata 开启全局事务）</li>
     *   <li>构建一个 PENDING 状态的 Order 对象，生成 orderNo = String.valueOf(雪花ID)</li>
     *   <li>调用 orderMapper.insert(order) 先保存订单（拿到 order.id）</li>
     *   <li>构建 SeatLockDTO(seatId, showtimeId, orderId)，
     *       调用 inventoryFeignClient.lockSeat(dto)，
     *       检查返回 Result.code != 200 则抛出 BusinessException</li>
     *   <li>构建 PaymentDTO(userId, orderId, amount)，
     *       调用 paymentFeignClient.deductBalance(dto)，
     *       检查返回 Result.code != 200 则抛出 BusinessException</li>
     *   <li>更新订单状态为 PAID：order.setStatus(PAID)，orderMapper.updateById(order)</li>
     *   <li>确认座位已售：inventoryFeignClient.confirmSold(seatId)</li>
     *   <li><b>全局事务已提交后</b>，发送 RocketMQ 消息（不在 @GlobalTransactional 内，
     *       在事务提交后发送，防止回滚后消息已发出）：
     *       rocketMQTemplate.convertAndSend(orderSuccessTopic, buildNotifyMessage(order))</li>
     *   <li>构建并返回 BookingResponse</li>
     * </ol>
     *
     * <p><b>思考题</b>：如果第 5 步扣款失败（余额不足），
     * Seata 会如何处理第 3 步插入的订单和第 4 步锁定的座位？
     * （答案：通过 undo_log 自动回滚，无需你手动处理）
     */
    @Override
    // TODO Step 1: 在此方法上添加 @GlobalTransactional 注解
    // @GlobalTransactional(name = "cinebook-book-ticket", rollbackFor = Exception.class)
    public BookingResponse bookTicket(BookingRequest request) {
        log.info("开始购票流程: userId={}, showtimeId={}, seatId={}",
                request.getUserId(), request.getShowtimeId(), request.getSeatId());

        // TODO Step 2: 构建并保存 PENDING 状态的订单
        // Order order = Order.builder()
        //     .orderNo(String.valueOf(System.currentTimeMillis())) // 简化，实际用雪花ID
        //     .userId(request.getUserId())
        //     .showtimeId(request.getShowtimeId())
        //     .seatId(request.getSeatId())
        //     .amount(request.getAmount())
        //     .status(OrderStatus.PENDING)
        //     .build();
        // orderMapper.insert(order);

        // TODO Step 3: 通过 Feign 锁定座位（cinebook-inventory 自动加入全局事务）
        // SeatLockDTO lockDTO = new SeatLockDTO(request.getSeatId(), request.getShowtimeId(), order.getId());
        // Result<Void> lockResult = inventoryFeignClient.lockSeat(lockDTO);
        // if (lockResult.getCode() != 200) { throw new BusinessException(lockResult.getMessage()); }

        // TODO Step 4: 通过 Feign 扣款（cinebook-payment 自动加入全局事务）
        // PaymentDTO paymentDTO = new PaymentDTO(request.getUserId(), order.getId(), request.getAmount());
        // Result<Void> payResult = paymentFeignClient.deductBalance(paymentDTO);
        // if (payResult.getCode() != 200) { throw new BusinessException(payResult.getMessage()); }

        // TODO Step 5: 更新订单为 PAID，确认座位售出

        // TODO Step 6: 发送 RocketMQ 消息通知（在事务提交后）
        // rocketMQTemplate.convertAndSend(orderSuccessTopic, order.getOrderNo());

        // TODO Step 7: 构建并返回 BookingResponse
        throw new UnsupportedOperationException("TODO: 请实现 bookTicket —— 这是整个 Lab 的核心！");
    }

    /**
     * TODO: 实现取消订单。
     *
     * <p>步骤：
     * <ol>
     *   <li>查询订单，校验存在且属于该 userId，否则抛异常</li>
     *   <li>只有 PENDING/PAID 状态可取消</li>
     *   <li>调用 paymentFeignClient.refundBalance() 退款</li>
     *   <li>调用 inventoryFeignClient.unlockSeat() 释放座位（如果服务存在该接口）</li>
     *   <li>更新订单状态为 CANCELLED</li>
     *   <li>发送 RocketMQ 取消消息：rocketMQTemplate.convertAndSend(orderCancelTopic, ...)</li>
     * </ol>
     */
    @Override
    public void cancelOrder(Long orderId, Long userId) {
        // TODO: 实现取消订单
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 查询用户所有订单，按创建时间倒序。
     */
    @Override
    public List<Order> listOrders(Long userId) {
        // TODO: orderMapper.selectList(new LambdaQueryWrapper<Order>().eq(Order::getUserId, userId).orderByDesc(Order::getCreateTime))
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 根据 orderId 查询订单详情，不存在抛异常。
     */
    @Override
    public Order getOrderDetail(Long orderId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }
}
```

### 8.7 Controller

- [ ] 创建 `com/cinebook/order/controller/OrderController.java`

```java
package com.cinebook.order.controller;

import com.cinebook.common.dto.BookingRequest;
import com.cinebook.common.dto.BookingResponse;
import com.cinebook.common.result.Result;
import com.cinebook.order.entity.Order;
import com.cinebook.order.service.OrderService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

/**
 * 订单服务 REST API。
 * 基础路径: /api/order
 */
@RestController
@RequestMapping("/api/order")
@RequiredArgsConstructor
public class OrderController {

    private final OrderService orderService;

    /**
     * POST /api/order/book — 购票（触发分布式事务）
     * TODO: 调用 orderService.bookTicket(request)，成功返回 BookingResponse
     */
    @PostMapping("/book")
    public Result<BookingResponse> bookTicket(@RequestBody BookingRequest request) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * POST /api/order/{orderId}/cancel — 取消订单
     * Body: { "userId": 123 }
     * TODO: 调用 orderService.cancelOrder(orderId, userId)
     */
    @PostMapping("/{orderId}/cancel")
    public Result<Void> cancelOrder(@PathVariable Long orderId,
                                     @RequestBody Map<String, Long> body) {
        // TODO: orderService.cancelOrder(orderId, body.get("userId"))
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/order/list/{userId} — 获取用户订单列表
     * TODO: 调用 orderService.listOrders(userId)
     */
    @GetMapping("/list/{userId}")
    public Result<List<Order>> listOrders(@PathVariable Long userId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * GET /api/order/{orderId} — 订单详情
     * TODO: 调用 orderService.getOrderDetail(orderId)
     */
    @GetMapping("/{orderId}")
    public Result<Order> getOrderDetail(@PathVariable Long orderId) {
        // TODO
        throw new UnsupportedOperationException("TODO");
    }
}
```

### 8.8 启动类（需要 @EnableFeignClients）

- [ ] 创建 `com/cinebook/order/OrderApplication.java`

```java
package com.cinebook.order;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.cloud.client.discovery.EnableDiscoveryClient;
import org.springframework.cloud.openfeign.EnableFeignClients;

/**
 * 订单服务启动类。
 * 端口: 8085
 *
 * @EnableFeignClients 开启 Feign 支持，扫描 feign 包下的接口
 */
@SpringBootApplication(scanBasePackages = {"com.cinebook.order", "com.cinebook.common"})
@EnableDiscoveryClient
@EnableFeignClients(basePackages = "com.cinebook.order.feign")
@MapperScan("com.cinebook.order.mapper")
public class OrderApplication {
    public static void main(String[] args) {
        SpringApplication.run(OrderApplication.class, args);
    }
}
```

- [ ] 启动所有已完成服务，在 Nacos 确认 `cinebook-order` 注册成功

---

## Lab 9 — 通知服务 `cinebook-notify` ★ MQ 解耦核心 ★

**端口**: 8086 | **数据库**: `cinebook_notify`（仅存通知日志）

> 此服务与 cinebook-order **完全解耦**：订单服务只管发消息，不关心通知是否成功。
> 通知服务挂了，消息会堆积在 RocketMQ；服务恢复后自动消费，实现最终一致性。

### 9.1 pom.xml（核心依赖：RocketMQ）

```xml
<dependencies>
    <dependency>
        <groupId>com.cinebook</groupId>
        <artifactId>cinebook-common</artifactId>
    </dependency>
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-web</artifactId>
    </dependency>
    <dependency>
        <groupId>com.alibaba.cloud</groupId>
        <artifactId>spring-cloud-starter-alibaba-nacos-discovery</artifactId>
    </dependency>
    <!-- 不需要 Seata，通知服务不参与分布式事务 -->
    <dependency>
        <groupId>org.apache.rocketmq</groupId>
        <artifactId>rocketmq-spring-boot-starter</artifactId>
    </dependency>
    <dependency>
        <groupId>com.baomidou</groupId>
        <artifactId>mybatis-plus-boot-starter</artifactId>
    </dependency>
    <dependency>
        <groupId>mysql</groupId>
        <artifactId>mysql-connector-java</artifactId>
    </dependency>
    <dependency>
        <groupId>org.projectlombok</groupId>
        <artifactId>lombok</artifactId>
        <optional>true</optional>
    </dependency>
</dependencies>
```

### 9.2 application.yml

```yaml
server:
  port: 8086

spring:
  application:
    name: cinebook-notify
  datasource:
    url: jdbc:mysql://localhost:3306/cinebook_notify?useUnicode=true&characterEncoding=utf8&serverTimezone=Asia/Shanghai
    username: root
    password: cinebook123
  cloud:
    nacos:
      discovery:
        server-addr: localhost:8848

rocketmq:
  name-server: localhost:9876
  consumer:
    group: cinebook-notify-consumer
```

### 9.3 通知日志实体

- [ ] 创建 `com/cinebook/notify/entity/NotifyLog.java`

```java
package com.cinebook.notify.entity;

import com.baomidou.mybatisplus.annotation.*;
import lombok.Data;
import java.time.LocalDateTime;

/**
 * 通知日志，记录每条消息的处理结果，对应 t_notify_log 表。
 */
@Data
@TableName("t_notify_log")
public class NotifyLog {

    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    /** 消息 Topic */
    private String topic;

    /** 消息内容（JSON 或简单字符串） */
    private String content;

    /** 处理状态：SUCCESS / FAILED */
    private String status;

    /** 失败原因（可选） */
    private String errorMsg;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createTime;
}
```

### 9.4 通知 Service

- [ ] 创建 `com/cinebook/notify/service/NotifyService.java`

```java
package com.cinebook.notify.service;

/**
 * 通知发送业务接口。
 * 实际项目中会对接邮件服务（JavaMail）或短信网关，此处简化为日志输出。
 */
public interface NotifyService {

    /**
     * 发送购票成功通知（邮件/短信/站内信）。
     *
     * @param orderNo 订单号（从消息中解析，再查询详情）
     */
    void sendBookingSuccessNotify(String orderNo);

    /**
     * 发送订单取消通知。
     *
     * @param orderNo 订单号
     */
    void sendOrderCancelNotify(String orderNo);
}
```

- [ ] 创建 `com/cinebook/notify/service/impl/NotifyServiceImpl.java`

```java
package com.cinebook.notify.service.impl;

import com.cinebook.notify.entity.NotifyLog;
import com.cinebook.notify.mapper.NotifyLogMapper;
import com.cinebook.notify.service.NotifyService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;

/**
 * 通知服务实现（此 Lab 中简化为日志输出，实际项目替换为邮件/短信 SDK）。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class NotifyServiceImpl implements NotifyService {

    private final NotifyLogMapper notifyLogMapper;

    /**
     * TODO: 实现购票成功通知逻辑。
     *
     * <p>步骤：
     * <ol>
     *   <li>log.info("发送购票成功通知，订单号: {}", orderNo)</li>
     *   <li>模拟发送（可以 Thread.sleep(100) 模拟网络延迟）</li>
     *   <li>保存通知日志到 t_notify_log（status=SUCCESS）</li>
     * </ol>
     *
     * <p>进阶：集成 Spring Boot Mail，实际发邮件到 request.getUserEmail()
     */
    @Override
    public void sendBookingSuccessNotify(String orderNo) {
        // TODO: 发送通知 + 记录日志
        log.info("[NOTIFY] 购票成功通知 - 订单号: {} (TODO: 实现真实通知逻辑)", orderNo);
        // TODO: 构建 NotifyLog 并 insert
        throw new UnsupportedOperationException("TODO");
    }

    /**
     * TODO: 实现订单取消通知，与 sendBookingSuccessNotify 逻辑类似
     */
    @Override
    public void sendOrderCancelNotify(String orderNo) {
        // TODO
        log.info("[NOTIFY] 订单取消通知 - 订单号: {} (TODO: 实现真实通知逻辑)", orderNo);
        throw new UnsupportedOperationException("TODO");
    }
}
```

### 9.5 RocketMQ Consumer（MQ 解耦核心）

- [ ] 创建 `com/cinebook/notify/consumer/OrderNotifyConsumer.java`

```java
package com.cinebook.notify.consumer;

import com.cinebook.notify.service.NotifyService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.apache.rocketmq.spring.annotation.RocketMQMessageListener;
import org.apache.rocketmq.spring.core.RocketMQListener;
import org.springframework.stereotype.Component;

/**
 * 购票成功消息消费者，监听 cinebook-order-success Topic。
 *
 * <p>解耦原理：
 * <ul>
 *   <li>OrderService（生产者）只需 {@code rocketMQTemplate.convertAndSend()} 发消息，
 *       不需要知道谁在消费，不需要等待结果。</li>
 *   <li>NotifyService（消费者）独立运行，宕机不影响主流程，
 *       重启后从 RocketMQ 继续消费未处理的消息。</li>
 * </ul>
 *
 * <p>RocketMQ 保证消息至少投递一次（at-least-once），消费者需实现幂等逻辑
 * （此 Lab 简化处理，实际项目在 NotifyLog 中用 orderNo 去重）。
 */
@Slf4j
@Component
@RocketMQMessageListener(
        // 监听的 Topic，与 OrderServiceImpl 中发送的 Topic 一致
        topic = "cinebook-order-success",
        // 消费者组名，同一 group 的多实例负载均衡消费
        consumerGroup = "cinebook-notify-consumer-success"
)
@RequiredArgsConstructor
public class OrderNotifyConsumer implements RocketMQListener<String> {

    private final NotifyService notifyService;

    /**
     * TODO: 实现消息消费逻辑。
     *
     * <p>步骤：
     * <ol>
     *   <li>log.info("收到购票成功消息: {}", message)</li>
     *   <li>调用 notifyService.sendBookingSuccessNotify(message)</li>
     *   <li>异常处理：若 notifyService 抛异常，RocketMQ 会重试（默认 16 次），
     *       记录错误日志即可，不要 try-catch 吃掉异常</li>
     * </ol>
     *
     * @param message 消息体，即 orderNo（由 OrderServiceImpl 发送）
     */
    @Override
    public void onMessage(String message) {
        // TODO: 调用 notifyService.sendBookingSuccessNotify(message)
        log.info("[MQ Consumer] 收到购票成功消息: {}", message);
        throw new UnsupportedOperationException("TODO: 请实现消息消费逻辑");
    }
}
```

- [ ] 创建 `com/cinebook/notify/consumer/OrderCancelConsumer.java`（参照上方，监听 `cinebook-order-cancel` Topic，调用 `sendOrderCancelNotify`）
- [ ] 创建 `NotifyApplication.java`，端口 8086，启动验证

---

## Lab 10 — API 网关 `cinebook-gateway`

**端口**: 8080 | 无数据库

### 10.1 pom.xml（使用 Gateway，不能引入 Web）

```xml
<dependencies>
    <dependency>
        <groupId>org.springframework.cloud</groupId>
        <artifactId>spring-cloud-starter-gateway</artifactId>
    </dependency>
    <dependency>
        <groupId>com.alibaba.cloud</groupId>
        <artifactId>spring-cloud-starter-alibaba-nacos-discovery</artifactId>
    </dependency>
    <dependency>
        <groupId>org.springframework.cloud</groupId>
        <artifactId>spring-cloud-starter-loadbalancer</artifactId>
    </dependency>
</dependencies>
```

### 10.2 application.yml（路由配置，已为你写好）

```yaml
server:
  port: 8080

spring:
  application:
    name: cinebook-gateway
  cloud:
    nacos:
      discovery:
        server-addr: localhost:8848
    gateway:
      discovery:
        locator:
          enabled: true  # 自动从 Nacos 发现服务
      routes:
        - id: user-route
          uri: lb://cinebook-user          # lb:// 使用负载均衡
          predicates:
            - Path=/api/user/**
          filters:
            - StripPrefix=0

        - id: movie-route
          uri: lb://cinebook-movie
          predicates:
            - Path=/api/movie/**
          filters:
            - StripPrefix=0

        - id: inventory-route
          uri: lb://cinebook-inventory
          predicates:
            - Path=/api/seat/**
          filters:
            - StripPrefix=0

        - id: order-route
          uri: lb://cinebook-order
          predicates:
            - Path=/api/order/**
          filters:
            - StripPrefix=0

        - id: payment-route
          uri: lb://cinebook-payment
          predicates:
            - Path=/api/payment/**
          filters:
            - StripPrefix=0

      # 开启跨域，允许前端 localhost:5173 访问
      globalcors:
        cors-configurations:
          '[/**]':
            allowedOriginPatterns: "*"
            allowedMethods: "*"
            allowedHeaders: "*"
            allowCredentials: true
```

- [ ] 创建 `GatewayApplication.java`，启动网关（端口 8080）
- [ ] 验证：`curl http://localhost:8080/api/movie/list` 能路由到 cinebook-movie

---

## Lab 11 — 联调与测试

### 11.1 启动前端

- [ ] 进入 `cinebook-lab/cinebook-frontend` 目录
  ```bash
  npm install
  npm run dev
  # 访问 http://localhost:5173
  ```

### 11.2 验证各服务健康

- [ ] Nacos 控制台确认 6 个服务均已注册：
  `cinebook-user` `cinebook-movie` `cinebook-inventory` `cinebook-payment` `cinebook-order` `cinebook-notify`

### 11.3 功能测试清单

- [ ] **用户注册**：POST `http://localhost:8080/api/user/register`
  ```json
  { "username": "alice", "password": "123456", "email": "alice@test.com", "phone": "13800001234" }
  ```
- [ ] **用户充值**：POST `http://localhost:8080/api/payment/wallet/init/{userId}` → 初始化钱包
- [ ] **查看电影列表**：GET `http://localhost:8080/api/movie/list`
- [ ] **查看场次可用座位**：GET `http://localhost:8080/api/seat/available/{showtimeId}`

### 11.4 ★ 分布式事务测试

- [ ] **正常购票**：POST `http://localhost:8080/api/order/book`
  ```json
  {
    "userId": 1,
    "showtimeId": 1,
    "seatId": 1,
    "amount": 88.00
  }
  ```
  **预期**：订单创建成功，座位变 SOLD，余额减少，通知日志有记录

- [ ] **余额不足测试（验证回滚）**：
  1. 将用户余额手动改为 0：`UPDATE t_wallet SET balance=0 WHERE user_id=1`
  2. 再次调用购票接口
  3. **预期**：接口返回「余额不足」，座位状态回滚为 AVAILABLE（Seata AT 自动回滚），订单记录被回滚（不存在）

- [ ] **验证 undo_log**：购票失败后，`SELECT * FROM cinebook_order.undo_log` 确认回滚记录（Seata 提交后会清除 undo_log，失败期间可以看到）

### 11.5 ★ MQ 解耦测试

- [ ] 停止 `cinebook-notify` 服务（模拟通知服务宕机）
- [ ] 重新执行购票（分布式事务不受影响，购票仍然成功）
- [ ] 启动 `cinebook-notify`（服务恢复）
- [ ] 观察 RocketMQ Dashboard 中积压的消息被自动消费，`t_notify_log` 出现新记录

---

## 附录

### 附录 A — docker-compose.yml 完整内容

> 文件已预置于 `cinebook-lab/docker-compose.yml`，无需手动创建。
> 如需重置环境：`docker-compose down -v && docker-compose up -d`

### 附录 B — Seata AT 模式原理深度解析

```
Seata AT 模式关键组件：
  TC（Transaction Coordinator）: Seata Server，协调全局事务
  TM（Transaction Manager）: @GlobalTransactional 所在服务，发起和提交/回滚
  RM（Resource Manager）: 每个参与事务的服务，管理本地事务和 undo_log

两阶段提交流程：
  Phase 1 (Try):
    RM 执行本地 SQL
    Seata 代理 DataSource，拦截 SQL，在执行前记录 before-image，执行后记录 after-image
    将 before/after image 写入 undo_log 表
    本地事务提交（但 Seata 全局事务未提交）

  Phase 2 (Commit):
    TC 通知所有 RM：全局事务成功
    各 RM 删除 undo_log（清理）

  Phase 2 (Rollback):
    TC 通知所有 RM：全局事务失败
    各 RM 读取 undo_log，用 before-image 反向生成 UPDATE SQL，还原数据
    删除 undo_log
```

### 附录 C — RocketMQ 消息可靠性保证

```
生产者可靠性：
  - 同步发送（convertAndSend）：等待 Broker 确认后返回
  - 若 Broker 不可用，发送失败，不会丢消息（主流程会感知到异常）
  - 此 Lab 将 MQ 发送放在 @GlobalTransactional 外部，避免事务回滚后消息已发出

消费者可靠性：
  - at-least-once：消息至少被消费一次
  - 消费失败（抛异常）→ RocketMQ 重试（延时递增，最多 16 次）
  - 超过重试次数 → 进入死信队列（Dead Letter Queue）

幂等性处理（进阶）：
  - 在 t_notify_log 中以 orderNo 为唯一键
  - 消费前检查是否已处理，避免重复通知
```

### 附录 D — 常见问题

**Q: 分布式事务没有回滚，undo_log 也没有数据？**
A: 检查 `seata.enabled=true` 是否配置；检查 `undo_log` 表是否在每个服务的数据库中创建。

**Q: Feign 调用报 Connection refused？**
A: 确认目标服务已启动并在 Nacos 注册；检查 `@EnableFeignClients` 是否在 OrderApplication 上。

**Q: RocketMQ 消息发出但 Consumer 没有收到？**
A: 检查 Consumer 的 `topic` 是否与 Producer 发送的 Topic 完全一致；检查 RocketMQ nameserver 地址配置。

**Q: 如何在 IDEA 中同时启动多个 Spring Boot 服务？**
A: 在 Run Configurations 中为每个服务创建独立配置；或使用 IDEA 的 Services 面板统一管理。

---

*祝你 coding 愉快！遇到问题先查附录，再看日志，最后看源码。*
