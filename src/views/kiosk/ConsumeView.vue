<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import type { Component } from 'vue'
import {
  Bowl,
  ColdDrink,
  Food,
  Goods,
  IceCream,
  IceDrink,
  MilkTea,
} from '@element-plus/icons-vue'
import { useKioskStore } from '@/stores/kiosk'
import type { ProductItem } from '@/stores/kiosk'

const router = useRouter()
const kiosk = useKioskStore()

/** 按商品名匹配图标，未命中则用通用图标 */
function iconForName(name: string): Component {
  if (/矿|泉水|饮水|水/.test(name)) return ColdDrink
  if (/可乐|汽水/.test(name)) return IceDrink
  if (/雪碧|柠檬|气泡/.test(name)) return IceDrink
  if (/面|粉|饭|便/.test(name)) return Bowl
  if (/面包|蛋糕|糕/.test(name)) return Food
  if (/奶|牛乳|豆浆/.test(name)) return MilkTea
  if (/薯片|脆|锅巴|零食/.test(name)) return Food
  if (/巧克力|糖|甜/.test(name)) return IceCream
  return Goods
}

const iconTints = [
  'linear-gradient(135deg, #409eff 0%, #66b1ff 100%)',
  'linear-gradient(135deg, #67c23a 0%, #95d475 100%)',
  'linear-gradient(135deg, #e6a23c 0%, #f3d19e 100%)',
  'linear-gradient(135deg, #f56c6c 0%, #fab6b6 100%)',
  'linear-gradient(135deg, #909399 0%, #c8c9cc 100%)',
  'linear-gradient(135deg, #9b59b6 0%, #d7bde2 100%)',
]

function tintAt(i: number) {
  return iconTints[i % iconTints.length]
}

const dialogVisible = ref(false)
const selected = ref<ProductItem | null>(null)
const dialogQty = ref(1)
const buying = ref(false)

onMounted(async () => {
  try {
    await kiosk.ensureReady()
    if (!kiosk.currentCardNo) {
      ElMessage.warning('请先完成刷卡')
      router.replace({ name: 'KioskCard' })
      return
    }
    await kiosk.refreshWallet()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '加载失败，请确认后端已启动')
  }
})

function onDialogClosed() {
  selected.value = null
}

function openBuy(p: ProductItem) {
  if (p.stock < 1 || !kiosk.currentCardNo) return
  selected.value = p
  dialogQty.value = 1
  dialogVisible.value = true
}

async function confirmBuy() {
  const p = selected.value
  if (!p) return
  const qty = Math.floor(Number(dialogQty.value))
  if (qty < 1) {
    ElMessage.warning('购买件数至少为 1')
    return
  }
  if (qty > p.stock) {
    ElMessage.warning(`库存不足，当前仅剩 ${p.stock} 件`)
    return
  }
  buying.value = true
  try {
    const res = await kiosk.purchase(p.id, qty)
    if (!res.ok) {
      ElMessage.error(res.message)
      return
    }
    dialogVisible.value = false
    selected.value = null
    // purchase() 内已 reload 库存与余额，此处仅提示
    ElMessage.success(`已取货「${p.name}」×${qty}，实付 ¥${res.record.total.toFixed(2)}`)
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '购买失败')
  } finally {
    buying.value = false
  }
}
</script>

<template>
  <div class="consume-page">
    <el-alert
      v-if="kiosk.currentWallet"
      type="success"
      :closable="false"
      show-icon
      class="status-bar"
      :title="`当前卡号 ${kiosk.currentWallet.cardNo} · 余额 ¥${kiosk.currentWallet.balance.toFixed(2)}`"
    />

    <el-row :gutter="20">
      <el-col v-for="(p, idx) in kiosk.products" :key="p.id" :xs="24" :sm="12" :md="8" :lg="6">
        <el-card class="product-card" shadow="hover">
          <div class="icon-box" :style="{ background: tintAt(idx) }">
            <el-icon :size="40" color="#fff">
              <component :is="iconForName(p.name)" />
            </el-icon>
          </div>
          <div class="title">{{ p.name }}</div>
          <div class="price">¥{{ p.price.toFixed(2) }}</div>
          <div class="stock">库存 {{ p.stock }} 件</div>
          <el-button
            class="buy-btn"
            type="primary"
            round
            :disabled="p.stock < 1 || !kiosk.currentCardNo"
            @click="openBuy(p)"
          >
            购买
          </el-button>
        </el-card>
      </el-col>
    </el-row>

    <el-dialog
      v-model="dialogVisible"
      :title="selected ? `购买 · ${selected.name}` : '购买'"
      width="400px"
      destroy-on-close
      align-center
      @closed="onDialogClosed"
    >
      <template v-if="selected">
        <p class="dlg-hint">单价 ¥{{ selected.price.toFixed(2) }}，库存 {{ selected.stock }} 件</p>
        <div class="dlg-row">
          <span class="dlg-label">数量</span>
          <el-input-number
            v-model="dialogQty"
            :min="1"
            :max="selected.stock"
            :step="1"
            step-strictly
            size="large"
            class="dlg-qty"
          />
        </div>
      </template>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" :loading="buying" @click="confirmBuy">确认购买</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.consume-page {
  width: 100%;
}
.status-bar {
  margin-bottom: 20px;
}
.product-card {
  margin-bottom: 20px;
  border-radius: 12px;
  text-align: center;
  transition: transform 0.2s ease;
}
.product-card:hover {
  transform: translateY(-2px);
}
.icon-box {
  width: 88px;
  height: 88px;
  margin: 0 auto 14px;
  border-radius: 20px;
  display: flex;
  align-items: center;
  justify-content: center;
  box-shadow: 0 8px 20px rgba(0, 0, 0, 0.08);
}
.title {
  font-weight: 600;
  font-size: 17px;
  color: #303133;
  margin-bottom: 6px;
}
.price {
  color: #f56c6c;
  font-size: 22px;
  font-weight: 700;
  letter-spacing: 0.02em;
}
.stock {
  color: #909399;
  font-size: 13px;
  margin: 10px 0 16px;
}
.buy-btn {
  width: 100%;
}
.dlg-hint {
  margin: 0 0 16px;
  color: #606266;
  font-size: 14px;
}
.dlg-row {
  display: flex;
  align-items: center;
  gap: 16px;
}
.dlg-label {
  flex-shrink: 0;
  font-weight: 500;
  color: #303133;
}
.dlg-qty {
  flex: 1;
}
</style>
