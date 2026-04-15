import { getSharedMqtt, VENDING_TOPICS } from '@/utils/mqtt'

/**
 * 异步上报消费记录到 EMQX（不阻塞界面；失败仅打日志）
 * 复用全局 MQTT 长连接，与 RFID 模拟器、其他业务共用同一 Broker。
 */
export function publishConsumeRecord(payload: Record<string, unknown>): void {
  void getSharedMqtt()
    .publish(VENDING_TOPICS.MACHINE_CONSUME, payload)
    .catch((e) => {
      console.warn('MQTT 上报失败（本地已保存）', e)
    })
}
