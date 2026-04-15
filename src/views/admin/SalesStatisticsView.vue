<script setup lang="ts">
import { nextTick, onMounted, onUnmounted, ref } from 'vue'
import * as echarts from 'echarts'
import { ElMessage } from 'element-plus'
import { httpGet } from '@/utils/request'

const barRef = ref<HTMLDivElement>()
const pieRef = ref<HTMLDivElement>()
let chartBar: echarts.ECharts | null = null
let chartPie: echarts.ECharts | null = null

const summary = ref({
  orderCount: 0,
  totalAmount: 0,
  totalQty: 0,
  consumeCount: 0,
})

interface ConsumeApi {
  createTime: string
  total: number | string
  qty: number
  productName: string
}

function dayKey(iso: string) {
  const d = new Date(iso)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

function lastNDays(n: number) {
  const out: string[] = []
  const base = new Date()
  base.setHours(0, 0, 0, 0)
  for (let i = n - 1; i >= 0; i--) {
    const x = new Date(base)
    x.setDate(x.getDate() - i)
    out.push(dayKey(x.toISOString()))
  }
  return out
}

function num(v: number | string) {
  return typeof v === 'number' ? v : Number(v)
}

async function renderCharts() {
  const list = await httpGet<ConsumeApi[]>('/api/consume/list')
  const days = lastNDays(7)
  const amountMap: Record<string, number> = Object.fromEntries(days.map((d) => [d, 0]))
  const qtyMap: Record<string, number> = Object.fromEntries(days.map((d) => [d, 0]))
  const pieMap: Record<string, number> = {}
  for (const r of list) {
    const k = dayKey(r.createTime)
    if (k in amountMap) {
      amountMap[k] = (amountMap[k] ?? 0) + num(r.total)
      qtyMap[k] = (qtyMap[k] ?? 0) + r.qty
    }
    const pn = r.productName || '未知'
    pieMap[pn] = (pieMap[pn] ?? 0) + r.qty
  }
  const pieData = Object.entries(pieMap).map(([name, value]) => ({ name, value }))

  if (!barRef.value || !pieRef.value) return
  if (!chartBar) chartBar = echarts.init(barRef.value)
  if (!chartPie) chartPie = echarts.init(pieRef.value)

  chartBar.setOption({
    title: { text: '近 7 日销售趋势', left: 0, textStyle: { fontSize: 14 } },
    tooltip: { trigger: 'axis' },
    legend: { data: ['销售额（元）', '销量（件）'], bottom: 0 },
    grid: { left: 48, right: 48, top: 48, bottom: 56 },
    xAxis: { type: 'category', data: days },
    yAxis: [{ type: 'value', name: '金额' }, { type: 'value', name: '件数' }],
    series: [
      {
        name: '销售额（元）',
        type: 'bar',
        data: days.map((d) => Math.round((amountMap[d] ?? 0) * 100) / 100),
      },
      {
        name: '销量（件）',
        type: 'line',
        yAxisIndex: 1,
        smooth: true,
        data: days.map((d) => qtyMap[d] ?? 0),
      },
    ],
  })

  chartPie.setOption({
    title: { text: '商品销量占比', left: 0, textStyle: { fontSize: 14 } },
    tooltip: { trigger: 'item', formatter: '{b}: {c} 件 ({d}%)' },
    legend: { bottom: 0, type: 'scroll' },
    series: [
      {
        type: 'pie',
        radius: ['36%', '62%'],
        data: pieData.length ? pieData : [{ name: '暂无', value: 1 }],
        label: { formatter: '{b}\n{d}%' },
      },
    ],
  })
}

async function load() {
  try {
    const s = await httpGet<{
      orderCount: number
      consumeCount: number
      totalAmount: number | string
      totalQty: number
    }>('/api/stats/summary')
    summary.value = {
      orderCount: s.orderCount,
      consumeCount: s.consumeCount,
      totalAmount: num(s.totalAmount),
      totalQty: s.totalQty,
    }
    await nextTick()
    await renderCharts()
  } catch (e: unknown) {
    ElMessage.error(e instanceof Error ? e.message : '加载失败')
  }
}

function resize() {
  chartBar?.resize()
  chartPie?.resize()
}

onMounted(async () => {
  await load()
  window.addEventListener('resize', resize)
})

onUnmounted(() => {
  window.removeEventListener('resize', resize)
  chartBar?.dispose()
  chartPie?.dispose()
  chartBar = null
  chartPie = null
})
</script>

<template>
  <div>
    <el-row :gutter="16" class="stats">
      <el-col :xs="24" :sm="8">
        <el-card shadow="hover">
          <div class="label">订单笔数</div>
          <div class="num">{{ summary.orderCount }}</div>
        </el-card>
      </el-col>
      <el-col :xs="24" :sm="8">
        <el-card shadow="hover">
          <div class="label">销售总额（元）</div>
          <div class="num">{{ summary.totalAmount.toFixed(2) }}</div>
        </el-card>
      </el-col>
      <el-col :xs="24" :sm="8">
        <el-card shadow="hover">
          <div class="label">总销量（件）</div>
          <div class="num">{{ summary.totalQty }}</div>
        </el-card>
      </el-col>
    </el-row>

    <el-row :gutter="16" class="charts">
      <el-col :xs="24" :lg="14">
        <el-card shadow="never">
          <div ref="barRef" class="chart" />
        </el-card>
      </el-col>
      <el-col :xs="24" :lg="10">
        <el-card shadow="never">
          <div ref="pieRef" class="chart pie" />
        </el-card>
      </el-col>
    </el-row>

    <p class="hint">数据来自 SpringBoot + MySQL；可先在售货机端下单再刷新本页。</p>
  </div>
</template>

<style scoped>
.stats {
  margin-bottom: 16px;
}
.label {
  font-size: 13px;
  color: #909399;
}
.num {
  margin-top: 8px;
  font-size: 24px;
  font-weight: 700;
  color: #303133;
}
.charts {
  align-items: stretch;
}
.chart {
  width: 100%;
  height: 340px;
}
.hint {
  margin: 16px 4px 0;
  font-size: 12px;
  color: #909399;
}
</style>
