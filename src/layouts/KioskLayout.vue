<script setup lang="ts">
import { onMounted } from 'vue'
import { useKioskStore } from '@/stores/kiosk'
import KioskNav from '@/components/kiosk/KioskNav.vue'

const kiosk = useKioskStore()

onMounted(() => {
  void kiosk.ensureReady().catch(() => {})
})
</script>

<template>
  <div class="kiosk-layout">
    <el-container class="kiosk-container" direction="vertical">
      <el-header class="header">
        <div class="header-inner">
          <div class="brand">无人售货机 · 模拟终端</div>
          <KioskNav />
        </div>
      </el-header>
      <el-main class="main">
        <div class="main-inner">
          <RouterView />
        </div>
      </el-main>
    </el-container>
  </div>
</template>

<style scoped>
.kiosk-layout {
  min-height: 100vh;
  width: 100%;
  box-sizing: border-box;
  background: linear-gradient(160deg, #e8ecf8 0%, #f5f7fc 35%, #eef1f6 100%);
}

.kiosk-container {
  width: 100%;
  min-height: 100vh;
}

.kiosk-layout :deep(.el-container) {
  width: 100%;
  max-width: none;
}

/* Element Plus 默认可能限制 main 宽度，强制铺满 */
.kiosk-layout :deep(.el-main) {
  display: block;
  width: 100% !important;
  max-width: none !important;
  margin-left: 0 !important;
  margin-right: 0 !important;
  flex: 1 1 auto !important;
}

.kiosk-layout :deep(.el-header) {
  width: 100% !important;
  max-width: none !important;
  box-sizing: border-box;
}

.header {
  height: auto !important;
  padding: 12px clamp(12px, 3vw, 24px) 0;
  box-sizing: border-box;
}

.header-inner {
  width: 100%;
  max-width: none;
  margin: 0;
  display: flex;
  flex-direction: column;
  align-items: stretch;
  gap: 10px;
  padding-bottom: 8px;
}

@media (min-width: 768px) {
  .header-inner {
    flex-direction: row;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
  }
}

.brand {
  font-weight: 600;
  font-size: clamp(16px, 2.2vw, 20px);
  color: #303133;
  flex-shrink: 0;
}

.main {
  width: 100% !important;
  flex: 1;
  box-sizing: border-box;
  padding: 16px clamp(12px, 3vw, 28px) 40px !important;
}

.main-inner {
  width: 100%;
  max-width: none;
  margin: 0;
  box-sizing: border-box;
}
</style>
