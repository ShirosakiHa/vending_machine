<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { httpGet, httpPut } from '@/utils/request'

interface Row {
  id: number
  name: string
  price: number
}

const table = ref<Row[]>([])
const draft = reactive<Record<number, number>>({})

async function load() {
  const list = await httpGet<{ id: number; name: string; price: number | string }[]>('/api/product/list')
  table.value = list.map((p) => ({ id: p.id, name: p.name, price: Number(p.price) }))
  for (const r of table.value) draft[r.id] = r.price
}

onMounted(() => load().catch((e) => ElMessage.error(e.message)))

function resetRow(row: Row) {
  draft[row.id] = row.price
}

async function saveRow(row: Row) {
  try {
    await httpPut(`/api/product/${row.id}/price`, { price: draft[row.id] })
    ElMessage.success('售价已更新')
    await load()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '失败')
  }
}
</script>

<template>
  <el-card shadow="never">
    <template #header>售价维护</template>
    <el-table :data="table" stripe>
      <el-table-column prop="name" label="商品" min-width="140" />
      <el-table-column prop="id" label="ID" width="72" />
      <el-table-column label="系统价" width="120">
        <template #default="{ row }">¥{{ row.price.toFixed(2) }}</template>
      </el-table-column>
      <el-table-column label="新价格" min-width="200">
        <template #default="{ row }">
          <el-input-number
            :model-value="draft[row.id]"
            :min="0"
            :max="9999"
            :step="0.5"
            :precision="2"
            @update:model-value="(v: number | undefined) => (draft[row.id] = v ?? 0)"
          />
        </template>
      </el-table-column>
      <el-table-column label="操作" width="160" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click="saveRow(row)">保存</el-button>
          <el-button link @click="resetRow(row)">撤销</el-button>
        </template>
      </el-table-column>
    </el-table>
  </el-card>
</template>
