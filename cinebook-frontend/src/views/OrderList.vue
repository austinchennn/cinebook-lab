<template>
  <div>
    <h2 style="margin: 0 0 24px; color: #1a1a2e;">我的订单</h2>

    <el-skeleton v-if="loading" :rows="6" animated />

    <div v-else>
      <el-card v-for="order in orders" :key="order.id" style="margin-bottom: 16px;">
        <div style="display: flex; justify-content: space-between; align-items: center;">
          <div style="flex: 1;">
            <div style="display: flex; align-items: center; gap: 12px; margin-bottom: 8px;">
              <span style="font-size: 16px; font-weight: bold;">{{ order.movieTitle }}</span>
              <el-tag :type="statusType(order.status)" size="small">{{ statusLabel(order.status) }}</el-tag>
            </div>
            <div style="color: #666; font-size: 13px; line-height: 2;">
              <div>🕐 {{ formatDateTime(order.showTime) }}</div>
              <div>💺 {{ order.seatInfo }}</div>
              <div>📋 订单号: {{ order.orderNo }}</div>
              <div>🕒 下单时间: {{ formatDateTime(order.createTime) }}</div>
            </div>
          </div>
          <div style="text-align: right; min-width: 120px;">
            <div style="font-size: 24px; color: #e94560; font-weight: bold; margin-bottom: 12px;">
              ¥{{ order.amount }}
            </div>
            <el-button
              v-if="order.status === 'PENDING' || order.status === 'PAID'"
              size="small"
              type="danger"
              :loading="cancellingId === order.id"
              @click="handleCancel(order)"
            >
              取消订单
            </el-button>
          </div>
        </div>
      </el-card>

      <el-empty v-if="orders.length === 0" description="暂无订单，快去购票吧！">
        <el-button type="primary" @click="$router.push('/movies')">去购票</el-button>
      </el-empty>
    </div>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { ElMessageBox, ElMessage } from 'element-plus'
import { orderApi } from '../api/index.js'

const orders = ref([])
const loading = ref(true)
const cancellingId = ref(null)
const userId = localStorage.getItem('userId')

onMounted(async () => {
  try {
    const res = await orderApi.listOrders(userId)
    orders.value = res.data || []
  } finally {
    loading.value = false
  }
})

const handleCancel = async (order) => {
  try {
    await ElMessageBox.confirm(`确认取消订单「${order.movieTitle}」？取消后将退款。`, '取消确认', {
      type: 'warning',
      confirmButtonText: '确认取消',
      cancelButtonText: '保留订单'
    })
    cancellingId.value = order.id
    await orderApi.cancelOrder(order.id, parseInt(userId))
    ElMessage.success('订单已取消，余额将退回您的账户')
    order.status = 'CANCELLED'
  } catch {
    // 用户取消操作，不处理
  } finally {
    cancellingId.value = null
  }
}

const statusType = (status) => {
  const map = { PENDING: 'warning', PAID: 'success', CANCELLED: 'info', REFUNDED: '' }
  return map[status] ?? 'info'
}

const statusLabel = (status) => {
  const map = { PENDING: '待支付', PAID: '已支付', CANCELLED: '已取消', REFUNDED: '已退款' }
  return map[status] ?? status
}

const formatDateTime = (dateStr) => {
  if (!dateStr) return '—'
  return new Date(dateStr).toLocaleString('zh-CN')
}
</script>
