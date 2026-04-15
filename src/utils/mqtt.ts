/**
 * MQTT 工具类 — 连接本地 EMQX（默认 WebSocket）
 *
 * 本地 EMQX 常见端口：
 * - MQTT TCP：1883
 * - WebSocket：8083，路径多为 /mqtt（浏览器必须使用 WS/WSS）
 *
 * 环境变量 VITE_MQTT_WS_URL 可覆盖默认地址，例如：
 * ws://127.0.0.1:8083/mqtt
 */
import mqtt, { type IClientOptions, type MqttClient } from 'mqtt'

/** 浏览器连 EMQX 时的默认 WebSocket 地址 */
export const DEFAULT_EMQX_WS_URL = 'ws://127.0.0.1:8083/mqtt'

/** 与售货机业务相关的主题常量（便于与 EMQX 规则引擎、后端统一约定） */
export const VENDING_TOPICS = {
  MACHINE_CONSUME: 'vending/machine/consume',
  RFID_SWIPE: 'vending/rfid/swipe',
  RFID_PICKUP: 'vending/rfid/pickup',
  BUSINESS_CONSUME: 'vending/business/consume',
  BUSINESS_RECHARGE: 'vending/business/recharge',
  BUSINESS_INVENTORY: 'vending/business/inventory',
  /** 与 Java 后端约定：纯 MQTT 下单（幂等 requestId） */
  CMD_PURCHASE: 'vending/cmd/purchase',
} as const

export type JsonPayload = Record<string, unknown>

export interface EmqxConnectOptions {
  /** 连接地址，默认读环境变量或 DEFAULT_EMQX_WS_URL */
  url?: string
  clientId?: string
  username?: string
  password?: string
  /** 自动重连间隔（毫秒），0 关闭 */
  reconnectPeriod?: number
  /** 透传 mqtt.js 连接参数（可选） */
  extra?: Omit<IClientOptions, 'clientId' | 'username' | 'password' | 'reconnectPeriod'>
}

/** 解析最终连接 URL */
function resolveBrokerUrl(explicit?: string): string {
  return explicit ?? import.meta.env.VITE_MQTT_WS_URL ?? DEFAULT_EMQX_WS_URL
}

/**
 * EMQX MQTT 客户端封装：单连接复用 publish / subscribe，适合前端毕设演示。
 */
export class EmqxMqttClient {
  private client: MqttClient | null = null
  private connecting: Promise<void> | null = null

  constructor(private readonly options: EmqxConnectOptions = {}) {}

  /** 当前配置的 Broker 地址 */
  get brokerUrl(): string {
    return resolveBrokerUrl(this.options.url)
  }

  /** 是否已连接 */
  get connected(): boolean {
    return this.client?.connected === true
  }

  /**
   * 建立连接（幂等：已连接则直接返回）
   */
  async connect(): Promise<void> {
    if (this.client?.connected) return
    if (this.connecting) return this.connecting

    this.connecting = new Promise((resolve, reject) => {
      const opts: IClientOptions = {
        clientId: this.options.clientId ?? `vending-web-${Math.random().toString(36).slice(2, 10)}`,
        username: this.options.username,
        password: this.options.password,
        reconnectPeriod: this.options.reconnectPeriod ?? 3000,
        connectTimeout: 10_000,
        keepalive: 30,
        clean: true,
        ...this.options.extra,
      }

      const c = mqtt.connect(this.brokerUrl, opts)

      const onError = (err: Error) => {
        c.removeListener('connect', onConnect)
        this.connecting = null
        reject(err)
      }

      const onConnect = () => {
        c.removeListener('error', onError)
        this.client = c
        this.connecting = null
        c.on('error', (e) => console.warn('[MQTT] 连接异常', e))
        c.on('reconnect', () => console.info('[MQTT] 正在重连…'))
        resolve()
      }

      c.once('connect', onConnect)
      c.once('error', onError)
    })

    return this.connecting
  }

  /**
   * 发布 JSON 消息（自动附加 ts 字段为 ISO 时间）
   * @param topic 主题
   * @param payload 业务对象
   * @param qos QoS 等级，默认 0
   */
  async publish(topic: string, payload: JsonPayload, qos: 0 | 1 | 2 = 0): Promise<void> {
    await this.connect()
    /** 浏览器上行：mirror=false，后端订阅才可入库；服务端回源消息为 mirror=true */
    const body = JSON.stringify({
      ...payload,
      mirror: false,
      ts: new Date().toISOString(),
    })
    const c = this.client
    if (!c) throw new Error('MQTT 客户端未初始化')

    await new Promise<void>((resolve, reject) => {
      c.publish(topic, body, { qos }, (err) => {
        if (err) reject(err)
        else resolve()
      })
    })
  }

  /**
   * 订阅主题并在收到消息时回调（字符串 payload）
   */
  async subscribe(topic: string, onMessage: (t: string, payload: string) => void): Promise<void> {
    await this.connect()
    const c = this.client
    if (!c) throw new Error('MQTT 客户端未初始化')

    await new Promise<void>((resolve, reject) => {
      c.subscribe(topic, { qos: 0 }, (err) => {
        if (err) reject(err)
        else resolve()
      })
    })

    c.on('message', (t, buf) => {
      if (t === topic) onMessage(t, buf.toString())
    })
  }

  /** 主动断开（页面卸载时可调用） */
  disconnect(): void {
    this.client?.end(true)
    this.client = null
    this.connecting = null
  }
}

/** 全局单例：整个应用共享一条 MQTT 连接，减少 EMQX 侧会话占用 */
let shared: EmqxMqttClient | null = null

export function getSharedMqtt(options?: EmqxConnectOptions): EmqxMqttClient {
  if (!shared) shared = new EmqxMqttClient(options)
  return shared
}

/**
 * 轻量「发完即走」：每次新建短连接（不推荐高频调用，仅工具方法备用）
 */
export async function publishOnce(topic: string, payload: JsonPayload, url?: string): Promise<void> {
  const one = new EmqxMqttClient({
    url,
    reconnectPeriod: 0,
  })
  try {
    await one.connect()
    await one.publish(topic, payload)
  } finally {
    one.disconnect()
  }
}
