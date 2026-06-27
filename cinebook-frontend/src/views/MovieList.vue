<template>
  <div>
    <div style="margin-bottom: 24px;">
      <h2 style="margin: 0; color: #1a1a2e;">正在上映</h2>
    </div>

    <div v-if="loading" style="text-align: center; padding: 60px;">
      <el-skeleton :rows="3" animated />
    </div>

    <el-row v-else :gutter="20">
      <el-col v-for="movie in movies" :key="movie.id" :span="6" style="margin-bottom: 20px;">
        <el-card
          :body-style="{ padding: '0px' }"
          style="cursor: pointer; transition: transform 0.2s; border-radius: 8px; overflow: hidden;"
          @click="goToShowtimes(movie.id)"
          @mouseenter="hoverCard = movie.id"
          @mouseleave="hoverCard = null"
          :style="hoverCard === movie.id ? 'transform: translateY(-4px); box-shadow: 0 8px 24px rgba(0,0,0,0.15)' : ''"
        >
          <!-- 海报占位 -->
          <div style="height: 200px; background: linear-gradient(135deg, #1a1a2e, #e94560); display: flex; align-items: center; justify-content: center;">
            <span style="font-size: 64px;">🎬</span>
          </div>
          <div style="padding: 14px;">
            <div style="font-size: 16px; font-weight: bold; margin-bottom: 8px; overflow: hidden; white-space: nowrap; text-overflow: ellipsis;">
              {{ movie.title }}
            </div>
            <el-tag size="small" type="info" style="margin-right: 6px;">{{ movie.genre }}</el-tag>
            <el-tag size="small" type="warning">{{ movie.duration }} 分钟</el-tag>
            <div style="margin-top: 8px; color: #666; font-size: 13px;">导演：{{ movie.director }}</div>
            <el-button type="primary" size="small" style="margin-top: 12px; width: 100%;">
              选择场次 →
            </el-button>
          </div>
        </el-card>
      </el-col>
    </el-row>

    <el-empty v-if="!loading && movies.length === 0" description="暂无上映电影" />
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { movieApi } from '../api/index.js'

const router = useRouter()
const movies = ref([])
const loading = ref(true)
const hoverCard = ref(null)

onMounted(async () => {
  try {
    const res = await movieApi.listMovies()
    movies.value = res.data || []
  } finally {
    loading.value = false
  }
})

const goToShowtimes = (movieId) => {
  router.push(`/movies/${movieId}/showtimes`)
}
</script>
