<template>
  <div>
    <el-page-header @back="$router.back()" :content="movie?.title || '场次列表'" style="margin-bottom: 24px;" />

    <el-card v-if="movie" style="margin-bottom: 20px;">
      <div style="display: flex; gap: 20px; align-items: center;">
        <div style="width: 80px; height: 110px; background: linear-gradient(135deg, #1a1a2e, #e94560); border-radius: 6px; display: flex; align-items: center; justify-content: center; font-size: 32px;">
          🎬
        </div>
        <div>
          <h3 style="margin: 0 0 8px;">{{ movie.title }}</h3>
          <el-tag type="info" style="margin-right: 8px;">{{ movie.genre }}</el-tag>
          <el-tag type="warning">{{ movie.duration }} 分钟</el-tag>
          <p style="color: #666; margin: 8px 0 0; font-size: 14px;">{{ movie.description }}</p>
        </div>
      </div>
    </el-card>

    <h3>选择场次</h3>
    <el-skeleton v-if="loading" :rows="4" animated />

    <el-row :gutter="16" v-else>
      <el-col v-for="show in showtimes" :key="show.id" :span="8" style="margin-bottom: 16px;">
        <el-card shadow="hover" style="cursor: pointer;" @click="goToSeatSelection(show.id)">
          <div style="display: flex; justify-content: space-between; align-items: center;">
            <div>
              <div style="font-size: 18px; font-weight: bold; color: #1a1a2e;">
                {{ formatTime(show.startTime) }}
              </div>
              <div style="color: #999; font-size: 13px; margin-top: 4px;">
                {{ formatDate(show.startTime) }} | 影厅 {{ show.hallId }}
              </div>
              <div style="margin-top: 8px;">
                <el-tag :type="show.remainSeats > 20 ? 'success' : show.remainSeats > 0 ? 'warning' : 'danger'" size="small">
                  剩余 {{ show.remainSeats }} 座
                </el-tag>
              </div>
            </div>
            <div style="text-align: right;">
              <div style="font-size: 22px; color: #e94560; font-weight: bold;">
                ¥{{ show.basePrice }}
              </div>
              <div style="color: #999; font-size: 12px;">起</div>
            </div>
          </div>
        </el-card>
      </el-col>
    </el-row>

    <el-empty v-if="!loading && showtimes.length === 0" description="暂无可用场次" />
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { movieApi } from '../api/index.js'

const route = useRoute()
const router = useRouter()
const movie = ref(null)
const showtimes = ref([])
const loading = ref(true)

const movieId = route.params.movieId

onMounted(async () => {
  try {
    const [movieRes, showtimesRes] = await Promise.all([
      movieApi.getMovie(movieId),
      movieApi.listShowtimes(movieId)
    ])
    movie.value = movieRes.data
    showtimes.value = showtimesRes.data || []
  } finally {
    loading.value = false
  }
})

const goToSeatSelection = (showtimeId) => {
  router.push(`/showtimes/${showtimeId}/seats`)
}

const formatDate = (dateStr) => {
  if (!dateStr) return ''
  return new Date(dateStr).toLocaleDateString('zh-CN', { month: 'long', day: 'numeric', weekday: 'short' })
}

const formatTime = (dateStr) => {
  if (!dateStr) return ''
  return new Date(dateStr).toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' })
}
</script>
