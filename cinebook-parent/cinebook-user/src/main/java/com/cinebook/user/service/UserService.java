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