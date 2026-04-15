<script setup lang="ts">
import { onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAdminAuthStore } from '@/stores/adminAuth'
import { useKioskStore } from '@/stores/kiosk'

const route = useRoute()
const router = useRouter()
const auth = useAdminAuthStore()
const kiosk = useKioskStore()

onMounted(() => kiosk.ensureReady())

const menu = [
  { index: '/admin/products', title: '商品管理' },
  { index: '/admin/inventory', title: '库存管理' },
  { index: '/admin/prices', title: '售价维护' },
  { index: '/admin/statistics', title: '销售统计' },
]

function logout() {
  auth.logout()
  router.push({ name: 'AdminLogin' })
}
</script>

<template>
  <el-container class="admin-root">
    <el-aside width="220px" class="aside">
      <div class="logo">售货机 · 商家后台</div>
      <el-menu :default-active="route.path" :router="true">
        <el-menu-item v-for="m in menu" :key="m.index" :index="m.index">{{ m.title }}</el-menu-item>
      </el-menu>
    </el-aside>
    <el-container>
      <el-header class="header">
        <span class="crumb">{{ route.meta.title || '后台' }}</span>
        <el-button type="danger" plain size="small" @click="logout">退出登录</el-button>
      </el-header>
      <el-main class="main">
        <RouterView />
      </el-main>
    </el-container>
  </el-container>
</template>

<style scoped>
.admin-root {
  min-height: 100vh;
}
.aside {
  background: #1d1e1f;
  color: #fff;
}
.logo {
  padding: 20px 16px;
  font-weight: 600;
  border-bottom: 1px solid #333;
}
.aside :deep(.el-menu) {
  border-right: none;
  background: transparent;
}
.aside :deep(.el-menu-item) {
  color: #cfd3dc;
}
.aside :deep(.el-menu-item.is-active) {
  background: #409eff22 !important;
  color: #fff;
}
.header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  background: #fff;
  border-bottom: 1px solid var(--el-border-color-light);
}
.crumb {
  font-size: 16px;
  font-weight: 600;
  color: #303133;
}
.main {
  background: #f5f7fa;
  min-height: calc(100vh - 60px);
}
</style>
