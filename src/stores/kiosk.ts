import { computed, ref } from 'vue'
import { defineStore } from 'pinia'
import { httpGet, httpPost, request } from '@/utils/request'
import { getSharedMqtt, VENDING_TOPICS } from '@/utils/mqtt'

const SESSION_CARD = 'kiosk_session_card'

export interface WalletCard {
  cardNo: string
  balance: number
  label?: string
  uidHex?: string
}

export interface ProductItem {
  id: string
  name: string
  price: number
  stock: number
  remark?: string
}

export interface ConsumeRecord {
  id: string
  cardNo: string
  productId: string
  productName: string
  qty: number
  unitPrice: number
  total: number
  time: string
}

export interface RechargeRecord {
  id: string
  cardNo: string
  amount: number
  balanceAfter: number
  time: string
}

interface InvRow {
  productId: number
  name: string
  price: number | string
  stock: number
}

interface ApiWallet {
  cardNo: string
  balance: number | string
  label?: string
  uidHex?: string
}

function num(v: number | string): number {
  return typeof v === 'number' ? v : Number(v)
}

function mapWallet(w: ApiWallet): WalletCard {
  return {
    cardNo: w.cardNo,
    balance: num(w.balance),
    label: w.label,
    uidHex: w.uidHex,
  }
}

/** 13.56M UID 模拟：8 位 HEX */
function randomUidHex() {
  const b = new Uint8Array(4)
  crypto.getRandomValues(b)
  return Array.from(b)
    .map((x) => x.toString(16).padStart(2, '0'))
    .join('')
    .toUpperCase()
}

export function newRequestId() {
  return crypto.randomUUID()
}

