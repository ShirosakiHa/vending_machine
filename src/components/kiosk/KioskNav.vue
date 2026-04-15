<script setup lang="ts">
import { useRoute } from 'vue-router'

const route = useRoute()

const items = [
  { path: '/kiosk/card', title: '刷卡' },
  { path: '/kiosk/consume', title: '消费' },
  { path: '/kiosk/recharge', title: '充值' },
  { path: '/kiosk/records', title: '消费明细' },
]
</script>

<template>
  <el-menu mode="horizontal" :router="true" :ellipsis="false" :default-active="route.path">
    <el-menu-item v-for="i in items" :key="i.path" :index="i.path">{{ i.title }}</el-menu-item>
    <el-menu-item index="/admin/login" class="to-admin">商家后台</el-menu-item>
  </el-menu>
</template>

<style scoped>
.to-admin {
  margin-left: auto;
  opacity: 0.9;
}
:deep(.el-menu--horizontal) {
  display: flex;
  flex-wrap: wrap;
  justify-content: flex-start;
  border-bottom: none;
  background: transparent;
  width: 100%;
}
@media (min-width: 768px) {
  :deep(.el-menu--horizontal) {
    width: auto;
    justify-content: flex-end;
    flex: 1;
    min-width: 0;
  }
}
</style>
