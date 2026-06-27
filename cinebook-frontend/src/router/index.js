import { createRouter, createWebHistory } from 'vue-router'
import MovieList from '../views/MovieList.vue'
import ShowtimeList from '../views/ShowtimeList.vue'
import SeatSelection from '../views/SeatSelection.vue'
import OrderList from '../views/OrderList.vue'
import UserLogin from '../views/UserLogin.vue'

const routes = [
  { path: '/', redirect: '/movies' },
  { path: '/login', component: UserLogin, meta: { title: '登录' } },
  { path: '/movies', component: MovieList, meta: { title: '电影列表' } },
  { path: '/movies/:movieId/showtimes', component: ShowtimeList, meta: { title: '场次选择' } },
  { path: '/showtimes/:showtimeId/seats', component: SeatSelection, meta: { title: '选座购票' } },
  { path: '/orders', component: OrderList, meta: { title: '我的订单' } }
]

const router = createRouter({
  history: createWebHistory(),
  routes
})

// 简单的登录守卫（除登录页外都需要登录）
router.beforeEach((to) => {
  const userId = localStorage.getItem('userId')
  if (to.path !== '/login' && !userId) {
    return '/login'
  }
})

export default router