export const useKioskStore = defineStore('kiosk', () => {
  const products = ref<ProductItem[]>([])
  const currentCardNo = ref<string | null>(sessionStorage.getItem(SESSION_CARD))
  const lastWallet = ref<WalletCard | null>(null)
  const ready = ref(false)

  async function ensureReady() {
    if (ready.value) return
    const rows = await httpGet<InvRow[]>('/api/inventory/list')
    products.value = rows.map((r) => ({
      id: String(r.productId),
      name: r.name,
      price: num(r.price),
      stock: r.stock,
      remark: '',
    }))
    ready.value = true
  }

  async function reloadProducts() {
    const rows = await httpGet<InvRow[]>('/api/inventory/list')
    products.value = rows.map((r) => ({
      id: String(r.productId),
      name: r.name,
      price: num(r.price),
      stock: r.stock,
      remark: '',
    }))
  }

  const currentWallet = computed(() => {
    if (lastWallet.value && lastWallet.value.cardNo === currentCardNo.value) {
      return lastWallet.value
    }
    return null
  })

  function randomCardNo() {
    let s = ''
    for (let i = 0; i < 10; i++) s += Math.floor(Math.random() * 10).toString()
    return s
  }

  function setCurrentCard(cardNo: string) {
    currentCardNo.value = cardNo
    sessionStorage.setItem(SESSION_CARD, cardNo)
  }

  async function refreshWallet() {
    const no = currentCardNo.value
    if (!no) {
      lastWallet.value = null
      return
    }
    const w = await httpGet<ApiWallet>(`/api/wallet/${encodeURIComponent(no)}`)
    lastWallet.value = mapWallet(w)
  }

  /**
   * REST 刷卡 + MQTT 上行（mirror=false，后端可订阅幂等入库）
   */
  async function verifyOrCreateCard(
    cardNo: string,
  ): Promise<{ ok: true; wallet: WalletCard } | { ok: false; message: string }> {
    await ensureReady()
    const trimmed = cardNo.trim()
    if (!/^\d{10}$/.test(trimmed)) {
      return { ok: false, message: '请输入 10 位数字卡号' }
    }
    const uid = randomUidHex()
    await httpPost('/api/wallet/verify', { cardNo: trimmed, uidHex: uid })
    const w = await httpGet<ApiWallet>(`/api/wallet/${encodeURIComponent(trimmed)}`)
    // 刷卡建档以 REST 为准；后端已可选发布 MQTT。浏览器再连 EMQX 会在未启动 broker 时阻塞/失败，故不在此 await。
    void getSharedMqtt()
      .publish(VENDING_TOPICS.RFID_SWIPE, {
        event: 'swipe',
        cardNo: trimmed,
        uidHex: uid,
        readerModel: 'WEB-13.56M',
      })
      .catch(() => {
        /* 无 EMQX 时忽略，不影响验证 */
      })
    const wallet = mapWallet(w)
    lastWallet.value = wallet
    return { ok: true, wallet }
  }

  async function rechargeCurrent(
    amount: number,
  ): Promise<{ ok: true } | { ok: false; message: string }> {
    const no = currentCardNo.value
    if (!no) return { ok: false, message: '请先刷卡' }
    if (amount < 0.01 || amount > 500) return { ok: false, message: '单次充值范围 0.01～500 元' }
    const requestId = newRequestId()
    await httpPost('/api/wallet/recharge', { cardNo: no, amount, requestId })
    await refreshWallet()
    void getSharedMqtt()
      .publish(VENDING_TOPICS.BUSINESS_RECHARGE, {
        type: 'recharge',
        cardNo: no,
        amount,
        requestId,
      })
      .catch(() => {})
    return { ok: true }
  }

  async function purchase(
    productId: string,
    qty: number,
  ): Promise<{ ok: true; record: ConsumeRecord; orderId: number } | { ok: false; message: string }> {
    const no = currentCardNo.value
    if (!no) return { ok: false, message: '请先刷卡' }
    const requestId = newRequestId()
    const res = await httpPost<{
      order: { id: number; orderNo: string }
      consume: {
        id: number
        cardNo: string
        productId: number
        productName: string
        qty: number
        unitPrice: number | string
        total: number | string
        createTime: string
      }
    }>('/api/order/purchase', {
      cardNo: no,
      productId: Number(productId),
      qty,
      requestId,
    })

    try {
      await request.post(`/api/order/${res.order.id}/pickup`)
    } catch {
      /* 取货接口失败时订单与扣款已在 purchase 事务内完成，仍刷新前端数据 */
    }

    const c = res.consume
    const record: ConsumeRecord = {
      id: String(c.id),
      cardNo: c.cardNo,
      productId: String(c.productId),
      productName: c.productName,
      qty: c.qty,
      unitPrice: num(c.unitPrice),
      total: num(c.total),
      time: c.createTime,
    }
    await reloadProducts()
    await refreshWallet()

    // 浏览器连 EMQX 可能长时间挂起，禁止 await，避免卡住 UI、库存与余额无法刷新
    const mqtt = getSharedMqtt()
    void mqtt
      .publish(VENDING_TOPICS.CMD_PURCHASE, {
        cardNo: no,
        productId: Number(productId),
        qty,
        requestId,
      })
      .catch(() => {})
    void mqtt
      .publish(VENDING_TOPICS.MACHINE_CONSUME, {
        machineId: 'VM-VUE-01',
        orderNo: res.order.orderNo,
        cardNo: no,
        productId: Number(productId),
        productName: res.consume.productName,
        qty,
        total: num(res.consume.total),
        requestId,
      })
      .catch(() => {})

    return { ok: true, record, orderId: res.order.id }
  }

  async function consumeListForCard(cardNo: string): Promise<ConsumeRecord[]> {
    const list = await httpGet<
      {
        id: number
        cardNo: string
        productId: number
        productName: string
        qty: number
        unitPrice: number | string
        total: number | string
        createTime: string
      }[]
    >(`/api/consume/list?cardNo=${encodeURIComponent(cardNo)}`)
    return list.map((r) => ({
      id: String(r.id),
      cardNo: r.cardNo,
      productId: String(r.productId),
      productName: r.productName,
      qty: r.qty,
      unitPrice: num(r.unitPrice),
      total: num(r.total),
      time: r.createTime,
    }))
  }

  async function rechargeListForCard(cardNo: string): Promise<RechargeRecord[]> {
    const list = await httpGet<
      {
        id: number
        cardNo: string
        amount: number | string
        balanceAfter: number | string
        createTime: string
      }[]
    >(`/api/wallet/recharge/list?cardNo=${encodeURIComponent(cardNo)}`)
    return list.map((r) => ({
      id: String(r.id),
      cardNo: r.cardNo,
      amount: num(r.amount),
      balanceAfter: num(r.balanceAfter),
      time: r.createTime,
    }))
  }

  return {
    products,
    currentCardNo,
    ready,
    lastWallet,
    currentWallet,
    ensureReady,
    reloadProducts,
    randomCardNo,
    verifyOrCreateCard,
    setCurrentCard,
    refreshWallet,
    rechargeCurrent,
    purchase,
    consumeListForCard,
    rechargeListForCard,
  }
})
