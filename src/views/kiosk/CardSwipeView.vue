<script setup lang="ts">
import { ref, computed } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { useKioskStore } from '@/stores/kiosk'

const router = useRouter()
const kiosk = useKioskStore()

const cardInput = ref('')
const lastWallet = ref<{ cardNo: string; balance: number; label?: string } | null>(null)
const verifying = ref(false)

const canEnter = computed(() => !!kiosk.currentCardNo)

function genNo() {
  kiosk.ensureReady().then(() => {
    cardInput.value = kiosk.randomCardNo()
    lastWallet.value = null
  })
}

async function verify() {
  verifying.value = true
  try {
    await kiosk.ensureReady()
    const r = await kiosk.verifyOrCreateCard(cardInput.value)
    if (!r.ok) {
      lastWallet.value = null
      ElMessage.error(r.message)
      return
    }
    lastWallet.value = r.wallet
    ElMessage.success('电子钱包验证通过')
  } catch (e: unknown) {
    lastWallet.value = null
    ElMessage.error(e instanceof Error ? e.message : '验证失败')
  } finally {
    verifying.value = false
  }
}

async function confirmEnter() {
  if (!lastWallet.value) {
    ElMessage.warning('请先点击「验证钱包」')
    return
  }
  kiosk.setCurrentCard(lastWallet.value.cardNo)
  await kiosk.refreshWallet()
  ElMessage.success('刷卡成功，已建立会话')
  router.push({ name: 'KioskConsume' })
}

function goConsume() {
  router.push({ name: 'KioskConsume' })
}
</script>

<template>
  <el-card shadow="hover" class="card">
    <template #header>
      <span>模拟 RFID 刷卡（13.56M）</span>
      <el-tag type="info" size="small" class="hint">SpringBoot + MQTT</el-tag>
    </template>

    <p class="desc">测试卡号：<strong>2021001001</strong>（余额100）、<strong>2021002002</strong>（余额200）；或随机生成新卡。</p>

    <el-form label-width="88px" @submit.prevent>
      <el-form-item label="卡号">
        <el-input
          v-model="cardInput"
          maxlength="10"
          placeholder="10 位数字"
          clearable
          @clear="lastWallet = null"
        />
      </el-form-item>
      <el-form-item>
        <el-button @click="genNo">自动生成卡号</el-button>
        <el-button type="primary" :loading="verifying" @click="verify">验证电子钱包</el-button>
      </el-form-item>
    </el-form>

    <el-descriptions v-if="lastWallet" :column="1" border title="当前卡信息" class="info">
      <el-descriptions-item label="卡号">{{ lastWallet.cardNo }}</el-descriptions-item>
      <el-descriptions-item label="余额（元）">{{ lastWallet.balance.toFixed(2) }}</el-descriptions-item>
      <el-descriptions-item v-if="lastWallet.label" label="备注">{{ lastWallet.label }}</el-descriptions-item>
    </el-descriptions>

    <div class="actions">
      <el-button type="success" :disabled="!lastWallet" @click="confirmEnter">确认刷卡并进入购物</el-button>
      <el-button v-if="canEnter" link type="primary" @click="goConsume">已有会话，直接去消费</el-button>
    </div>
  </el-card>
</template>

<style scoped>
.card {
  width: 100%;
  max-width: none;
  margin: 0;
  box-sizing: border-box;
}
.hint {
  margin-left: 12px;
  vertical-align: middle;
}
.desc {
  color: #606266;
  font-size: 14px;
  margin: 0 0 16px;
}
.info {
  margin-top: 8px;
}
.actions {
  margin-top: 20px;
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}
</style>
