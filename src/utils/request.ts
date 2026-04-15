/**
 * Axios 实例：对接 SpringBoot（默认 http://localhost:8080）
 */
import axios from 'axios'

export const request = axios.create({
  baseURL: 'http://localhost:8080',
  timeout: 30000,
})

export interface ApiR<T> {
  code: number
  msg: string
  data: T
}

request.interceptors.response.use(
  (res) => {
    const d = res.data as ApiR<unknown>
    if (d && typeof d.code === 'number' && d.code !== 200) {
      return Promise.reject(new Error(d.msg || '请求失败'))
    }
    return res
  },
  (err) => {
    const msg = err.response?.data?.msg || err.message || '网络错误'
    return Promise.reject(new Error(msg))
  },
)

/** 解包 data */
export async function httpGet<T>(url: string): Promise<T> {
  const r = await request.get<ApiR<T>>(url)
  return r.data.data
}

export async function httpPost<T>(url: string, body?: unknown): Promise<T> {
  const r = await request.post<ApiR<T>>(url, body)
  return r.data.data
}

export async function httpPut<T>(url: string, body?: unknown): Promise<T> {
  const r = await request.put<ApiR<T>>(url, body)
  return r.data.data
}

export async function httpDelete<T>(url: string): Promise<T> {
  const r = await request.delete<ApiR<T>>(url)
  return r.data.data
}
