<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { useKioskStore } from '@/stores/kiosk'
import type { ConsumeRecord } from '@/stores/kiosk'

const router = useRouter()
const kiosk = useKioskStore()
const rows = ref<ConsumeRecord[]>([])

async function loadRows() {
  const no = kiosk.currentCardNo
  if (!no) {
    rows.value = []
    return
  }
  try {
    rows.value = await kiosk.consumeListForCard(no)
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '加载失败')
  }
}

onMounted(async () => {
  try {
    await kiosk.ensureReady()
    await kiosk.refreshWallet()
    await loadRows()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '加载失败')
  }
})

function goSwipe() {
  router.push({ name: 'KioskCard' })
}
</script>

<template>
  <div class="kiosk-page">
    <el-alert v-if="!kiosk.currentCardNo" type="warning" :closable="false" show-icon class="mb">
      <template #title>未检测到刷卡会话</template>
      请先前往「刷卡」页面验证校园卡。
      <div class="alert-act">
        <el-button type="primary" size="small" @click="goSwipe">去刷卡</el-button>
      </div>
    </el-alert>

    <el-card v-else shadow="hover">
      <template #header>
        <span>消费明细 · 卡号 {{ kiosk.currentCardNo }}</span>
        <span class="sub">（共 {{ rows.length }} 笔）</span>
        <el-button size="small" class="fr" @click="loadRows">刷新</el-button>
      </template>

      <div v-if="rows.length" class="table-wrap">
        <el-table :data="rows" size="small" stripe style="width: 100%">
          <el-table-column prop="time" label="时间" min-width="170">
            <template #default="{ row }">{{ new Date(row.time).toLocaleString('zh-CN') }}</template>
          </el-table-column>
          <el-table-column prop="productName" label="商品" min-width="100" />
          <el-table-column prop="qty" label="数量" width="72" />
          <el-table-column prop="unitPrice" label="单价" width="88">
            <template #default="{ row }">¥{{ row.unitPrice.toFixed(2) }}</template>
          </el-table-column>
          <el-table-column prop="total" label="合计" width="88">
            <template #default="{ row }">¥{{ row.total.toFixed(2) }}</template>
          </el-table-column>
        </el-table>
      </div>
      <el-empty v-else description="该卡暂无消费记录" />
    </el-card>
  </div>
</template>

<style scoped>
.kiosk-page {
  width: 100%;
  max-width: none;
  margin: 0;
}
.table-wrap {
  width: 100%;
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
}
.mb {
  margin-bottom: 16px;
}
.sub {
  margin-left: 8px;
  font-size: 13px;
  color: #909399;
  font-weight: normal;
}
.alert-act {
  margin-top: 12px;
}
.fr {
  float: right;
}
</style>
