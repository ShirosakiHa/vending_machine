<script setup lang="ts">
import { nextTick, onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { storeToRefs } from 'pinia'
import { useKioskStore } from '@/stores/kiosk'
import type { RechargeRecord } from '@/stores/kiosk'

const router = useRouter()
const kiosk = useKioskStore()
const { currentWallet } = storeToRefs(kiosk)

const amount = ref<number>(10)
const recent = ref<RechargeRecord[]>([])
const submitting = ref(false)
const tableKey = ref(0)

async function loadRecent() {
  const no = kiosk.currentCardNo
  if (!no) {
    recent.value = []
    return
  }
  try {
    recent.value = (await kiosk.rechargeListForCard(no)).slice(0, 8)
  } catch {
    recent.value = []
  }
}

onMounted(async () => {
  try {
    await kiosk.ensureReady()
    if (!kiosk.currentCardNo) {
      ElMessage.warning('请先完成刷卡')
      router.replace({ name: 'KioskCard' })
      return
    }
    await loadRecent()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '加载失败')
  }
})

watch(
  () => kiosk.currentCardNo,
  () => loadRecent(),
)

async function submit() {
  submitting.value = true
  try {
    const res = await kiosk.rechargeCurrent(amount.value)
    if (!res.ok) {
      ElMessage.error(res.message)
      return
    }
    await loadRecent()
    tableKey.value += 1
    await nextTick()
    ElMessage.success('充值成功')
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '充值失败')
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <div class="kiosk-page">
    <el-alert
      v-if="currentWallet"
      :key="`bal-${currentWallet.cardNo}-${currentWallet.balance.toFixed(2)}`"
      type="info"
      :closable="false"
      show-icon
      class="mb"
      :title="`为卡号 ${currentWallet.cardNo} 充值（当前 ¥${currentWallet.balance.toFixed(2)}）`"
    />

    <el-card shadow="hover">
      <template #header>校园卡电子钱包充值（MQTT 同步）</template>
      <el-form label-width="100px">
        <el-form-item label="金额（元）">
          <el-input-number v-model="amount" :min="0.01" :max="500" :step="1" :precision="2" />
        </el-form-item>
        <el-form-item>
          <el-button type="primary" :loading="submitting" @click="submit">确认充值</el-button>
        </el-form-item>
      </el-form>
    </el-card>

    <el-card class="mt" shadow="never">
      <template #header>最近充值流水</template>
      <el-table v-if="recent.length" :key="tableKey" :data="recent" size="small" stripe>
        <el-table-column prop="time" label="时间" min-width="170">
          <template #default="{ row }">{{ new Date(row.time).toLocaleString('zh-CN') }}</template>
        </el-table-column>
        <el-table-column prop="amount" label="金额" width="120">
          <template #default="{ row }">+¥{{ row.amount.toFixed(2) }}</template>
        </el-table-column>
        <el-table-column prop="balanceAfter" label="充值后余额" width="120">
          <template #default="{ row }">¥{{ row.balanceAfter.toFixed(2) }}</template>
        </el-table-column>
      </el-table>
      <el-empty v-else description="暂无充值记录" />
    </el-card>
  </div>
</template>

<style scoped>
.kiosk-page {
  width: 100%;
  max-width: none;
  margin: 0;
}
.mb {
  margin-bottom: 16px;
}
.mt {
  margin-top: 20px;
}
:deep(.el-table) {
  width: 100%;
}
</style>
