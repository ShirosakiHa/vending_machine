/**
 * RFID 模拟工具类 — 模拟 13.56MHz（如 ISO/IEC 14443 Type A）读写器行为
 *
 * 毕设说明：
 * - 真实硬件通过串口/USB 上报卡号、扇区数据；本类用纯软件生成 UID/卡号并走 MQTT 上报。
 * - 刷卡、扣款、充值、取货等事件均以 JSON 推送到 EMQX，供后端规则引擎或数据库存档。
 *
 * 直接用法：
 *   const rfid = new RfidSimulator()
 *   const { cardNo, uidHex } = rfid.generateTag()
 *   await rfid.simulateSwipe(cardNo, uidHex)
 */
import { EmqxMqttClient, VENDING_TOPICS, getSharedMqtt } from './mqtt'

/** 模拟生成的标签信息 */
export interface SimulatedTag {
  /** RFID 芯片 UID，4 字节十六进制（大写，无空格） */
  uidHex: string
  /** 校园卡表面号：10 位数字，与售货机刷卡页校验一致 */
  cardNo: string
}

/** 扣款 / 消费业务载荷 */
export interface ConsumePublishPayload {
  cardNo: string
  productId: string
  productName: string
  qty: number
  /** 实付金额（元） */
  amount: number
  /** 扣款后余额（元） */
  balanceAfter: number
  /** 可选：订单或流水号 */
  orderId?: string
}

/** 充值业务载荷 */
export interface RechargePublishPayload {
  cardNo: string
  amount: number
  balanceAfter: number
}

/** 库存变更载荷 */
export interface InventoryPublishPayload {
  productId: string
  productName: string
  /** 变更后库存 */
  stock: number
  /** 相对变更量，可省略 */
  delta?: number
  /** 如 sale、restock、adjust */
  reason: string
}

/** 取货口事件 */
export interface PickupPublishPayload {
  cardNo: string
  /** 货道编号（模拟） */
  slot: number
  productName: string
  orderId?: string
}

export class RfidSimulator {
  constructor(private readonly mqtt: EmqxMqttClient = getSharedMqtt()) {}

  /**
   * 生成模拟电子标签（校园卡）
   * - uidHex：模拟 4 字节 UID 的十六进制表示
   * - cardNo：10 位十进制卡号，供钱包/上位机业务使用
   */
  generateTag(): SimulatedTag {
    const bytes = new Uint8Array(4)
    crypto.getRandomValues(bytes)
    const uidHex = Array.from(bytes)
      .map((b) => b.toString(16).padStart(2, '0'))
      .join('')
      .toUpperCase()

    let cardNo = ''
    for (let i = 0; i < 10; i++) cardNo += Math.floor(Math.random() * 10).toString()

    return { uidHex, cardNo }
  }

  /** 仅生成 10 位卡号（不重抛 UID） */
  generateCardNo(): string {
    return this.generateTag().cardNo
  }

  /**
   * 模拟刷卡：读卡器识别到卡片并上传卡号 / UID
   */
  async simulateSwipe(cardNo: string, uidHex?: string): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.RFID_SWIPE, {
      event: 'swipe',
      cardNo,
      uidHex: uidHex ?? null,
      readerModel: 'SIM-13.56M-RFID',
      channel: 'websocket-demo',
    })
  }

  /**
   * 模拟扣款成功后的业务上报（消费订单）
   */
  async simulateConsumeBiz(data: ConsumePublishPayload): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.BUSINESS_CONSUME, {
      type: 'consume',
      ...data,
    })
  }

  /**
   * 模拟充值成功后的业务上报
   */
  async simulateRechargeBiz(data: RechargePublishPayload): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.BUSINESS_RECHARGE, {
      type: 'recharge',
      ...data,
    })
  }

  /**
   * 模拟库存变更（售货机库存同步）
   */
  async simulateInventoryBiz(data: InventoryPublishPayload): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.BUSINESS_INVENTORY, {
      type: 'inventory',
      ...data,
    })
  }

  /**
   * 模拟取货口开闸 / 掉货完成（硬件传感器语义）
   */
  async simulatePickup(data: PickupPublishPayload): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.RFID_PICKUP, {
      event: 'pickup',
      ...data,
    })
  }

  /**
   * 兼容旧主题：向 vending/machine/consume 推送一条消费记录（与 kiosk 页面一致）
   */
  async publishMachineConsumeRecord(payload: Record<string, unknown>): Promise<void> {
    await this.mqtt.publish(VENDING_TOPICS.MACHINE_CONSUME, payload)
  }

  /**
   * 一键演示：刷卡 → 扣款业务 → 库存扣减 → 取货事件 → 机器消费主题
   * 方便论文里「串联流程」截图或录屏。
   */
  async demoPurchaseSequence(params: {
    tag?: SimulatedTag
    productId: string
    productName: string
    qty: number
    amount: number
    balanceAfter: number
    stockAfter: number
    slot?: number
    orderId?: string
  }): Promise<void> {
    const tag = params.tag ?? this.generateTag()
    const orderId = params.orderId ?? `ORD-${Date.now()}`

    await this.simulateSwipe(tag.cardNo, tag.uidHex)
    await this.simulateConsumeBiz({
      cardNo: tag.cardNo,
      productId: params.productId,
      productName: params.productName,
      qty: params.qty,
      amount: params.amount,
      balanceAfter: params.balanceAfter,
      orderId,
    })
    await this.simulateInventoryBiz({
      productId: params.productId,
      productName: params.productName,
      stock: params.stockAfter,
      delta: -params.qty,
      reason: 'sale',
    })
    await this.simulatePickup({
      cardNo: tag.cardNo,
      slot: params.slot ?? 1,
      productName: params.productName,
      orderId,
    })
    await this.publishMachineConsumeRecord({
      machineId: 'VM-DEMO-01',
      cardNo: tag.cardNo,
      productId: params.productId,
      productName: params.productName,
      qty: params.qty,
      total: params.amount,
      orderId,
    })
  }
}

/**
 * 默认实例，页面或 Store 可直接：import { rfid } from '@/utils/rfid'
 */
export const rfid = new RfidSimulator()
