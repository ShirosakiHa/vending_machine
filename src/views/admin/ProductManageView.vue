<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { httpDelete, httpGet, httpPost, httpPut } from '@/utils/request'

interface Row {
  id: number
  name: string
  price: number
  stock: number
  remark?: string
}

const table = ref<Row[]>([])
const dialogVisible = ref(false)
const editingId = ref<number | null>(null)
const form = reactive({
  name: '',
  price: 0,
  stock: 0,
  remark: '',
})

async function load() {
  const [plist, inv] = await Promise.all([
    httpGet<{ id: number; name: string; price: number | string; remark?: string }[]>(
      '/api/product/list',
    ),
    httpGet<{ productId: number; stock: number }[]>('/api/inventory/list'),
  ])
  const sm = new Map(inv.map((i) => [i.productId, i.stock]))
  table.value = plist.map((p) => ({
    id: p.id,
    name: p.name,
    price: Number(p.price),
    stock: sm.get(p.id) ?? 0,
    remark: p.remark,
  }))
}

onMounted(() => load().catch((e) => ElMessage.error(e.message)))

function resetForm() {
  editingId.value = null
  form.name = ''
  form.price = 0
  form.stock = 0
  form.remark = ''
}

function openCreate() {
  resetForm()
  dialogVisible.value = true
}

function openEdit(row: Row) {
  editingId.value = row.id
  form.name = row.name
  form.price = row.price
  form.stock = row.stock
  form.remark = row.remark ?? ''
  dialogVisible.value = true
}

async function save() {
  try {
    if (editingId.value != null) {
      await httpPut('/api/product', {
        id: editingId.value,
        name: form.name,
        price: form.price,
        remark: form.remark,
      })
      await httpPut(`/api/inventory/${editingId.value}`, {
        stock: form.stock,
        reason: 'admin_edit',
      })
      ElMessage.success('已保存')
    } else {
      await httpPost('/api/product', {
        name: form.name,
        price: form.price,
        remark: form.remark,
        stock: form.stock,
      })
      ElMessage.success('已新增')
    }
    dialogVisible.value = false
    await load()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '失败')
  }
}

async function remove(row: Row) {
  try {
    await ElMessageBox.confirm(`确定删除「${row.name}」？`, '提示', { type: 'warning' })
  } catch {
    return
  }
  try {
    await httpDelete(`/api/product/${row.id}`)
    ElMessage.success('已删除')
    await load()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '删除失败')
  }
}
</script>

<template>
  <el-card shadow="never">
    <template #header>
      <div class="head">
        <span>商品管理</span>
        <el-button type="primary" size="small" @click="openCreate">新增商品</el-button>
      </div>
    </template>

    <el-table :data="table" stripe size="default">
      <el-table-column prop="id" label="ID" width="72" />
      <el-table-column prop="name" label="名称" min-width="120" />
      <el-table-column prop="price" label="售价" width="100">
        <template #default="{ row }">¥{{ row.price.toFixed(2) }}</template>
      </el-table-column>
      <el-table-column prop="stock" label="库存" width="80" />
      <el-table-column prop="remark" label="备注" min-width="100" show-overflow-tooltip />
      <el-table-column label="操作" width="160" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click="openEdit(row)">编辑</el-button>
          <el-button link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog v-model="dialogVisible" :title="editingId != null ? '编辑商品' : '新增商品'" width="480px" destroy-on-close>
      <el-form :model="form" label-width="100px">
        <el-form-item label="名称" required>
          <el-input v-model="form.name" maxlength="40" />
        </el-form-item>
        <el-form-item label="售价（元）">
          <el-input-number v-model="form.price" :min="0" :max="9999" :step="0.5" :precision="2" />
        </el-form-item>
        <el-form-item label="库存">
          <el-input-number v-model="form.stock" :min="0" :max="99999" :step="1" />
        </el-form-item>
        <el-form-item label="备注">
          <el-input v-model="form.remark" type="textarea" :rows="2" maxlength="120" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" @click="save">保存</el-button>
      </template>
    </el-dialog>
  </el-card>
</template>

<style scoped>
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
</style>
