import { computed, ref } from 'vue'
import { defineStore } from 'pinia'
import { httpPost } from '@/utils/request'

const STORAGE_KEY = 'admin-auth-mock'

export const useAdminAuthStore = defineStore('adminAuth', () => {
  const token = ref<string | null>(localStorage.getItem(STORAGE_KEY))
  const isLoggedIn = computed(() => !!token.value)

  async function login(username: string, password: string) {
    try {
      const data = await httpPost<{ token: string }>('/api/auth/login', { username, password })
      token.value = data.token
      localStorage.setItem(STORAGE_KEY, token.value)
      return { ok: true as const }
    } catch (e: unknown) {
      return {
        ok: false as const,
        message: e instanceof Error ? e.message : '登录失败',
      }
    }
  }

  function logout() {
    token.value = null
    localStorage.removeItem(STORAGE_KEY)
  }

  return { token, isLoggedIn, login, logout }
})
