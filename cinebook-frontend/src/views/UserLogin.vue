<template>
  <div style="display: flex; justify-content: center; align-items: center; min-height: 80vh;">
    <el-card style="width: 420px;">
      <template #header>
        <div style="text-align: center; font-size: 18px; font-weight: bold;">
          🎬 CineBook 登录
        </div>
      </template>

      <el-tabs v-model="activeTab">
        <el-tab-pane label="登录" name="login">
          <el-form :model="loginForm" label-width="80px" style="margin-top: 16px;">
            <el-form-item label="用户名">
              <el-input v-model="loginForm.username" placeholder="请输入用户名" />
            </el-form-item>
            <el-form-item label="密码">
              <el-input v-model="loginForm.password" type="password" placeholder="请输入密码" show-password />
            </el-form-item>
            <el-form-item>
              <el-button type="primary" style="width: 100%;" :loading="loading" @click="handleLogin">
                登录
              </el-button>
            </el-form-item>
          </el-form>
          <div style="text-align: center; color: #999; font-size: 12px; margin-top: 8px;">
            测试账号: alice / 123456（余额 ¥500）
          </div>
        </el-tab-pane>

        <el-tab-pane label="注册" name="register">
          <el-form :model="registerForm" label-width="80px" style="margin-top: 16px;">
            <el-form-item label="用户名">
              <el-input v-model="registerForm.username" placeholder="请输入用户名" />
            </el-form-item>
            <el-form-item label="密码">
              <el-input v-model="registerForm.password" type="password" placeholder="请输入密码" show-password />
            </el-form-item>
            <el-form-item label="邮箱">
              <el-input v-model="registerForm.email" placeholder="请输入邮箱" />
            </el-form-item>
            <el-form-item label="手机号">
              <el-input v-model="registerForm.phone" placeholder="请输入手机号" />
            </el-form-item>
            <el-form-item>
              <el-button type="success" style="width: 100%;" :loading="loading" @click="handleRegister">
                注册
              </el-button>
            </el-form-item>
          </el-form>
        </el-tab-pane>
      </el-tabs>
    </el-card>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { userApi, paymentApi } from '../api/index.js'

const router = useRouter()
const activeTab = ref('login')
const loading = ref(false)

const loginForm = ref({ username: '', password: '' })
const registerForm = ref({ username: '', password: '', email: '', phone: '' })

const handleLogin = async () => {
  if (!loginForm.value.username || !loginForm.value.password) {
    return ElMessage.warning('请填写用户名和密码')
  }
  loading.value = true
  try {
    const res = await userApi.login(loginForm.value)
    localStorage.setItem('userId', res.data.id)
    localStorage.setItem('username', res.data.username)
    ElMessage.success(`欢迎回来，${res.data.username}！`)
    router.push('/movies')
  } finally {
    loading.value = false
  }
}

const handleRegister = async () => {
  const { username, password, email, phone } = registerForm.value
  if (!username || !password) return ElMessage.warning('用户名和密码不能为空')
  loading.value = true
  try {
    const res = await userApi.register({ username, password, email, phone })
    // 注册成功后自动初始化钱包
    await paymentApi.initWallet(res.data.id)
    ElMessage.success('注册成功！请登录')
    activeTab.value = 'login'
    loginForm.value.username = username
  } finally {
    loading.value = false
  }
}
</script>
