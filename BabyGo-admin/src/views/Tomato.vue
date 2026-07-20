<template>
  <div class="page-container">
    <div class="page-header"><h2>番茄专注</h2></div>
    <el-card>
      <el-table :data="rows" border stripe v-loading="loading">
        <el-table-column prop="id" label="ID" width="80" />
        <el-table-column prop="child_id" label="儿童ID" width="90" />
        <el-table-column prop="task_id" label="任务ID" width="90" />
        <el-table-column prop="plan_duration_minutes" label="时长(分)" width="100" />
        <el-table-column prop="focus_status" label="状态" width="100" />
        <el-table-column prop="device_type" label="设备" width="100" />
        <el-table-column prop="start_time" label="开始时间" width="180">
          <template #default="scope">{{ formatDate(scope.row.start_time) }}</template>
        </el-table-column>
      </el-table>
      <el-pagination class="pagination" layout="total, prev, pager, next" :total="total" v-model:current-page="page" :page-size="pageSize" @current-change="load" />
    </el-card>
  </div>
</template>

<script setup lang="ts">
import { onMounted, ref } from 'vue'
import dayjs from 'dayjs'
import { adminApi } from '@/api'
const rows = ref<any[]>([])
const total = ref(0)
const page = ref(1)
const pageSize = 20
const loading = ref(false)
const formatDate = (d: string) => d ? dayjs(d).format('YYYY-MM-DD HH:mm:ss') : '-'
const load = async () => {
  loading.value = true
  try {
    const res: any = await adminApi.listTomatoes({ page: page.value, page_size: pageSize })
    rows.value = res.items || []
    total.value = res.total || 0
  } finally { loading.value = false }
}
onMounted(load)
</script>

<style scoped>
.page-header { margin-bottom: 20px; }
.page-header h2 { margin: 0; font-size: 20px; }
.pagination { margin-top: 20px; justify-content: flex-end; }
</style>
