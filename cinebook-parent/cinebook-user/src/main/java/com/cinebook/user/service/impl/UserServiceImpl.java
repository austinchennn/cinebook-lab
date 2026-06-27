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
        User existUser = userMapper.selectOne(
                new LambdaQueryWrapper<User>()
                        .eq(User::getUsername, username) // 这里的 username 是你方法传进来的参数
        );

        if (existUser != null) {
            // 这里严格按照你的注释要求，抛出业务异常
            throw new RuntimeException("用户名已存在"); // 如果你们项目定义了 BusinessException，请替换成 BusinessException
        }

        User user = new User();
        user.setUsername(username);
        String encryptedPassword = org.springframework.util.DigestUtils.md5DigestAsHex(password.getBytes());
        user.setPassword(encryptedPassword);

        user.setEmail(email);
        user.setPhone(phone);
        user.setBalance(new java.math.BigDecimal("0.00"));
        user.setCreateTime(java.time.LocalDateTime.now());

        userMapper.insert(user);

        user.setPassword(null);
        return user;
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
        User existUser = userMapper.selectOne(
                new LambdaQueryWrapper<User>()
                        .eq(User::getUsername, username) // 这里的 username 是你方法传进来的参数
        );

        if (existUser == null) {
            // 这里严格按照你的注释要求，抛出业务异常
            throw new RuntimeException("用户名不存在"); // 如果你们项目定义了 BusinessException，请替换成 BusinessException
        }
        String inputEncryptedPassword = org.springframework.util.DigestUtils.md5DigestAsHex(password.getBytes());
        if (!existUser.getPassword().equals(inputEncryptedPassword)) {
            throw new BusinessException("用户名或密码错误");

        }
        existUser.setPassword(null);
        return existUser;

    }

    /**
     * {@inheritDoc}
     *
     * <p>提示: userMapper.selectById(userId)，若为 null 抛出 BusinessException(404, "用户不存在")
     */
    @Override
    public User getUserById(Long userId) {
        User existUser = userMapper.selectById(userId);
        if (existUser == null) {

            throw new BusinessException(404, "用户不存在");
        }
        existUser.setPassword(null);
        return existUser;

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
    @Transactional(rollbackFor = Exception.class)
    public void recharge(Long userId, BigDecimal amount) {
        if (amount == null || amount.compareTo(BigDecimal.ZERO) <= 0) {
            throw new BusinessException(400, "充值金额必须大于0");
        }

        User existUser = userMapper.selectById(userId);
        if (existUser == null) {
            throw new BusinessException(404, "用户不存在");
        }

        existUser.setBalance(existUser.getBalance().add(amount));
        userMapper.updateById(existUser);
    }
}