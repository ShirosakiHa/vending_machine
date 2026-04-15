import { createRouter, createWebHistory } from 'vue-router'
import type { RouteRecordRaw } from 'vue-router'
import { useAdminAuthStore } from '@/stores/adminAuth'

declare module 'vue-router' {
  interface RouteMeta {
    /** 页面标题（可用于浏览器标题或面包屑） */
    title?: string
    /** 子系统：kiosk 售货机模拟端 | admin 商家后台 */
    subsystem?: 'kiosk' | 'admin'
    /** 是否需要商家登录 */
    requiresAuth?: boolean
  }
}

/**
 * 无人售货机管理系统 — 双子系统路由
 * - /kiosk/*  售货机模拟端（终端侧交互）
 * - /admin/*  商家后台（除 login 外需登录）
 */
export const routes: RouteRecordRaw[] = [
  {
    path: '/',
    name: 'Root',
    redirect: '/kiosk/card',
  },

  // —— 售货机模拟端（共用布局）——
  {
    path: '/kiosk',
    component: () => import('@/layouts/KioskLayout.vue'),
    meta: { subsystem: 'kiosk' },
    children: [
      { path: '', name: 'KioskHome', redirect: { name: 'KioskCard' } },
      {
        path: 'card',
        name: 'KioskCard',
        component: () => import('@/views/kiosk/CardSwipeView.vue'),
        meta: { title: '刷卡', subsystem: 'kiosk' },
      },
      {
        path: 'consume',
        name: 'KioskConsume',
        component: () => import('@/views/kiosk/ConsumeView.vue'),
        meta: { title: '消费', subsystem: 'kiosk' },
      },
      {
        path: 'recharge',
        name: 'KioskRecharge',
        component: () => import('@/views/kiosk/RechargeView.vue'),
        meta: { title: '充值', subsystem: 'kiosk' },
      },
      {
        path: 'records',
        name: 'KioskRecords',
        component: () => import('@/views/kiosk/ConsumeRecordsView.vue'),
        meta: { title: '消费明细', subsystem: 'kiosk' },
      },
    ],
  },

  {
    path: '/admin/login',
    name: 'AdminLogin',
    component: () => import('@/views/admin/LoginView.vue'),
    meta: { title: '登录', subsystem: 'admin' },
  },

  // —— 商家后台（登录后布局）——
  {
    path: '/admin',
    component: () => import('@/layouts/AdminLayout.vue'),
    meta: { requiresAuth: true, subsystem: 'admin' },
    children: [
      { path: '', name: 'AdminHome', redirect: { name: 'AdminProducts' } },
      {
        path: 'products',
        name: 'AdminProducts',
        component: () => import('@/views/admin/ProductManageView.vue'),
        meta: { title: '商品管理', subsystem: 'admin', requiresAuth: true },
      },
      {
        path: 'inventory',
        name: 'AdminInventory',
        component: () => import('@/views/admin/InventoryManageView.vue'),
        meta: { title: '库存管理', subsystem: 'admin', requiresAuth: true },
      },
      {
        path: 'prices',
        name: 'AdminPrices',
        component: () => import('@/views/admin/PriceManageView.vue'),
        meta: { title: '售价维护', subsystem: 'admin', requiresAuth: true },
      },
      {
        path: 'statistics',
        name: 'AdminStatistics',
        component: () => import('@/views/admin/SalesStatisticsView.vue'),
        meta: { title: '销售统计', subsystem: 'admin', requiresAuth: true },
      },
    ],
  },
]

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes,
})

router.beforeEach((to, _from, next) => {
  const auth = useAdminAuthStore()
  const needAuth = to.matched.some((r) => r.meta.requiresAuth)
  if (needAuth && !auth.isLoggedIn) {
    next({ name: 'AdminLogin', query: { redirect: to.fullPath } })
    return
  }
  if (to.name === 'AdminLogin' && auth.isLoggedIn) {
    const r = to.query.redirect
    if (typeof r === 'string' && r.startsWith('/') && !r.startsWith('//')) {
      next(r)
    } else {
      next({ name: 'AdminProducts' })
    }
    return
  }
  next()
})

export default router
