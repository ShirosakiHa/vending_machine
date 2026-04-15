import './assets/main.css'
import 'element-plus/dist/index.css'

import { createApp } from 'vue'
import { createPinia } from 'pinia'
import ElementPlus from 'element-plus'
import zhCn from 'element-plus/es/locale/lang/zh-cn'
import mqtt from 'mqtt'

import App from './App.vue'
import router from './router'
import { request } from './utils/request'

const app = createApp(App)

app.config.globalProperties.$http = request
app.config.globalProperties.$mqtt = mqtt

app.use(createPinia())
app.use(router)
app.use(ElementPlus, { locale: zhCn })

app.mount('#app')
