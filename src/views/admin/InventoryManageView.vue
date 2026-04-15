<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { httpGet, httpPut } from '@/utils/request'

interface Row {
  productId: number
  name: string
  price: number
  stock: number
  lowStock: boolean
}

const table = ref<Row[]>([])
const dialogVisible = ref(false)
const target = ref<Row | null>(null)
const form = reactive({ stock: 0 })

async function load() {
  const list = await httpGet<Row[]>('/api/inventory/list')
  table.value = list.map((r) => ({
    ...r,
    price: Number(r.price),
  }))
}

onMounted(() => load().catch((e) => ElMessage.error(e.message)))

function openAdjust(row: Row) {
  target.value = row
  form.stock = row.stock
  dialogVisible.value = true
}

async function saveStock() {
  if (!target.value) return
  try {
    await httpPut(`/api/inventory/${target.value.productId}`, {
      stock: form.stock,
      reason: 'admin_adjust',
    })
    ElMessage.success('库存已更新')
    dialogVisible.value = false
    await load()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '失败')
  }
}
</script>

<template>
  <div>
    <el-alert
      v-if="table.filter((r) => r.lowStock).length"
      type="warning"
      show-icon
      :closable="false"
      class="mb"
      :title="`有 ${table.filter((r) => r.lowStock).length} 个 SKU 库存低于 10，请及时补货`"
    />

    <el-card shadow="never">
      <template #header>库存管理</template>
      <el-table :data="table" stripe>
        <el-table-column prop="name" label="商品" min-width="120" />
        <el-table-column prop="productId" label="ID" width="72" />
        <el-table-column prop="stock" label="库存" width="100" />
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag v-if="row.lowStock" type="danger" size="small">预警</el-tag>
            <el-tag v-else type="success" size="small">正常</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="操作" width="120">
          <template #default="{ row }">
            <el-button link type="primary" @click="openAdjust(row)">调整</el-button>
          </template>
        </el-table-column>
      </el-table>
    </el-card>

    <el-dialog v-model="dialogVisible" title="调整库存" width="400px" destroy-on-close>
      <p v-if="target" class="muted">{{ target.name }}</p>
      <el-form label-width="88px">
        <el-form-item label="新库存">
          <el-input-number v-model="form.stock" :min="0" :max="99999" :step="1" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" @click="saveStock">保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.mb {
  margin-bottom: 16px;
}
.muted {
  margin-bottom: 12px;
  color: #606266;
}
</style>
