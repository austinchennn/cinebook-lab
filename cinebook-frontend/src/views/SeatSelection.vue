<template>
  <div>
    <el-page-header @back="$router.back()" content="选座购票" style="margin-bottom: 24px;" />

    <!-- 屏幕 -->
    <div style="text-align: center; margin-bottom: 24px;">
      <div style="background: #333; color: #fff; padding: 8px 60px; border-radius: 4px 4px 0 0; display: inline-block; font-size: 13px; letter-spacing: 8px;">
        银幕
      </div>
    </div>

    <!-- 座位图 -->
    <div style="text-align: center; margin-bottom: 32px;">
      <div v-if="loading">
        <el-skeleton :rows="5" animated />
      </div>
      <div v-else>
        <!-- 按排分组显示座位 -->
        <div v-for="row in seatRows" :key="row" style="margin-bottom: 8px; display: flex; justify-content: center; align-items: center; gap: 8px;">
          <span style="width: 24px; color: #999; font-size: 13px;">{{ row }}</span>
          <template v-for="seat in getSeatsByRow(row)" :key="seat.id">
            <div
              :class="['seat', seat.status.toLowerCase(), selectedSeat?.id === seat.id ? 'selected' : '']"
              :title="`${row}排${seat.colNum}号 · ${seat.seatType} · ¥${seat.price}`"
              @click="selectSeat(seat)"
            >
              {{ seat.colNum }}
            </div>
          </template>
        </div>

        <!-- 图例 -->
        <div style="display: flex; justify-content: center; gap: 24px; margin-top: 20px; font-size: 13px; color: #666;">
          <div style="display: flex; align-items: center; gap: 6px;"><div class="seat available" style="width: 24px; height: 24px; cursor: default;"></div>可选</div>
          <div style="display: flex; align-items: center; gap: 6px;"><div class="seat selected" style="width: 24px; height: 24px; cursor: default;"></div>已选</div>
          <div style="display: flex; align-items: center; gap: 6px;"><div class="seat sold" style="width: 24px; height: 24px; cursor: default;"></div>已售</div>
          <div style="display: flex; align-items: center; gap: 6px;"><div class="seat locked" style="width: 24px; height: 24px; cursor: default;"></div>锁定中</div>
        </div>
      </div>
    </div>

    <!-- 底部订单栏 -->
    <div v-if="selectedSeat" style="position: fixed; bottom: 0; left: 0; right: 0; background: #fff; border-top: 1px solid #eee; padding: 16px 24px; display: flex; justify-content: space-between; align-items: center; box-shadow: 0 -4px 12px rgba(0,0,0,0.1);">
      <div>
        <span style="font-size: 14px; color: #666;">已选座位：</span>
        <span style="font-weight: bold;">{{ selectedSeat.rowNum }}排{{ selectedSeat.colNum }}号 · {{ selectedSeat.seatType }}</span>
      </div>
      <div style="display: flex; align-items: center; gap: 16px;">
        <div style="font-size: 24px; color: #e94560; font-weight: bold;">¥{{ selectedSeat.price }}</div>
        <el-button type="primary" size="large" :loading="booking" @click="handleBooking">
          确认购票
        </el-button>
      </div>
    </div>

    <!-- 购票成功弹窗 -->
    <el-dialog v-model="successVisible" title="购票成功 🎉" width="400px" :close-on-click-modal="false">
      <el-result icon="success" :title="`订单号: ${bookingResult?.orderNo}`">
        <template #sub-title>
          <p>{{ bookingResult?.movieTitle }}</p>
          <p>{{ formatDateTime(bookingResult?.showTime) }}</p>
          <p>{{ bookingResult?.seatInfo }}</p>
          <p style="color: #e94560; font-size: 18px;">¥{{ bookingResult?.amount }}</p>
        </template>
      </el-result>
      <template #footer>
        <el-button type="primary" @click="$router.push('/orders')">查看我的订单</el-button>
        <el-button @click="$router.push('/movies')">继续购票</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRoute } from 'vue-router'
import { ElMessage } from 'element-plus'
import { seatApi, orderApi } from '../api/index.js'

const route = useRoute()
const showtimeId = route.params.showtimeId
const seats = ref([])
const loading = ref(true)
const selectedSeat = ref(null)
const booking = ref(false)
const successVisible = ref(false)
const bookingResult = ref(null)

onMounted(async () => {
  try {
    const res = await seatApi.listAvailableSeats(showtimeId)
    seats.value = res.data || []
  } finally {
    loading.value = false
  }
})

const seatRows = computed(() => {
  const rows = [...new Set(seats.value.map(s => s.rowNum))].sort()
  return rows
})

const getSeatsByRow = (row) => {
  return seats.value.filter(s => s.rowNum === row).sort((a, b) => a.colNum - b.colNum)
}

const selectSeat = (seat) => {
  if (seat.status !== 'AVAILABLE') return
  selectedSeat.value = selectedSeat.value?.id === seat.id ? null : seat
}

const handleBooking = async () => {
  if (!selectedSeat.value) return
  const userId = localStorage.getItem('userId')
  if (!userId) return ElMessage.error('请先登录')

  booking.value = true
  try {
    const res = await orderApi.bookTicket({
      userId: parseInt(userId),
      showtimeId: parseInt(showtimeId),
      seatId: selectedSeat.value.id,
      amount: selectedSeat.value.price
    })
    bookingResult.value = res.data
    successVisible.value = true
    // 更新座位状态
    const seatIdx = seats.value.findIndex(s => s.id === selectedSeat.value.id)
    if (seatIdx !== -1) seats.value[seatIdx].status = 'SOLD'
    selectedSeat.value = null
  } finally {
    booking.value = false
  }
}

const formatDateTime = (dateStr) => {
  if (!dateStr) return ''
  return new Date(dateStr).toLocaleString('zh-CN')
}
</script>

<style scoped>
.seat {
  width: 32px;
  height: 32px;
  border-radius: 6px 6px 3px 3px;
  cursor: pointer;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 11px;
  font-weight: bold;
  transition: all 0.15s;
  border: 2px solid transparent;
}
.seat.available {
  background: #e8f5e9;
  color: #2e7d32;
  border-color: #a5d6a7;
}
.seat.available:hover {
  background: #c8e6c9;
  transform: scale(1.1);
}
.seat.selected {
  background: #e94560;
  color: #fff;
  border-color: #c62828;
  transform: scale(1.15);
}
.seat.sold {
  background: #eeeeee;
  color: #bdbdbd;
  cursor: not-allowed;
  border-color: #e0e0e0;
}
.seat.locked {
  background: #fff3e0;
  color: #e65100;
  cursor: not-allowed;
  border-color: #ffcc80;
}
</style>
