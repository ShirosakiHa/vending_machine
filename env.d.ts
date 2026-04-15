/// <reference types="vite/client" />

import type { AxiosInstance } from 'axios'
import type mqtt from 'mqtt'

declare module 'vue' {
  interface ComponentCustomProperties {
    $http: AxiosInstance
    $mqtt: typeof mqtt
  }
}

interface ImportMetaEnv {
  readonly VITE_API_BASE_URL?: string
  /** EMQX WebSocket，如 ws://127.0.0.1:8083/mqtt；未配置时使用代码内默认（见 src/utils/mqtt.ts） */
  readonly VITE_MQTT_WS_URL?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
