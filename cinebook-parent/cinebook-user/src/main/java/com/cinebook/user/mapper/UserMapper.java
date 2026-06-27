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