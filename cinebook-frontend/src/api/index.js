import axios from 'axios'
import { ElMessage } from 'element-plus'

const http = axios.create({
  baseURL: '/api',
  timeout: 10000
})

// 响应拦截：统一处理业务错误
http.interceptors.response.use(
  res => {
    const data = res.data
    if (data.code !== 200) {
      ElMessage.error(data.message || '请求失败')
      return Promise.reject(new Error(data.message))
    }
    return data
  },
  err => {
    ElMessage.error(err.message || '网络错误')
    return Promise.reject(err)
  }
)

// ── 用户接口 ────────────────────────────────────────────────────────────
export const userApi = {
  register: (data) => http.post('/user/register', data),
  login: (data) => http.post('/user/login', data),
  getUserInfo: (userId) => http.get(`/user/${userId}`),
  recharge: (userId, amount) => http.post(`/user/${userId}/recharge`, { amount })
}

// ── 电影接口 ────────────────────────────────────────────────────────────
export const movieApi = {
  listMovies: () => http.get('/movie/list'),
  getMovie: (movieId) => http.get(`/movie/${movieId}`),
  listShowtimes: (movieId) => http.get(`/movie/${movieId}/showtimes`),
  getShowtime: (showtimeId) => http.get(`/movie/showtime/${showtimeId}`)
}

// ── 座位接口 ────────────────────────────────────────────────────────────
export const seatApi = {
  listAvailableSeats: (showtimeId) => http.get(`/seat/available/${showtimeId}`)
}

// ── 订单接口 ────────────────────────────────────────────────────────────
export const orderApi = {
  bookTicket: (data) => http.post('/order/book', data),
  cancelOrder: (orderId, userId) => http.post(`/order/${orderId}/cancel`, { userId }),
  listOrders: (userId) => http.get(`/order/list/${userId}`),
  getOrderDetail: (orderId) => http.get(`/order/${orderId}`)
}

// ── 支付接口 ────────────────────────────────────────────────────────────
export const paymentApi = {
  getWallet: (userId) => http.get(`/payment/wallet/${userId}`),
  initWallet: (userId) => http.post(`/payment/wallet/init/${userId}`)
}
