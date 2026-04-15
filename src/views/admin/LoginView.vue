<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { useAdminAuthStore } from '@/stores/adminAuth'

const router = useRouter()
const route = useRoute()
const auth = useAdminAuthStore()

const loading = ref(false)
const form = reactive({
  username: 'admin',
  password: '123456',
})

async function onSubmit() {
  loading.value = true
  try {
    const res = await auth.login(form.username.trim(), form.password)
    if (!res.ok) {
      ElMessage.error(res.message)
      return
    }
    ElMessage.success('登录成功')
    const r = route.query.redirect
    if (typeof r === 'string' && r.startsWith('/') && !r.startsWith('//')) {
      await router.replace(r)
    } else {
      await router.replace({ name: 'AdminProducts' })
    }
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <div class="wrap">
    <el-card class="card" shadow="always">
      <template #header>
        <span>商家后台登录</span>
      </template>
      <p class="tip">对接 SpringBoot：<strong>admin</strong> / <strong>123456</strong></p>
      <el-form :model="form" label-width="80px" @submit.prevent="onSubmit">
        <el-form-item label="账号">
          <el-input v-model="form.username" autocomplete="username" />
        </el-form-item>
        <el-form-item label="密码">
          <el-input v-model="form.password" type="password" show-password autocomplete="current-password" />
        </el-form-item>
        <el-form-item>
          <el-button type="primary" native-type="submit" :loading="loading" style="width: 100%">登 录</el-button>
        </el-form-item>
      </el-form>
      <el-button link type="primary" @click="router.push({ path: '/kiosk/card' })">返回售货机端</el-button>
    </el-card>
  </div>
</template>

<style scoped>
.wrap {
  min-height: 100vh;
  display: flex;
  align-items: center;
  justify-content: center;
  background: linear-gradient(135deg, #eef2ff 0%, #fff 50%, #f0f9ff 100%);
  padding: 24px;
}
.card {
  width: 100%;
  max-width: 420px;
}
.tip {
  font-size: 13px;
  color: #606266;
  margin: 0 0 16px;
}
</style>
