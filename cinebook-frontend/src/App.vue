<template>
  <el-container style="min-height: 100vh;">
    <!-- 顶部导航栏 -->
    <el-header style="background: #1a1a2e; display: flex; align-items: center; justify-content: space-between; padding: 0 24px;">
      <div style="color: #e94560; font-size: 20px; font-weight: bold; cursor: pointer;" @click="$router.push('/movies')">
        🎬 CineBook
      </div>
      <div v-if="userId" style="display: flex; align-items: center; gap: 16px;">
        <el-button text style="color: #ccc;" @click="$router.push('/movies')">电影列表</el-button>
        <el-button text style="color: #ccc;" @click="$router.push('/orders')">我的订单</el-button>
        <el-tag type="success">余额: ¥{{ balance }}</el-tag>
        <el-button size="small" @click="handleRecharge">充值</el-button>
        <el-button size="small" type="danger" @click="handleLogout">退出</el-button>
      </div>
    </el-header>

    <el-main style="background: #f5f5f5; padding: 24px;">
      <router-view />
    </el-main>
  </el-container>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessageBox, ElMessage } from 'element-plus'
import { paymentApi, userApi } from './api/index.js'

const router = useRouter()
const userId = ref(localStorage.getItem('userId'))
const balance = ref('0.00')

const loadBalance = async () => {
  if (!userId.value) return
  try {
    const res = await paymentApi.getWallet(userId.value)
    balance.value = res.data?.balance ?? '0.00'
  } catch {
    // 钱包未初始化时忽略错误
  }
}

const handleRecharge = async () => {
  try {
    const { value } = await ElMessageBox.prompt('请输入充值金额', '账户充值', {
      confirmButtonText: '确认充值',
      cancelButtonText: '取消',
      inputPattern: /^\d+(\.\d{1,2})?$/,
      inputErrorMessage: '请输入有效金额'
    })
    await userApi.recharge(userId.value, parseFloat(value))
    ElMessage.success('充值成功！')
    loadBalance()
  } catch {}
}

const handleLogout = () => {
  localStorage.removeItem('userId')
  localStorage.removeItem('username')
  router.push('/login')
}

onMounted(loadBalance)

// 监听路由变化刷新余额
router.afterEach(() => {
  userId.value = localStorage.getItem('userId')
  loadBalance()
})
</script>
