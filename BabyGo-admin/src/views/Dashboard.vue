<template>
  <div class="dashboard">
    <div class="stats-grid">
      <div class="stat-card" v-for="item in statCards" :key="item.label">
        <div class="stat-icon" :class="item.iconClass">
          <el-icon><component :is="item.icon" /></el-icon>
        </div>
        <div class="stat-info">
          <p class="stat-value">{{ item.value }}</p>
          <p class="stat-label">{{ item.label }}</p>
        </div>
      </div>
    </div>
    <div class="chart-grid">
      <div class="chart-card">
        <h3>本周打卡趋势</h3>
        <div ref="checkChartRef" class="chart"></div>
      </div>
      <div class="chart-card">
        <h3>任务类型分布</h3>
        <div ref="taskChartRef" class="chart"></div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { User, Avatar, List, Timer, CircleCheck, Present } from '@element-plus/icons-vue'
import * as echarts from 'echarts'
import { BRAND, CHART_COLORS } from '@/config/theme'
import { adminApi } from '@/api'
import { ElMessage } from 'element-plus'

const stats = ref({
  userCount: 0,
  childCount: 0,
  taskCount: 0,
  tomatoCount: 0,
  checkCount: 0,
  rewardCount: 0,
  weekCheckLabels: [] as string[],
  weekCheckValues: [] as number[],
  checkTypeDist: [] as { name: string; value: number }[]
})

const checkChartRef = ref()
const taskChartRef = ref()

const statCards = computed(() => [
  { label: '家长用户', value: stats.value.userCount, icon: User, iconClass: 'user-icon' },
  { label: '儿童档案', value: stats.value.childCount, icon: Avatar, iconClass: 'child-icon' },
  { label: '任务配置', value: stats.value.taskCount, icon: List, iconClass: 'task-icon' },
  { label: '番茄专注', value: stats.value.tomatoCount, icon: Timer, iconClass: 'tomato-icon' },
  { label: '打卡记录', value: stats.value.checkCount, icon: CircleCheck, iconClass: 'check-icon' },
  { label: '积分奖励', value: stats.value.rewardCount, icon: Present, iconClass: 'reward-icon' }
])

const loadDashboard = async () => {
  try {
    const data: any = await adminApi.dashboard()
    stats.value = { ...stats.value, ...data }
    initCheckChart()
    initTaskChart()
  } catch (e) {
    ElMessage.error('加载仪表盘失败，请确认使用管理员账号登录')
  }
}

const initCheckChart = () => {
  if (!checkChartRef.value) return
  const chart = echarts.init(checkChartRef.value)
  chart.setOption({
    tooltip: { trigger: 'axis' },
    grid: { left: '3%', right: '4%', bottom: '3%', containLabel: true },
    xAxis: { type: 'category', data: stats.value.weekCheckLabels },
    yAxis: { type: 'value', minInterval: 1 },
    series: [{
      name: '打卡次数',
      type: 'line',
      smooth: true,
      data: stats.value.weekCheckValues,
      areaStyle: { opacity: 0.3 },
      lineStyle: { color: BRAND.primary, width: 3 },
      itemStyle: { color: BRAND.primary }
    }]
  })
}

const initTaskChart = () => {
  if (!taskChartRef.value) return
  const chart = echarts.init(taskChartRef.value)
  const colors = CHART_COLORS
  const data = (stats.value.checkTypeDist || []).map((item, i) => ({
    ...item,
    itemStyle: { color: colors[i % colors.length] }
  }))
  chart.setOption({
    tooltip: { trigger: 'item' },
    legend: { bottom: 0 },
    series: [{
      type: 'pie',
      radius: ['40%', '70%'],
      avoidLabelOverlap: false,
      itemStyle: { borderRadius: 10, borderColor: '#fff', borderWidth: 2 },
      label: { show: false },
      emphasis: { label: { show: true, fontSize: 16, fontWeight: 'bold' } },
      data: data.length ? data : [{ value: 0, name: '暂无数据' }]
    }]
  })
}

onMounted(loadDashboard)
</script>

<style scoped>
.dashboard { padding: 0; }
.stats-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
  gap: 20px;
  margin-bottom: 24px;
}
.stat-card {
  background: #fff;
  padding: 24px;
  border-radius: 12px;
  display: flex;
  align-items: center;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.06);
}
.stat-icon {
  width: 56px;
  height: 56px;
  border-radius: 12px;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-right: 20px;
}
.stat-icon .el-icon { font-size: 24px; }
.user-icon { background: linear-gradient(135deg, var(--brand-primary) 0%, var(--brand-primary-dark) 100%); color: #fff; }
.child-icon { background: linear-gradient(135deg, #f093fb 0%, #f5576c 100%); color: #fff; }
.task-icon { background: linear-gradient(135deg, #4facfe 0%, #00f2fe 100%); color: #fff; }
.tomato-icon { background: linear-gradient(135deg, #43e97b 0%, #38f9d7 100%); color: #fff; }
.check-icon { background: linear-gradient(135deg, #fa709a 0%, #fee140 100%); color: #fff; }
.reward-icon { background: linear-gradient(135deg, #a8edea 0%, #fed6e3 100%); color: #333; }
.stat-info { flex: 1; }
.stat-value { margin: 0; font-size: 28px; font-weight: 600; color: #333; }
.stat-label { margin: 4px 0 0; font-size: 14px; color: #999; }
.chart-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(400px, 1fr));
  gap: 20px;
}
.chart-card {
  background: #fff;
  padding: 24px;
  border-radius: 12px;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.06);
}
.chart-card h3 { margin: 0 0 20px; font-size: 16px; font-weight: 600; color: #333; }
.chart { height: 300px; }
</style>
